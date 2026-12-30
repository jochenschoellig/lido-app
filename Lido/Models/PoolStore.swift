import Foundation
import Observation
import OspaKit

/// Holds the current pool state for the UI.
///
/// In live mode it reads the controller through `OspaClient` and sends the few commands the UI offers
/// (`OspaCommand`). Demo mode shows sample data and applies changes only locally.
@Observable
final class PoolStore {
    enum Mode: Equatable {
        case live(host: String)
        case demo(DemoScenario)
    }

    enum Connection: Equatable {
        case demo
        case connecting
        case connected
        case accessDenied
        case disconnected(reason: String)
    }

    enum DemoScenario: String, CaseIterable, Identifiable {
        case winter, summer, messages, continuous, offAtDisplay

        var id: Self { self }

        var title: String {
            switch self {
            case .winter: String(localized: "Filterpumpe aus")
            case .summer: String(localized: "Filterpumpe läuft")
            case .messages: String(localized: "Filterpumpe läuft mit Meldungen")
            case .continuous: String(localized: "Filterpumpe im Dauerbetrieb")
            case .offAtDisplay: String(localized: "Filterpumpe am Display ausgeschaltet")
            }
        }

        var state: PoolState {
            var state: PoolState = switch self {
            case .winter: .sampleWinter
            case .summer: .sampleSummer
            case .messages: .sampleWithMessages
            case .continuous: .sampleContinuous
            case .offAtDisplay: .sampleOffAtDisplay
            }
            #if DEBUG
            // App Store screenshots: `-demoLightScene <n>` selects a light scene (1-based like the controller).
            let scene = UserDefaults.standard.integer(forKey: "demoLightScene")
            if scene > 0 { state.apply(OspaCommand.selectLightScene(scene).simulatedReply(in: state)) }
            #endif
            return state
        }
    }

    /// What a write changes. Each has its own progress; a new write of the same kind replaces the old one.
    enum WriteKey: Hashable {
        case targetTemperature, light, lightDimmer, lightScene, lightSceneEdit, cover, filter
    }

    /// Progress of a write.
    enum WriteStatus: Equatable {
        case idle
        /// Sent, waiting until the controller reports the new value.
        case sending(OspaCommand)
        case failed(String)
    }

    private(set) var state: PoolState {
        didSet {
            if state.coverPressReports > coverPressesSeen {
                noteCoverPress(state.cover.lastButton)
            } else if let press = coverPress, state["AppAbdeckung"] != nil, press.action.button != state.cover.lastButton {
                // Pressed while this app was not connected: the controller's last button is all that is known.
                coverPress = nil
            }
            coverPressesSeen = state.coverPressReports
        }
    }
    /// The last cover press this app has seen, kept on this device (not in iCloud, user decision 2026-11-30), so the
    /// app still knows after a restart that it stopped the cover half way. Nil when the app did not see the last
    /// press; then only the controller's last button is known (see `CoverText`).
    private(set) var coverPress: CoverPress? {
        didSet { if coverPress != oldValue { saveCoverPress(); updateCoverMove() } }
    }
    /// While the cover probably moves after the last press: the direction and the estimated end.
    private(set) var coverMove: CoverMove?
    private(set) var connection: Connection
    /// Time of the last message that changed the state.
    private(set) var lastUpdate: Date?
    private(set) var mode: Mode
    /// True while the water values are still settling after a pump start (see `SettlingTracker`).
    private(set) var valuesSettling = false
    /// True while a filter backwash runs, recognized from the water values (see `BackwashTracker`).
    private(set) var backwashRunning = false
    /// True when a state is shown but the connection has been lost for longer than `staleDelay`.
    private(set) var isStale = false
    private(set) var writes: [WriteKey: WriteStatus] = [:]

    /// The controller confirms a write by broadcasting the new value; without that, the change failed.
    static let writeConfirmationTimeout: Duration = .seconds(5)

    /// Short reconnects (e.g. returning to the app) should not flash the "no connection" hint.
    static let staleDelay: Duration = .seconds(5)

    @ObservationIgnored private var client: OspaClient?
    @ObservationIgnored private var writeTasks: [WriteKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var clientTask: Task<Void, Never>?
    @ObservationIgnored private var settlingTracker = SettlingTracker()
    @ObservationIgnored private var settlingTask: Task<Void, Never>?
    @ObservationIgnored private var staleTask: Task<Void, Never>?
    /// Press reports of the current state already handled; a new connection starts counting at 0.
    @ObservationIgnored private var coverPressesSeen = 0
    /// A cover command sent by this app, until the controller reports the press.
    @ObservationIgnored private var pendingCoverCommand: (action: CoverAction, sent: Date)?
    @ObservationIgnored private var coverMoveTask: Task<Void, Never>?

    /// Approved by the user for the real installation on 2026-11-30, after the travel time was measured. The
    /// safety concept still applies: warning, hold to confirm, lock without connection or on a cover fault.
    static let coverControlLive = true
    /// How long the cover takes from one end to the other, in seconds. Set by the user in Settings (since 0.10.0),
    /// default 150 s as measured on the user's installation on 2026-11-30 (both directions). Also used by the demo
    /// mode. UI tests shorten it with the launch argument `-coverTravel <seconds>`, which sets the same default.
    static var coverTravel: Double {
        let seconds = UserDefaults.standard.double(forKey: AppSettings.coverTravelKey)
        return seconds > 0 ? seconds : Double(AppSettings.defaultCoverTravel)
    }

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .live:
            state = PoolState()
            connection = .connecting
        case .demo(let scenario):
            state = scenario.state
            connection = .demo
            lastUpdate = .now
            applyDemoBackwash()
        }
        coverPressesSeen = state.coverPressReports
        coverPress = loadCoverPress()
        updateCoverMove()
    }

    var hasState: Bool { !state.datapoints.isEmpty }

    /// No controller address yet: the app shows the welcome screen and connects to nothing.
    var needsSetup: Bool { mode == .live(host: "") }

    /// Changes can only be sent while connected (or in demo mode).
    var canWrite: Bool { connection == .connected || connection == .demo }

    func setMode(_ newMode: Mode) {
        guard newMode != mode else { return }
        let wasRunning = clientTask != nil
        stop()
        mode = newMode
        coverPress = loadCoverPress()
        switch newMode {
        case .live:
            coverPressesSeen = 0
            state = PoolState()
            lastUpdate = nil
            connection = .connecting
            if wasRunning { start() }
        case .demo(let scenario):
            coverPressesSeen = scenario.state.coverPressReports
            state = scenario.state
            lastUpdate = .now
            connection = .demo
            applyDemoBackwash()
        }
    }

    /// Starts reading the controller. Call when the app becomes active.
    func start() {
        guard case .live(let host) = mode, !host.isEmpty, clientTask == nil,
              let url = OspaProtocol.url(host: host) else { return }
        let client = OspaClient(url: url, password: Keychain.controllerPassword)
        self.client = client
        // The cover may have arrived while the app was away.
        updateCoverMove()
        // A new connection starts unconnected, even if a state from before is still shown.
        connection = .connecting
        updateStale()
        clientTask = Task { [weak self] in
            for await event in client.events() {
                self?.handle(event)
            }
        }
    }

    /// Reconnects, e.g. after the password changed.
    func restart() {
        let wasRunning = clientTask != nil
        stop()
        if wasRunning || connection == .accessDenied { start() }
    }

    /// Stops reading. Call when the app goes to the background.
    func stop() {
        clientTask?.cancel()
        clientTask = nil
        client = nil
        writeTasks.values.forEach { $0.cancel() }
        writeTasks = [:]
        writes = [:]
        coverMoveTask?.cancel()
        coverMoveTask = nil
        pendingCoverCommand = nil
        settlingTask?.cancel()
        settlingTask = nil
        settlingTracker = SettlingTracker()
        valuesSettling = false
        backwashRunning = false
    }

    /// `-demoBackwash YES` (debug only) shows a running filter backwash in the demo: the pump runs, the water values
    /// are invalid. For screenshots and UI tests.
    private func applyDemoBackwash() {
        backwashRunning = false
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "demoBackwash"), state.filterRunning else { return }
        state.apply(["m_WasserwerteGueltig": .bool(false)])
        backwashRunning = true
        #endif
    }

    private func handle(_ event: OspaClient.Event) {
        defer { updateStale() }
        switch event {
        case .connecting:
            // Keep the last known state visible while reconnecting.
            if connection != .connected { connection = .connecting }
        case .connected:
            // A new connection counts the cover presses from 0 again.
            coverPressesSeen = 0
            connection = .connected
        case .state(let newState):
            state = newState
            lastUpdate = .now
            connection = .connected
            confirmWritesIfReported(newState)
            settlingTracker.observe(newState, at: .now)
            backwashRunning = settlingTracker.backwash.running
            updateSettling()
        case .accessDenied:
            connection = .accessDenied
        case .disconnected(let reason):
            connection = .disconnected(reason: reason)
        }
    }

    // MARK: - Writes

    func writeStatus(_ key: WriteKey) -> WriteStatus { writes[key] ?? .idle }

    var targetTemperatureWrite: WriteStatus { writeStatus(.targetTemperature) }

    /// Sends a new target temperature (rounded to the controller's 0.2 °C grid). Does nothing if it is unchanged.
    func setTargetTemperature(_ value: Double) {
        let value = OspaCommand.normalizedTargetTemperature(value)
        if let current = state.targetTemperature, abs(current - value) < 0.05 {
            writeTasks[.targetTemperature]?.cancel()
            writes[.targetTemperature] = .idle
            return
        }
        send(.setTargetTemperature(value), as: .targetTemperature)
    }

    /// Clears an old error, e.g. when the temperature view opens again.
    func clearTargetTemperatureError() { clearWriteError(.targetTemperature) }

    func clearWriteError(_ key: WriteKey) {
        if case .failed = writeStatus(key) { writes[key] = .idle }
    }

    // MARK: - Light

    /// The light as the user expects it: while a switch command is on its way, its target, otherwise the state
    /// the controller reported. So the tile reacts at once and falls back if the controller does not confirm.
    var displayedLightOn: Bool {
        if case .sending(.setLight(let on)) = writeStatus(.light) { return on }
        return state.lightOn
    }

    /// The selected scene, see `displayedLightOn`.
    var displayedLightScene: Int? {
        if case .sending(.selectLightScene(let scene)) = writeStatus(.lightScene) { return scene }
        return state.lightScene
    }

    func setLight(_ on: Bool) {
        send(.setLight(on), as: .light)
    }

    func setLightDimmer(_ value: Int) {
        guard value != state.lightDimmer else { return }
        send(.setLightDimmer(value), as: .lightDimmer)
    }

    /// Selects a scene without switching the light on (user request, 2026-11-27): with the light off, it only
    /// sets the color for the next time it is switched on.
    func selectLightScene(_ scene: Int) {
        if displayedLightScene != scene { send(.selectLightScene(scene), as: .lightScene) }
    }

    private static let lightKeys: [WriteKey] = [.light, .lightScene, .lightDimmer, .lightSceneEdit]

    /// The first error of the light's writes, if any.
    var lightWriteError: String? {
        for key in Self.lightKeys {
            if case .failed(let message) = writeStatus(key) { return message }
        }
        return nil
    }

    var isSendingLight: Bool {
        Self.lightKeys.contains { key in
            if case .sending = writeStatus(key) { true } else { false }
        }
    }

    func clearLightErrors() {
        Self.lightKeys.forEach(clearWriteError)
    }

    // MARK: - Filter pump

    /// Approved by the user for the real installation on 2026-11-29.
    static let filterControlLive = true

    /// Why the filter mode cannot be changed right now, or nil.
    var filterModeLockReason: String? {
        if !canWrite || isStale { return String(localized: "Keine Verbindung zur Steuerung") }
        if case .live(let host) = mode, !Self.filterControlLive, host != "127.0.0.1" {
            return String(localized: "Bedienung noch gesperrt, nur Anzeige")
        }
        if state.filterMode == nil { return String(localized: "Betrieb über Uhr erforderlich") }
        return nil
    }

    /// Why the filter pump cannot be switched temporarily right now, or nil. Like the web app only in timer
    /// operation; in the other modes the card offers the mode instead (API reference 0.6.0).
    var filterLockReason: String? {
        if let reason = filterModeLockReason { return reason }
        if state.filterMode != .program { return String(localized: "Betrieb über Uhr erforderlich") }
        return nil
    }

    var filterWriteError: String? {
        if case .failed(let message) = writeStatus(.filter) { return message }
        return nil
    }

    /// Switches the pump temporarily on or off, like the web app's buttons; the controller returns to the timer
    /// program at its next start.
    func switchFilter(on: Bool) {
        guard filterLockReason == nil else { return }
        send(.setFilterOverride(on ? .temporarilyOn : .temporarilyOff), as: .filter)
    }

    /// Sets the filter mode like the controller's display (`FilterBetriebsart`).
    func setFilterMode(_ filterMode: FilterMode) {
        guard filterModeLockReason == nil, state.filterMode != filterMode else { return }
        send(.setFilterMode(filterMode), as: .filter)
    }

    // MARK: - Editing light scenes

    /// Starts editing a scene like the web app: asks for its real values, which the controller reports in
    /// `AppLichtSzene` (`PoolState.reportedLightSceneSettings`).
    func loadLightScene(_ scene: Int) {
        send(.loadLightScene(scene), as: .lightSceneEdit)
    }

    /// Shows edited values on the light without saving them. Not tracked: the editor sends this often while
    /// a slider moves, and the light itself is the feedback.
    func previewLightScene(_ settings: LightSceneSettings) {
        sendUntracked(.previewLightScene(settings))
    }

    /// Only saves the scene: changing a color must not switch the light on (user request, 2026-11-27).
    func saveLightScene(_ settings: LightSceneSettings) {
        send(.saveLightScene(settings), as: .lightSceneEdit)
    }

    /// Ends editing without saving; the controller returns to the saved values.
    func cancelLightSceneEdit(_ scene: Int) {
        send(.cancelLightSceneEdit(scene), as: .lightSceneEdit)
    }

    // MARK: - Cover

    /// Why the cover cannot be moved right now (safety concept, rule 1), or nil.
    var coverLockReason: String? {
        if !canWrite || isStale { return String(localized: "Keine Verbindung zur Steuerung") }
        if let fault = state.coverFault { return fault }
        if case .live = mode, !Self.coverControlLive { return String(localized: "Bedienung noch gesperrt, nur Anzeige") }
        return nil
    }

    /// Stopping means sending the same direction again, so it is only offered while this app's own movement
    /// probably runs: after a press from another device, the app cannot be sure the cover still moves.
    var canStopCover: Bool {
        guard let move = coverMove, move.fromThisApp, canWrite, !isStale else { return false }
        if case .live = mode { return Self.coverControlLive }
        return true
    }

    var coverWriteError: String? {
        if case .failed(let message) = writeStatus(.cover) { return message }
        return nil
    }

    /// Only call after the warning was confirmed and the button held (see `CoverView`).
    func openCover() { startCover(.open) }

    func closeCover() { startCover(.close) }

    /// One tap, no confirmation (safety concept, rule 4): sends the direction of the movement again, which stops
    /// the cover (the web app's stop button does not).
    func stopCover() {
        guard canStopCover, let move = coverMove else { return }
        sendCover(move.action)
    }

    private func startCover(_ action: CoverAction) {
        // While it moves, the same command would stop it: only the stop button is offered then.
        guard coverLockReason == nil, coverMove == nil else { return }
        sendCover(action)
    }

    private func sendCover(_ action: CoverAction) {
        pendingCoverCommand = (action, .now)
        send(action == .open ? .openCover : .closeCover, as: .cover)
    }

    /// A press report arrived. It is this app's own command when it matches the one just sent, otherwise another
    /// device pressed (see `docs/OSPA_API.md`). The value is the same for a second press, so only this report
    /// confirms a cover command, not the value itself.
    ///
    /// The cover is meant to be used only from this app (user decision 2026-11-30), so a press from elsewhere is
    /// counted the same way: the same direction again while it moves stops it, otherwise it starts.
    private func noteCoverPress(_ button: CoverStatus.Button) {
        let now = Date.now
        var fromThisApp = false
        if let pending = pendingCoverCommand, button == pending.action.button,
           now.timeIntervalSince(pending.sent) < Self.writeConfirmationTimeout / .seconds(1) {
            pendingCoverCommand = nil
            writeTasks[.cover]?.cancel()
            writeTasks[.cover] = nil
            writes[.cover] = .idle
            fromThisApp = true
        }
        // The web app's stop button changes nothing at the cover.
        guard let action = CoverAction(button) else { return }
        let stops = coverMove?.action == action
        coverPress = CoverPress(action: action, date: now, fromThisApp: fromThisApp, stopped: stops)
    }

    /// The travel time as last read, observed by the views, so that "Open since …" and the tile update right away
    /// when it is changed in Settings.
    private(set) var coverTravelSeconds = PoolStore.coverTravel

    /// The travel time was changed in Settings: recalculate a movement in progress and the shown situation.
    func coverTravelChanged() {
        coverTravelSeconds = Self.coverTravel
        updateCoverMove()
    }

    /// Derives the movement from the last press and the travel time, and ends it when the time is up.
    private func updateCoverMove() {
        coverMoveTask?.cancel()
        coverMoveTask = nil
        guard let press = coverPress, !press.stopped else { coverMove = nil; return }
        let move = CoverMove(action: press.action, since: press.date,
                             until: press.date.addingTimeInterval(Self.coverTravel), fromThisApp: press.fromThisApp)
        guard move.until > .now else { coverMove = nil; return }
        coverMove = move
        coverMoveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(move.until.timeIntervalSinceNow))
            guard let self, !Task.isCancelled, self.coverMove == move else { return }
            self.coverMove = nil
        }
    }

    /// Only the real installation is remembered, per controller address; the demo starts fresh.
    private var coverPressKey: String? {
        if case .live(let host) = mode { return "coverPress.\(host)" }
        return nil
    }

    private func loadCoverPress() -> CoverPress? {
        guard let key = coverPressKey, let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(CoverPress.self, from: data)
    }

    private func saveCoverPress() {
        guard let key = coverPressKey else { return }
        if let press = coverPress, let data = try? JSONEncoder().encode(press) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    #if DEBUG
    /// Demo only: a press from another device, e.g. the web app (launch argument `-coverOtherDevice <seconds>`).
    func simulateOtherDeviceCoverPress(_ button: CoverStatus.Button) {
        guard case .demo = mode else { return }
        let raw: [Double] = switch button {
        case .open: CoverStatus.openPressed
        case .close: CoverStatus.closePressed
        case .none: [1, 0, 0, 0, 0, 0, 0]
        }
        state.apply(["m_AppAbdeckung": .array(raw)])
    }
    #endif

    // MARK: - Sending

    /// Sends a command without waiting for a confirmation.
    private func sendUntracked(_ command: OspaCommand) {
        switch mode {
        case .demo:
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard let self else { return }
                self.state.apply(command.simulatedReply(in: self.state))
            }
        case .live:
            guard let client, connection == .connected else { return }
            Task { try? await client.send(command) }
        }
    }

    /// Sends a command and waits up to `writeConfirmationTimeout` until the controller reports the change.
    /// In demo mode, the change is applied locally after a short delay, the way the controller reports it.
    private func send(_ command: OspaCommand, as key: WriteKey) {
        writeTasks[key]?.cancel()
        writes[key] = .sending(command)
        switch mode {
        case .demo:
            writeTasks[key] = Task { [weak self] in
                try? await Task.sleep(for: key == .cover ? .milliseconds(600) : .milliseconds(1500))
                guard let self, !Task.isCancelled else { return }
                self.state.apply(command.simulatedReply(in: self.state))
                self.writes[key] = .idle
            }
        case .live:
            guard let client, connection == .connected else {
                writes[key] = .failed(String(localized: "Keine Verbindung zur Steuerung."))
                return
            }
            writeTasks[key] = Task { [weak self] in
                do {
                    try await client.send(command)
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.writes[key] = .failed(String(localized: "Der Befehl konnte nicht gesendet werden."))
                    return
                }
                try? await Task.sleep(for: PoolStore.writeConfirmationTimeout)
                guard let self, !Task.isCancelled, self.writes[key] == .sending(command) else { return }
                self.writes[key] = .failed(String(localized: "Die Steuerung hat die Änderung nicht bestätigt."))
            }
        }
    }

    private func confirmWritesIfReported(_ newState: PoolState) {
        for (key, status) in writes {
            // Cover commands are confirmed by their press report (`noteCoverPress`).
            guard key != .cover, case .sending(let command) = status, command.isConfirmed(by: newState) else { continue }
            writeTasks[key]?.cancel()
            writeTasks[key] = nil
            writes[key] = .idle
        }
    }

    /// Shows the stale hint only after the connection has been gone for `staleDelay`.
    private func updateStale() {
        guard case .live = mode, hasState, connection != .connected else {
            staleTask?.cancel()
            staleTask = nil
            isStale = false
            return
        }
        if connection == .accessDenied {
            isStale = true
            return
        }
        guard staleTask == nil, !isStale else { return }
        staleTask = Task { [weak self] in
            try? await Task.sleep(for: PoolStore.staleDelay)
            guard let self, !Task.isCancelled else { return }
            self.staleTask = nil
            if self.connection != .connected { self.isStale = true }
        }
    }

    /// Re-evaluates once per second while settling, because "settled" is reached when nothing changes.
    private func updateSettling() {
        valuesSettling = settlingTracker.evaluate(at: .now)
        guard valuesSettling, settlingTask == nil else { return }
        settlingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.valuesSettling = self.settlingTracker.evaluate(at: .now)
                if !self.valuesSettling { break }
            }
            self?.settlingTask = nil
        }
    }
}

/// A cover button press the app has seen.
/// The last cover press the app has seen.
struct CoverPress: Codable, Equatable {
    let action: CoverAction
    let date: Date
    let fromThisApp: Bool
    /// The same direction was pressed again while the cover moved, so it stopped part way.
    let stopped: Bool
}

/// The cover probably moving after the last press. The controller reports neither the movement nor the end, so
/// it is estimated with `PoolStore.coverTravel`.
struct CoverMove: Equatable {
    let action: CoverAction
    let since: Date
    let until: Date
    let fromThisApp: Bool

    func progress(at date: Date) -> Double {
        min(max(date.timeIntervalSince(since) / until.timeIntervalSince(since), 0), 1)
    }

    func remaining(at date: Date) -> TimeInterval { max(until.timeIntervalSince(date), 0) }
}
