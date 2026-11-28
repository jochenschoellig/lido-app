import Testing
@testable import OspaKit

@Test func coverFramesMatchTheWebApp() {
    #expect(OspaCommand.openCover.frame == #"{"m_AppAbdeckung":[1,2,1,0,0,0,15684]}"#)
    #expect(OspaCommand.closeCover.frame == #"{"m_AppAbdeckung":[1,2,0,0,1,0,23547861]}"#)
}

@Test func lastButtonFromAppAbdeckung() {
    #expect(CoverStatus(raw: [1, 0, 0, 0, 0, 1, 0]).lastButton == .close)  // the real snapshot
    #expect(CoverStatus(raw: [1, 0, 0, 1, 0, 0, 0]).lastButton == .open)
    #expect(CoverStatus(raw: [1, 0, 0, 0, 0, 0, 0]).lastButton == .none)  // after the web app's stop button
    #expect(CoverStatus(raw: []).lastButton == .none)
}

/// The recording of 2026-11-28: every press is a message of its own, also a second press of the same button,
/// while the full state of each login does not count.
@Test func pressReportsFromTheRecording() {
    var state = PoolState()
    let login: [String: DatapointValue] = [
        "m_AbdeckungVorhanden": .bool(true), "m_WebAbdeckungSichtbar": .bool(true),
        "m_AppAbdeckung": .array([1, 0, 0, 0, 0, 1, 0]),
    ]
    state.apply(login)
    #expect(state.coverPressReports == 0)
    state.apply(["m_AppAbdeckung": .array([1, 0, 0, 1, 0, 0, 0])])  // 11:34:39 open
    state.apply(["m_AppAbdeckung": .array([1, 0, 0, 1, 0, 0, 0])])  // the same button again
    #expect(state.coverPressReports == 2)
    #expect(state.cover.lastButton == .open)
    state.apply(login)  // another device logs in
    #expect(state.coverPressReports == 2)
}

@Test func coverCommandsReplyWithTheButton() {
    var state = PoolState.sampleWinter
    let before = state.coverPressReports
    state.apply(OspaCommand.openCover.simulatedReply(in: state))
    #expect(state.cover.lastButton == .open)
    #expect(OspaCommand.openCover.isConfirmed(by: state))
    #expect(state.coverPressReports == before + 1)
    state.apply(OspaCommand.closeCover.simulatedReply(in: state))
    #expect(OspaCommand.closeCover.isConfirmed(by: state))
}

@Test func coverFaultsLockTheCover() {
    var state = PoolState.sampleWinter
    #expect(state.coverFault == nil)
    state.apply(["m_AbdeckungZeitueberschreitung": .bool(true)])
    #expect(state.coverFault != nil)
}
