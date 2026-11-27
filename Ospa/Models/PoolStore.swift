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
        case winter, summer, messages

        var id: Self { self }

        var title: String {
            switch self {
            case .winter: "Filterpumpe aus"
            case .summer: "Filterpumpe läuft"
            case .messages: "Filterpumpe läuft mit Meldungen"
            }
        }

        var state: PoolState {
            switch self {
            case .winter: .sampleWinter
            case .summer: .sampleSummer
            case .messages: .sampleWithMessages
            }
        }
    }

    /// What a write changes. Each has its own progress; a new write of the same kind replaces the old one.
    enum WriteKey: Hashable {
        case targetTemperature, light, lightDimmer, lightScene, lightSceneEdit, cover
    }

    /// Progress of a write.
    enum WriteStatus: Equatable {
        case idle
        /// Sent, waiting until the controller reports the new value.
        case sending(OspaCommand)
        case failed(String)
    }

    private(set) var state: PoolState {
        didSet { if state.cover != oldValue.cover { coverEstimate.update(to: state.cover.position, at: .now) } }
    }
    /// Where the cover probably is, estimated from the movement and `coverTravel` (the controller reports no position).
    private(set) var coverEstimate = CoverEstimate()
    private(set) var connection: Connection
    /// Time of the last message that changed the state.
    private(set) var lastUpdate: Date?
    private(set) var mode: Mode
    /// True while the water values are still settling after a pump start (see `SettlingTracker`).
    private(set) var valuesSettling = false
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
    @ObservationIgnored private var demoCoverTask: Task<Void, Never>?

    /// Off until the real movement of the cover has been recorded (planned for 2026-11-28) and the user has
    /// approved it. Until then the cover can only be moved in demo mode; live, the card only shows the state.
    static let coverControlLive = false
    /// How long the cover takes from one end to the other: an estimate (the user expects over a minute), also
    /// used by the demo mode. UI tests shorten it with the launch argument `-coverTravel <seconds>` (Debug only).
    static let coverTravel: Double = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-coverTravel"), index + 1 < arguments.count,
           let seconds = Double(arguments[index + 1]) { return seconds }
        #endif
        return 70
    }()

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
        }
        coverEstimate = CoverEstimate(position: state.cover.position)
    }

    var hasState: Bool { !state.datapoints.isEmpty }

    /// Changes can only be sent while connected (or in demo mode).
    var canWrite: Bool { connection == .connected || connection == .demo }

    func setMode(_ newMode: Mode) {
        guard newMode != mode else { return }
        let wasRunning = clientTask != nil
        stop()
        mode = newMode
        switch newMode {
        case .live:
            state = PoolState()
            lastUpdate = nil
            connection = .connecting
            if wasRunning { start() }
        case .demo(let scenario):
            state = scenario.state
            lastUpdate = .now
            connection = .demo
        }
    }

    /// Starts reading the controller. Call when the app becomes active.
    func start() {
        guard case .live(let host) = mode, clientTask == nil,
              let url = OspaProtocol.url(host: host) else { return }
        let client = OspaClient(url: url, password: Keychain.controllerPassword)
        self.client = client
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
        demoCoverTask?.cancel()
        settlingTask?.cancel()
        settlingTask = nil
        settlingTracker = SettlingTracker()
        valuesSettling = false
    }

    private func handle(_ event: OspaClient.Event) {
        defer { updateStale() }
        switch event {
        case .connecting:
            // Keep the last known state visible while reconnecting.
            if connection != .connected { connection = .connecting }
        case .connected:
            connection = .connected
        case .state(let newState):
            state = newState
            lastUpdate = .now
            connection = .connected
            confirmWritesIfReported(newState)
            settlingTracker.observe(newState, at: .now)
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
        if !canWrite || isStale { return "Keine Verbindung zur Steuerung" }
        if let fault = state.coverFault { return fault }
        if case .live = mode, !Self.coverControlLive { return "Bedienung noch gesperrt, nur Anzeige" }
        return nil
    }

    /// Stopping is allowed whenever a command can be sent at all, also with a fault.
    var canStopCover: Bool {
        guard canWrite, !isStale else { return false }
        if case .live = mode { return Self.coverControlLive }
        return true
    }

    var coverWriteError: String? {
        if case .failed(let message) = writeStatus(.cover) { return message }
        return nil
    }

    /// Only call after the warning was confirmed and the button held (see `CoverView`).
    func openCover() {
        guard coverLockReason == nil else { return }
        sendCover(.openCover, endState: CoverStatus.openState)
    }

    func closeCover() {
        guard coverLockReason == nil else { return }
        sendCover(.closeCover, endState: CoverStatus.closedState)
    }

    /// One tap, no confirmation (safety concept, rule 4).
    func stopCover() {
        guard canStopCover else { return }
        demoCoverTask?.cancel()
        send(.stopCover, as: .cover)
    }

    private func sendCover(_ command: OspaCommand, endState: [Double]) {
        demoCoverTask?.cancel()
        send(command, as: .cover)
        guard case .demo = mode else { return }
        // From where the cover is now to the end, plus the reply delay before it starts moving.
        let target: Double = command == .closeCover ? 1 : 0
        let travel = abs(target - coverEstimate.closedFraction(at: .now)) * Self.coverTravel + 0.6
        // Like the real controller (assumed): the cover moves on its own and reports the end position.
        demoCoverTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(travel))
            guard let self, !Task.isCancelled else { return }
            self.state.apply(["m_AppAbdeckung": .array(endState)])
        }
    }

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
                writes[key] = .failed("Keine Verbindung zur Steuerung.")
                return
            }
            writeTasks[key] = Task { [weak self] in
                do {
                    try await client.send(command)
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.writes[key] = .failed("Der Befehl konnte nicht gesendet werden.")
                    return
                }
                try? await Task.sleep(for: PoolStore.writeConfirmationTimeout)
                guard let self, !Task.isCancelled, self.writes[key] == .sending(command) else { return }
                self.writes[key] = .failed("Die Steuerung hat die Änderung nicht bestätigt.")
            }
        }
    }

    private func confirmWritesIfReported(_ newState: PoolState) {
        for (key, status) in writes {
            guard case .sending(let command) = status, command.isConfirmed(by: newState) else { continue }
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

/// The cover's estimated position, 0 = open, 1 = closed. The controller only reports the movement and the end
/// positions, so while it moves the position is extrapolated with `PoolStore.coverTravel` and kept short of the
/// end until the controller reports it.
struct CoverEstimate: Equatable {
    private(set) var closed: Double = 1
    private(set) var movingSince: Date?
    /// +1 closing, -1 opening.
    private(set) var direction: Double = 0

    init() {}

    init(position: CoverStatus.Position) {
        update(to: position, at: .now)
    }

    func closedFraction(at date: Date, travel: Double = PoolStore.coverTravel) -> Double {
        guard let since = movingSince else { return closed }
        let moved = closed + direction * date.timeIntervalSince(since) / max(travel, 1)
        return min(max(moved, 0.03), 0.97)
    }

    mutating func update(to position: CoverStatus.Position, at date: Date) {
        let current = closedFraction(at: date)
        switch position {
        case .opening: closed = movingSince == nil ? closed : current; movingSince = date; direction = -1
        case .closing: closed = movingSince == nil ? closed : current; movingSince = date; direction = 1
        case .open: closed = 0; movingSince = nil; direction = 0
        case .closed: closed = 1; movingSince = nil; direction = 0
        case .between: closed = current; movingSince = nil; direction = 0
        }
    }
}
