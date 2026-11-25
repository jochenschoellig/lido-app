import Foundation
import Observation
import OspaKit

/// Holds the current pool state for the UI.
///
/// Until the WebSocket client exists, the store shows demo data. The demo scenario can be
/// switched in the settings so the design can be checked in different situations.
@Observable
final class PoolStore {
    enum Connection: Equatable {
        /// Static sample data, no connection to the controller.
        case demo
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
    private(set) var connection: Connection = .demo
    private(set) var lastUpdate: Date

    var demoScenario: DemoScenario {
        didSet { load(demoScenario) }
    }

    init(demoScenario: DemoScenario = .winter) {
        self.demoScenario = demoScenario
        self.state = demoScenario.state
        self.lastUpdate = .now
    }

    private func load(_ scenario: DemoScenario) {
        state = scenario.state
        lastUpdate = .now
    }
}
