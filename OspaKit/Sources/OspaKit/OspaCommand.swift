import Foundation

/// The commands the app may send to the controller.
///
/// A closed list on purpose: every case is a reviewed write. Anything not listed here cannot be sent.
/// The cover commands may only be sent behind the safety concept in `docs/SPEC.md` (warning and hold-to-confirm),
/// and they are never tested on the real installation.
public enum OspaCommand: Sendable, Equatable {
    /// Sets the pool's target temperature (`TempSoll_1`).
    case setTargetTemperature(Double)
    /// Switches the underwater light on or off (`Uws1SchwimmbeckenEin`), independent of the scene.
    case setLight(Bool)
    /// Dims the light, 0–100 % (`Uws1SchwimmbeckenDimmer`). The web app offers it only without DMX control.
    case setLightDimmer(Int)
    /// Selects a DMX light scene, 0-based (`AppLichtSzene` with operation 1, like the web app's `change_scene`).
    case selectLightScene(Int)
    /// Asks for a scene's real values before editing it (operation 0, the web app's `get_scene`).
    case loadLightScene(Int)
    /// Shows edited values on the light without saving them (operation 2, `set_scene`).
    case previewLightScene(LightSceneSettings)
    /// Saves edited values for the scene (operation 3, `save_scene`).
    case saveLightScene(LightSceneSettings)
    /// Ends editing without saving, the light returns to the saved values (operation 4, `cancel_scene`).
    case cancelLightSceneEdit(Int)
    /// Opens the cover (`AppAbdeckung`, the web app's `toggle_cover({mode: "open"})`). The cover then moves on its
    /// own until the end position. Sent again while it moves, it stops it (observed 2026-11-28).
    case openCover
    /// Closes the cover (`toggle_cover({mode: "close"})`), and stops it when sent again while it closes.
    case closeCover
    /// Switches the filter pump temporarily on or off, or back to the timer program
    /// (`FilterpumpeVoruebergehendSchalten`, like the web app's buttons). Only allowed in `FilterBetriebsart` 2.
    /// The controller resets a temporary override at the next program start.
    case setFilterOverride(FilterOverride)
    /// Sets the filter mode like the controller's display: continuous, off or timer program (`FilterBetriebsart`
    /// 0/1/2). The web app never sends it; verified on a real controller on 2026-12-30 (API reference 0.6.0).
    /// The display follows, the pump starts or stops about 2.5–3 s later.
    case setFilterMode(FilterMode)
    // The web app's stop frame `[1,1,0,0,0,0,0]` is left out on purpose: it changes the buttons but does not stop
    // the cover (observed 2026-11-28).

    /// Range and step of the web app's settings dialog (3–38 °C, 0.2 °C).
    public static let targetTemperatureRange: ClosedRange<Double> = 3...38
    public static let targetTemperatureStep = 0.2
    public static let lightDimmerRange = 0...100
    /// The web app reads names for up to nine scenes.
    public static let lightSceneRange = 0...8

    /// Clamps to `targetTemperatureRange` and rounds to the 0.2 °C grid, without floating point noise.
    public static func normalizedTargetTemperature(_ value: Double) -> Double {
        let clamped = min(max(value, targetTemperatureRange.lowerBound), targetTemperatureRange.upperBound)
        let steps = (clamped / targetTemperatureStep).rounded()
        return (steps * targetTemperatureStep * 10).rounded() / 10
    }

    /// The text frame to send, e.g. `{"m_TempSoll_1":28.2}`.
    public var frame: String {
        switch self {
        case .setTargetTemperature(let value):
            #"{"m_TempSoll_1":"# + Self.jsonNumber(Self.normalizedTargetTemperature(value)) + "}"
        case .setLight(let on):
            #"{"m_Uws1SchwimmbeckenEin":"# + (on ? "true" : "false") + "}"
        case .setLightDimmer(let value):
            #"{"m_Uws1SchwimmbeckenDimmer":"# + String(Self.clampedDimmer(value)) + "}"
        case .selectLightScene(let scene):
            #"{"m_AppLichtSzene":["# + String(Self.clampedScene(scene)) + ",1,0,0,0,0,0,0]}"
        case .loadLightScene(let scene):
            Self.sceneFrame([Self.clampedScene(scene), 0, 0, 0, 0, 0, 0, 0])
        case .previewLightScene(let settings):
            Self.sceneFrame(settings.values(operation: 2))
        case .saveLightScene(let settings):
            Self.sceneFrame(settings.values(operation: 3))
        case .cancelLightSceneEdit(let scene):
            Self.sceneFrame([Self.clampedScene(scene), 4, 0, 0, 0, 0, 0, 0])
        // Copied verbatim from the web app. The meaning of the last value (15684, 23547861) is unknown.
        case .openCover:
            #"{"m_AppAbdeckung":[1,2,1,0,0,0,15684]}"#
        case .closeCover:
            #"{"m_AppAbdeckung":[1,2,0,0,1,0,23547861]}"#
        case .setFilterOverride(let override):
            #"{"m_FilterpumpeVoruebergehendSchalten":"# + String(override.rawValue) + "}"
        case .setFilterMode(let mode):
            #"{"m_FilterBetriebsart":"# + String(mode.rawValue) + "}"
        }
    }

    /// True once the controller reports the change. It confirms writes by broadcasting the new values.
    public func isConfirmed(by state: PoolState) -> Bool {
        switch self {
        case .setTargetTemperature(let value):
            guard let reported = state.targetTemperature else { return false }
            return abs(reported - Self.normalizedTargetTemperature(value)) < 0.05
        case .setLight(let on):
            return state.lightOn == on
        case .setLightDimmer(let value):
            return state.lightDimmer == Self.clampedDimmer(value)
        case .selectLightScene(let scene):
            return state.lightScene == Self.clampedScene(scene)
        // Not verified on the real controller yet: the web app waits for `AppLichtSzene` to report the scene after
        // `get`; for the other operations we expect it to report the values like after a selection.
        case .loadLightScene(let scene), .cancelLightSceneEdit(let scene):
            return state.reportedLightSceneSettings?.scene == Self.clampedScene(scene)
        case .previewLightScene(let settings), .saveLightScene(let settings):
            return settings.matches(state.reportedLightSceneSettings)
        // Necessary, not sufficient: the value is the same for a second press. `PoolStore` also waits for a new
        // press report (`PoolState.coverPressReports`).
        case .openCover:
            return state.cover.lastButton == .open
        case .closeCover:
            return state.cover.lastButton == .close
        case .setFilterOverride(let override):
            return state.filterOverride == override
        case .setFilterMode(let mode):
            return state.filterMode == mode
        }
    }

    /// What the controller reports back after this command, as observed on the real installation. Used by the
    /// demo mode to behave like the controller.
    public func simulatedReply(in state: PoolState) -> [String: DatapointValue] {
        switch self {
        case .setTargetTemperature(let value):
            return ["m_TempSoll_1": .number(Self.normalizedTargetTemperature(value))]
        case .setLight(let on):
            return ["m_Uws1SchwimmbeckenEin": .bool(on)]
        case .setLightDimmer(let value):
            return ["m_Uws1SchwimmbeckenDimmer": .number(Double(Self.clampedDimmer(value)))]
        case .selectLightScene(let scene):
            let scene = Self.clampedScene(scene)
            var reply: [String: DatapointValue] = [
                "m_LichtSzene": .number(Double(scene)),
                "m_Uws1SchwimmbeckenDimmer": .number(scene == 0 ? 100 : 0),
            ]
            if let colors = state.lightScenes.first(where: { $0.number == scene }) {
                reply["m_AppLichtSzene"] = .array([scene, 0, colors.red, colors.green, colors.blue, colors.white,
                                                   colors.speed, colors.colorChange ? 1 : 0].map(Double.init))
            }
            return reply
        case .loadLightScene(let scene), .cancelLightSceneEdit(let scene):
            let scene = Self.clampedScene(scene)
            guard let button = state.lightScenes.first(where: { $0.number == scene }) else { return [:] }
            return ["m_AppLichtSzene": .array(LightSceneSettings(button).values(operation: 0).map(Double.init))]
        case .previewLightScene(let settings):
            return ["m_AppLichtSzene": .array(settings.values(operation: 0).map(Double.init))]
        case .saveLightScene(let settings):
            // Assumed: the controller also updates the button colors (not verified yet).
            var reply: [String: DatapointValue] = [
                "m_AppLichtSzene": .array(settings.values(operation: 0).map(Double.init)),
            ]
            if var buttons = state.datapoints["AppLichtBtnFarben"]?.arrayValue {
                let s = settings.clamped
                let start = 2 + 6 * s.scene
                if buttons.count >= start + 6 {
                    buttons.replaceSubrange(start ..< start + 6, with: [s.red, s.green, s.blue, s.white, s.speed,
                                                                       s.colorChange ? 1 : 0].map(Double.init))
                    reply["m_AppLichtBtnFarben"] = .array(buttons)
                }
            }
            return reply
        // Observed 2026-11-28: the pressed button at once, nothing when the cover arrives.
        case .openCover:
            return ["m_AppAbdeckung": .array(CoverStatus.openPressed)]
        case .closeCover:
            return ["m_AppAbdeckung": .array(CoverStatus.closePressed)]
        // Observed: the override at once, the pump about 2 s later and the water values valid after 3 s; the demo
        // applies them together. Back to the program, the pump follows the timer program.
        case .setFilterOverride(let override):
            let running = switch override {
            case .temporarilyOn: true
            case .temporarilyOff: false
            case .none: if case .runningUntil? = state.filterSchedule?.status(at: .now) { true } else { false }
            }
            return [
                "m_FilterpumpeVoruebergehendSchalten": .number(Double(override.rawValue)),
                "m_SbEin": .bool(running), "m_FilteranlageBetrieb": .bool(running), "m_WasserwerteGueltig": .bool(running),
            ]
        // API reference 0.6.0: the mode at once, the pump 2.5–3 s later; "Aus" resets the override (seen on the
        // display). Back to the program, the pump follows the timer program.
        case .setFilterMode(let mode):
            let running = switch mode {
            case .on: true
            case .off: false
            case .program: if case .runningUntil? = state.filterSchedule?.status(at: .now) { true } else { false }
            }
            var reply: [String: DatapointValue] = [
                "m_FilterBetriebsart": .number(Double(mode.rawValue)),
                "m_SbEin": .bool(running), "m_FilteranlageBetrieb": .bool(running), "m_WasserwerteGueltig": .bool(running),
            ]
            if mode != .program { reply["m_FilterpumpeVoruebergehendSchalten"] = .number(0) }
            return reply
        }
    }

    private static func sceneFrame(_ values: [Int]) -> String {
        #"{"m_AppLichtSzene":["# + values.map(String.init).joined(separator: ",") + "]}"
    }

    static func clampedDimmer(_ value: Int) -> Int {
        min(max(value, lightDimmerRange.lowerBound), lightDimmerRange.upperBound)
    }

    static func clampedScene(_ value: Int) -> Int {
        min(max(value, lightSceneRange.lowerBound), lightSceneRange.upperBound)
    }

    /// Formats like JavaScript's `JSON.stringify`, which the web app uses: 28 → `28`, 28.2 → `28.2`.
    static func jsonNumber(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
