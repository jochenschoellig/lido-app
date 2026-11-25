import Foundation
import Testing
@testable import OspaKit

@Suite struct PoolStateTests {
    /// Applies all messages of the real capture from 2026-11-24.
    private func loadCapturedState() throws -> PoolState {
        let url = try #require(Bundle.module.url(forResource: "login_snapshot", withExtension: "json", subdirectory: "Fixtures"))
        struct Frame: Decodable { let data: String }
        let frames = try JSONDecoder().decode([Frame].self, from: Data(contentsOf: url))
        var state = PoolState()
        for frame in frames {
            let applied = state.apply(json: Data(frame.data.utf8))
            #expect(applied)
        }
        return state
    }

    @Test func capturedSnapshotContainsAllDatapoints() throws {
        let state = try loadCapturedState()
        #expect(state.datapoints.count == 77)
        #expect(state["accessKey"] == nil)
        #expect(state["accessAllowed"] == nil)
    }

    @Test func capturedSnapshotTypedValues() throws {
        let state = try loadCapturedState()
        #expect(state.plantName == "Schwimmbad")
        #expect(state.waterTemperature == 20.2)
        #expect(state.targetTemperature == 5.0)
        #expect(state.pH == 6.91)
        #expect(state.redox == 722)
        #expect(state.chlorine == 0.04)
        #expect(state.waterValuesValid == false)
        #expect(state.filterRunning == false)
        #expect(state.filterOverride == .none)
        #expect(state.freshWaterRefilling == false)
        #expect(state.hasLight && state.lightDimmable && !state.lightOn)
        #expect(state.lightDimmer == 100)
        #expect(state.hasCover)
        #expect(state.cover.isClosed && !state.cover.isMoving)
        #expect(state.activeMessages.isEmpty)
    }

    @Test func deltaUpdatesOverwriteOnlyChangedDatapoints() throws {
        var state = try loadCapturedState()
        state.apply(["m_FilteranlageBetrieb": .bool(true), "m_WasserwerteGueltig": .bool(true)])
        #expect(state.filterRunning && state.waterValuesValid)
        #expect(state.waterTemperature == 20.2)
        #expect(state.datapoints.count == 77)
    }

    @Test func activeMessagesListFaultsBeforeWarnings() {
        let messages = PoolState.sampleWithMessages.activeMessages
        #expect(messages.map(\.id) == ["pHMaxAlarmEin", "DosiermittelReserveChlor"])
        #expect(messages.first?.severity == .fault)
    }

    @Test func messageCatalogHasUniqueIDs() {
        let ids = PoolMessage.catalog.map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
