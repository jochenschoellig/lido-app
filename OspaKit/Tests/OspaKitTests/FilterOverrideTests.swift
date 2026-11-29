import Foundation
import Testing
@testable import OspaKit

@Test func filterOverrideFramesMatchTheWebApp() {
    #expect(OspaCommand.setFilterOverride(.temporarilyOn).frame == #"{"m_FilterpumpeVoruebergehendSchalten":1}"#)
    #expect(OspaCommand.setFilterOverride(.temporarilyOff).frame == #"{"m_FilterpumpeVoruebergehendSchalten":2}"#)
    #expect(OspaCommand.setFilterOverride(.none).frame == #"{"m_FilterpumpeVoruebergehendSchalten":0}"#)
}

@Test func filterOverrideIsConfirmedByTheReportedValue() {
    var state = PoolState.sampleWinter
    #expect(!OspaCommand.setFilterOverride(.temporarilyOn).isConfirmed(by: state))
    state.apply(OspaCommand.setFilterOverride(.temporarilyOn).simulatedReply(in: state))
    #expect(OspaCommand.setFilterOverride(.temporarilyOn).isConfirmed(by: state))
    #expect(state.filterRunning && state.waterValuesValid)
    state.apply(OspaCommand.setFilterOverride(.temporarilyOff).simulatedReply(in: state))
    #expect(state.filterOverride == .temporarilyOff)
    #expect(!state.filterRunning && !state.waterValuesValid)
}

@Test func backToTheProgramFollowsTheSchedule() {
    // The summer demo runs all day.
    var state = PoolState.sampleSummer
    state.apply(OspaCommand.setFilterOverride(.temporarilyOff).simulatedReply(in: state))
    state.apply(OspaCommand.setFilterOverride(.none).simulatedReply(in: state))
    #expect(state.filterOverride == .none)
    #expect(state.filterRunning)
}
