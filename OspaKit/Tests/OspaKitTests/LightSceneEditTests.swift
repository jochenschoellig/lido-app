import Testing
@testable import OspaKit

@Suite struct LightSceneEditTests {
    private let yellow = LightSceneSettings(scene: 2, red: 255, green: 255, blue: 0, white: 0, speed: 0, colorChange: false)

    @Test func framesLookLikeTheWebApp() {
        // get_scene, set_scene, save_scene and cancel_scene in the web app's store.
        #expect(OspaCommand.loadLightScene(2).frame == #"{"m_AppLichtSzene":[2,0,0,0,0,0,0,0]}"#)
        #expect(OspaCommand.previewLightScene(yellow).frame == #"{"m_AppLichtSzene":[2,2,255,255,0,0,0,0]}"#)
        #expect(OspaCommand.saveLightScene(yellow).frame == #"{"m_AppLichtSzene":[2,3,255,255,0,0,0,0]}"#)
        #expect(OspaCommand.cancelLightSceneEdit(2).frame == #"{"m_AppLichtSzene":[2,4,0,0,0,0,0,0]}"#)
        var change = yellow
        change.colorChange = true
        change.speed = 300
        change.red = -5
        #expect(OspaCommand.saveLightScene(change).frame == #"{"m_AppLichtSzene":[2,3,0,255,0,0,255,1]}"#)
    }

    @Test func reportedSettingsConfirmTheEdit() {
        var state = PoolState()
        state.apply(["m_AppLichtSzene": .array([2, 0, 255, 255, 0, 0, 0, 0])])
        #expect(state.reportedLightSceneSettings == yellow)
        #expect(OspaCommand.loadLightScene(2).isConfirmed(by: state))
        #expect(!OspaCommand.loadLightScene(3).isConfirmed(by: state))
        #expect(OspaCommand.saveLightScene(yellow).isConfirmed(by: state))
        var green = yellow
        green.red = 36
        #expect(!OspaCommand.previewLightScene(green).isConfirmed(by: state))
    }

    @Test func savingUpdatesTheButtonInTheDemo() {
        var state = PoolState()
        state.apply(["m_DmxLichtsteuerungVorhanden": .bool(true),
                     "m_AppLichtBtnFarben": .array([255, 1] + Array(repeating: 0, count: 36))])
        let turquoise = LightSceneSettings(scene: 1, red: 0, green: 230, blue: 200, white: 30, speed: 0, colorChange: false)
        state.apply(OspaCommand.saveLightScene(turquoise).simulatedReply(in: state))
        #expect(state.lightScenes[1] == LightScene(number: 1, red: 0, green: 230, blue: 200, white: 30, speed: 0,
                                                   colorChange: false))
        #expect(OspaCommand.saveLightScene(turquoise).isConfirmed(by: state))
    }
}

@Test func speedGaugeFollowsTheSpeed() {
    #expect(LightScene.speedSymbol(0) == "gauge.with.dots.needle.0percent")
    #expect(LightScene.speedSymbol(128) == "gauge.with.dots.needle.50percent")
    #expect(LightScene.speedSymbol(177) == "gauge.with.dots.needle.67percent")
    #expect(LightScene.speedSymbol(255) == "gauge.with.dots.needle.100percent")
    #expect(LightScene.speedName(0) == String(localized: "langsam", bundle: .ospaKit))
    #expect(LightScene.speedName(128) == String(localized: "mittel", bundle: .ospaKit))
    #expect(LightScene.speedName(255) == String(localized: "schnell", bundle: .ospaKit))
}
