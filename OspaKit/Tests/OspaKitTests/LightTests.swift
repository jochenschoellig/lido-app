import Foundation
import Testing
@testable import OspaKit

@Suite struct LightTests {
    private func capturedState() throws -> PoolState {
        let url = try #require(Bundle.module.url(forResource: "login_snapshot", withExtension: "json", subdirectory: "Fixtures"))
        struct Frame: Decodable { let data: String }
        var state = PoolState()
        for frame in try JSONDecoder().decode([Frame].self, from: Data(contentsOf: url)) {
            state.apply(json: Data(frame.data.utf8))
        }
        return state
    }

    @Test func framesLookLikeTheWebApp() {
        // toggle_light, dim_light and change_scene in the web app's store.
        #expect(OspaCommand.setLight(true).frame == #"{"m_Uws1SchwimmbeckenEin":true}"#)
        #expect(OspaCommand.setLight(false).frame == #"{"m_Uws1SchwimmbeckenEin":false}"#)
        #expect(OspaCommand.setLightDimmer(70).frame == #"{"m_Uws1SchwimmbeckenDimmer":70}"#)
        #expect(OspaCommand.setLightDimmer(140).frame == #"{"m_Uws1SchwimmbeckenDimmer":100}"#)
        #expect(OspaCommand.selectLightScene(2).frame == #"{"m_AppLichtSzene":[2,1,0,0,0,0,0,0]}"#)
        #expect(OspaCommand.selectLightScene(-1).frame == #"{"m_AppLichtSzene":[0,1,0,0,0,0,0,0]}"#)
    }

    @Test func capturedInstallationHasSixDmxScenes() throws {
        let state = try capturedState()
        #expect(state.hasDmxLight)
        #expect(state.lightScene == 0)
        #expect(!state.lightDimmerAvailable)
        let scenes = state.lightScenes
        #expect(scenes.count == 6)
        #expect(scenes.map(\.colorName) == ["Weiß", "Weiß", "Gelb", "Weiß", "Grün", "Farbwechsel"]
            .map { String(localized: String.LocalizationValue($0), bundle: .ospaKit) })
        #expect(scenes[2] == LightScene(number: 2, red: 255, green: 255, blue: 0, white: 0, speed: 0, colorChange: false))
        #expect(scenes[5].colorChange && scenes[5].speed == 177)
    }

    @Test func dimmerOnlyWithoutDmx() {
        var state = PoolState()
        state.apply(["m_LichtDimmbar": .bool(true), "m_DmxLichtsteuerungVorhanden": .bool(false)])
        #expect(state.lightDimmerAvailable)
        #expect(state.lightScenes.isEmpty)
    }

    @Test func sceneSelectionIsConfirmedByTheReplyTheControllerSends() throws {
        var state = try capturedState()
        let command = OspaCommand.selectLightScene(4)
        #expect(!command.isConfirmed(by: state))
        // Observed on 2026-11-26: scene, its colors and the dimmer arrive together.
        let reply = command.simulatedReply(in: state)
        #expect(reply["m_AppLichtSzene"] == .array([4, 0, 36, 255, 80, 0, 0, 0]))
        #expect(reply["m_Uws1SchwimmbeckenDimmer"] == .number(0))
        state.apply(reply)
        #expect(command.isConfirmed(by: state))
        #expect(state.lightDimmer == 0)
    }

    @Test func switchingIsConfirmedByTheReportedState() throws {
        var state = try capturedState()
        #expect(!state.lightOn)
        #expect(OspaCommand.setLight(false).isConfirmed(by: state))
        #expect(!OspaCommand.setLight(true).isConfirmed(by: state))
        state.apply(OspaCommand.setLight(true).simulatedReply(in: state))
        #expect(OspaCommand.setLight(true).isConfirmed(by: state))
    }
}
