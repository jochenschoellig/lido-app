import Foundation
import Testing
@testable import OspaKit

/// Setting the filter mode (`FilterBetriebsart`), API reference 0.6.0.
@Test func filterModeFramesMatchTheAPIReference() {
    #expect(OspaCommand.setFilterMode(.on).frame == #"{"m_FilterBetriebsart":0}"#)
    #expect(OspaCommand.setFilterMode(.off).frame == #"{"m_FilterBetriebsart":1}"#)
    #expect(OspaCommand.setFilterMode(.program).frame == #"{"m_FilterBetriebsart":2}"#)
}

@Test func filterModeIsConfirmedByTheReportedValue() {
    var state = PoolState.sampleContinuous
    #expect(!OspaCommand.setFilterMode(.program).isConfirmed(by: state))
    #expect(OspaCommand.setFilterMode(.on).isConfirmed(by: state))
    state.apply(["m_FilterBetriebsart": .number(2)])
    #expect(OspaCommand.setFilterMode(.program).isConfirmed(by: state))
}

@Test func backToTheProgramFromContinuousFollowsTheSchedule() {
    // The summer demo's program runs all day.
    var state = PoolState.sampleSummer
    state.apply(OspaCommand.setFilterMode(.on).simulatedReply(in: state))
    #expect(state.filterMode == .on && state.filterRunning)
    state.apply(OspaCommand.setFilterMode(.program).simulatedReply(in: state))
    #expect(state.filterMode == .program)
    #expect(state.filterRunning && state.waterValuesValid)
}

@Test func backToTheProgramFromOffStartsThePumpInAWindow() {
    var state = PoolState.sampleSummer
    state.apply(OspaCommand.setFilterMode(.off).simulatedReply(in: state))
    #expect(state.filterMode == .off && !state.filterRunning && !state.waterValuesValid)
    state.apply(OspaCommand.setFilterMode(.program).simulatedReply(in: state))
    #expect(state.filterRunning)
}

/// Seen on the display: "Aus" resets a temporary override.
@Test func switchingOffResetsTheOverride() {
    var state = PoolState.sampleWinter
    state.apply(OspaCommand.setFilterOverride(.temporarilyOn).simulatedReply(in: state))
    state.apply(OspaCommand.setFilterMode(.off).simulatedReply(in: state))
    #expect(state.filterOverride == .none)
}
