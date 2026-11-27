import Foundation

/// The commands the app may send to the controller.
///
/// A closed list on purpose: every case is a reviewed write. Anything not listed here cannot be sent,
/// in particular the cover (see the safety concept in `docs/SPEC.md`).
public enum OspaCommand: Sendable, Equatable {
    /// Sets the pool's target temperature (`TempSoll_1`).
    case setTargetTemperature(Double)
    /// Switches the underwater light on or off (`Uws1SchwimmbeckenEin`), independent of the scene.
    case setLight(Bool)
    /// Dims the light, 0–100 % (`Uws1SchwimmbeckenDimmer`). The web app offers it only without DMX control.
    case setLightDimmer(Int)
    /// Selects a DMX light scene, 0-based (`AppLichtSzene` with operation 1, like the web app's `change_scene`).
    case selectLightScene(Int)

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
        }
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
