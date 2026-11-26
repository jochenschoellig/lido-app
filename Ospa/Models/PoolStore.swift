import Foundation
import Observation
import OspaKit

/// Holds the current pool state for the UI.
///
/// In live mode it reads the controller through `OspaClient` (read-only). Demo mode shows
/// sample data, e.g. for previews or to check the design in other situations.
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
            case .winter: "Winter (echter Mitschnitt)"
            case .summer: "Sommer, Pumpe läuft"
            case .messages: "Mit Meldungen"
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

    private(set) var state: PoolState
    private(set) var connection: Connection
    /// Time of the last message that changed the state.
    private(set) var lastUpdate: Date?
    private(set) var mode: Mode
    /// True while the water values are still settling after a pump start (see `SettlingTracker`).
    private(set) var valuesSettling = false

    @ObservationIgnored private var clientTask: Task<Void, Never>?
    @ObservationIgnored private var settlingTracker = SettlingTracker()
    @ObservationIgnored private var settlingTask: Task<Void, Never>?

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
        let client = OspaClient(url: url)
        clientTask = Task { [weak self] in
            for await event in client.events() {
                self?.handle(event)
            }
        }
    }

    /// Stops reading. Call when the app goes to the background.
    func stop() {
        clientTask?.cancel()
        clientTask = nil
        settlingTask?.cancel()
        settlingTask = nil
        settlingTracker = SettlingTracker()
        valuesSettling = false
    }

    private func handle(_ event: OspaClient.Event) {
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
            settlingTracker.observe(newState, at: .now)
            updateSettling()
        case .accessDenied:
            connection = .accessDenied
        case .disconnected(let reason):
            connection = .disconnected(reason: reason)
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
