import Foundation

/// A light scene's real DMX values as `AppLichtSzene` reports them and the scene editor sends them:
/// `[scene, operation, red, green, blue, white, speed, mode]`. Unlike `LightScene` (the button colors of
/// `AppLichtBtnFarben`) these are the values the light actually shows.
public struct LightSceneSettings: Sendable, Equatable {
    public var scene: Int
    public var red: Int
    public var green: Int
    public var blue: Int
    public var white: Int
    /// Color change speed, 0–255 without a unit (the web app's slider has no scale either).
    public var speed: Int
    public var colorChange: Bool

    public init(scene: Int, red: Int, green: Int, blue: Int, white: Int, speed: Int, colorChange: Bool) {
        self.scene = scene
        self.red = red
        self.green = green
        self.blue = blue
        self.white = white
        self.speed = speed
        self.colorChange = colorChange
    }

    /// Starting values from the scene's button color, until the controller reports the real ones.
    public init(_ button: LightScene) {
        self.init(scene: button.number, red: button.red, green: button.green, blue: button.blue, white: button.white,
                  speed: button.speed, colorChange: button.colorChange)
    }

    /// All channel values clamped to 0–255.
    public var clamped: LightSceneSettings {
        func c(_ v: Int) -> Int { min(max(v, 0), 255) }
        return LightSceneSettings(scene: OspaCommand.clampedScene(scene), red: c(red), green: c(green), blue: c(blue),
                                  white: c(white), speed: c(speed), colorChange: colorChange)
    }

    /// The array for `m_AppLichtSzene` with the given operation.
    func values(operation: Int) -> [Int] {
        let s = clamped
        return [s.scene, operation, s.red, s.green, s.blue, s.white, s.speed, s.colorChange ? 1 : 0]
    }

    /// Same scene and values (the reported array always has operation 0).
    func matches(_ other: LightSceneSettings?) -> Bool {
        guard let other else { return false }
        return values(operation: 0) == other.values(operation: 0)
    }

    /// A German color name, see `LightScene.colorName`.
    public var colorName: String {
        LightScene(number: scene, red: red, green: green, blue: blue, white: white, speed: speed,
                   colorChange: colorChange).colorName
    }
}

extension PoolState {
    /// The scene the controller last reported with its real values (`AppLichtSzene`), e.g. after a
    /// `loadLightScene` request.
    public var reportedLightSceneSettings: LightSceneSettings? {
        guard let raw = datapoints["AppLichtSzene"]?.arrayValue, raw.count >= 8 else { return nil }
        let v = raw.map { Int($0) }
        return LightSceneSettings(scene: v[0], red: v[2], green: v[3], blue: v[4], white: v[5], speed: v[6],
                                  colorChange: v[7] != 0)
    }
}
