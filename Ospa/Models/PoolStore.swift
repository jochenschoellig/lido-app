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

    /// Progress of a target temperature change.
    enum WriteStatus: Equatable {
        case idle
        /// Sent, waiting until the controller reports the new value.
        case sending(Double)
        case failed(String)
    }

    private(set) var state: PoolState
    private(set) var connection: Connection
    /// Time of the last message that changed the state.
    private(set) var lastUpdate: Date?
    private(set) var mode: Mode
    /// True while the water values are still settling after a pump start (see `SettlingTracker`).
    private(set) var valuesSettling = false
    /// True when a state is shown but the connection has been lost for longer than `staleDelay`.
    private(set) var isStale = false
    private(set) var targetTemperatureWrite = WriteStatus.idle

    /// The controller confirms a write by broadcasting the new value; without that, the change failed.
    static let writeConfirmationTimeout: Duration = .seconds(5)

    /// Short reconnects (e.g. returning to the app) should not flash the "no connection" hint.
    static let staleDelay: Duration = .seconds(5)

    @ObservationIgnored private var client: OspaClient?
    @ObservationIgnored private var writeTask: Task<Void, Never>?
    @ObservationIgnored private var clientTask: Task<Void, Never>?
    @ObservationIgnored private var settlingTracker = SettlingTracker()
    @ObservationIgnored private var settlingTask: Task<Void, Never>?
    @ObservationIgnored private var staleTask: Task<Void, Never>?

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
        writeTask?.cancel()
        writeTask = nil
        targetTemperatureWrite = .idle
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
            confirmWriteIfReported(newState)
            settlingTracker.observe(newState, at: .now)
            updateSettling()
        case .accessDenied:
            connection = .accessDenied
        case .disconnected(let reason):
            connection = .disconnected(reason: reason)
        }
    }

    // MARK: - Target temperature

    /// Sends a new target temperature (rounded to the controller's 0.2 °C grid). Does nothing if it is unchanged.
    func setTargetTemperature(_ value: Double) {
        let value = OspaCommand.normalizedTargetTemperature(value)
        if let current = state.targetTemperature, abs(current - value) < 0.05 {
            targetTemperatureWrite = .idle
            return
        }
        writeTask?.cancel()
        targetTemperatureWrite = .sending(value)
        switch mode {
        case .demo:
            // Shows the same flow as live mode, but only changes the local state.
            writeTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1500))
                guard let self, !Task.isCancelled else { return }
                self.state.apply(["m_TempSoll_1": .number(value)])
                self.targetTemperatureWrite = .idle
            }
        case .live:
            guard let client, connection == .connected else {
                targetTemperatureWrite = .failed("Keine Verbindung zur Steuerung.")
                return
            }
            writeTask = Task { [weak self] in
                do {
                    try await client.send(.setTargetTemperature(value))
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.targetTemperatureWrite = .failed("Der Wert konnte nicht gesendet werden.")
                    return
                }
                try? await Task.sleep(for: PoolStore.writeConfirmationTimeout)
                guard let self, !Task.isCancelled, self.targetTemperatureWrite == .sending(value) else { return }
                self.targetTemperatureWrite = .failed("Die Steuerung hat den neuen Wert nicht bestätigt.")
            }
        }
    }

    /// Clears an old error, e.g. when the temperature view opens again.
    func clearTargetTemperatureError() {
        if case .failed = targetTemperatureWrite { targetTemperatureWrite = .idle }
    }

    private func confirmWriteIfReported(_ newState: PoolState) {
        guard case .sending(let value) = targetTemperatureWrite,
              let reported = newState.targetTemperature, abs(reported - value) < 0.05 else { return }
        writeTask?.cancel()
        writeTask = nil
        targetTemperatureWrite = .idle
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
