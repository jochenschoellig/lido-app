import Testing
@testable import OspaKit

@Test func coverFramesMatchTheWebApp() {
    #expect(OspaCommand.openCover.frame == #"{"m_AppAbdeckung":[1,2,1,0,0,0,15684]}"#)
    #expect(OspaCommand.closeCover.frame == #"{"m_AppAbdeckung":[1,2,0,0,1,0,23547861]}"#)
    #expect(OspaCommand.stopCover.frame == #"{"m_AppAbdeckung":[1,1,0,0,0,0,0]}"#)
}

@Test func coverPositionFromAppAbdeckung() {
    #expect(CoverStatus(raw: [1, 0, 0, 0, 0, 1, 0]).position == .closed)  // the real snapshot
    #expect(CoverStatus(raw: CoverStatus.openState).position == .open)
    #expect(CoverStatus(raw: [1, 0, 1, 0, 0, 0, 0]).position == .opening)
    #expect(CoverStatus(raw: [1, 0, 0, 0, 1, 0, 0]).position == .closing)
    #expect(CoverStatus(raw: [1, 0, 0, 0, 0, 0, 0]).position == .between)
}

@Test func coverCommandsAreConfirmedByTheMovement() {
    var state = PoolState.sampleWinter
    state.apply(OspaCommand.openCover.simulatedReply(in: state))
    #expect(state.cover.opening)
    #expect(OspaCommand.openCover.isConfirmed(by: state))
    state.apply(OspaCommand.stopCover.simulatedReply(in: state))
    #expect(OspaCommand.stopCover.isConfirmed(by: state))
    #expect(state.cover.position == .between)
}

@Test func coverFaultsLockTheCover() {
    var state = PoolState.sampleWinter
    #expect(state.coverFault == nil)
    state.apply(["m_AbdeckungZeitueberschreitung": .bool(true)])
    #expect(state.coverFault != nil)
}
