import Foundation

/// One of the RGBW light scenes of an installation with DMX light control (`AppLichtBtnFarben`).
///
/// The values are the ones the web app uses to color its scene buttons. They resemble the scene's real DMX colors
/// but are not identical, so they are display colors only.
public struct LightScene: Sendable, Equatable, Identifiable {
    /// 0-based, as in `LichtSzene` and the commands. The web app labels the buttons 1…6.
    public let number: Int
    public let red: Int
    public let green: Int
    public let blue: Int
    public let white: Int
    public let speed: Int
    /// The scene cycles through colors instead of showing one.
    public let colorChange: Bool

    public var id: Int { number }

    public init(number: Int, red: Int, green: Int, blue: Int, white: Int, speed: Int, colorChange: Bool) {
        self.number = number
        self.red = red
        self.green = green
        self.blue = blue
        self.white = white
        self.speed = speed
        self.colorChange = colorChange
    }

    /// Parses `AppLichtBtnFarben`: two header values, then six per scene (red, green, blue, white, speed, mode).
    static func scenes(from raw: [Double]) -> [LightScene] {
        guard raw.count >= 8 else { return [] }
        let values = raw.dropFirst(2).map { Int($0) }
        return stride(from: 0, to: values.count - 5, by: 6).enumerated().map { index, start in
            let v = Array(values[start ..< start + 6])
            return LightScene(number: index, red: v[0], green: v[1], blue: v[2], white: v[3], speed: v[4],
                              colorChange: v[5] != 0)
        }
    }

    /// "langsam", "mittel" or "schnell" for the color change speed (0 = slow, 255 = fast, seen by the user).
    public var speedName: String { Self.speedName(speed) }

    /// SF Symbol for the color change speed: a gauge whose needle follows the speed (user request).
    public var speedSymbol: String { Self.speedSymbol(speed) }

    public static func speedName(_ speed: Int) -> String {
        let percent = Double(speed) / 255
        return percent <= 1.0 / 3 ? "langsam" : percent >= 2.0 / 3 ? "schnell" : "mittel"
    }

    /// The gauge exists with the needle at 0, 33, 50, 67 and 100 %, so this picks the nearest.
    public static func speedSymbol(_ speed: Int) -> String {
        let percent = Double(speed) / 255 * 100
        let step = [0, 33, 50, 67, 100].min { abs(Double($0) - percent) < abs(Double($1) - percent) }!
        return "gauge.with.dots.needle.\(step)percent"
    }

    /// A German color name for labels and VoiceOver, e.g. "Gelb", "Weiß" or "Farbwechsel".
    public var colorName: String {
        if colorChange { return "Farbwechsel" }
        let r = Double(red) / 255, g = Double(green) / 255, b = Double(blue) / 255
        let maxValue = max(r, g, b), minValue = min(r, g, b)
        guard maxValue > 0 else { return "Aus" }
        let saturation = (maxValue - minValue) / maxValue
        if saturation < 0.25 { return "Weiß" }
        var hue: Double
        let delta = maxValue - minValue
        if maxValue == r { hue = (g - b) / delta } else if maxValue == g { hue = 2 + (b - r) / delta } else { hue = 4 + (r - g) / delta }
        hue = (hue * 60).truncatingRemainder(dividingBy: 360)
        if hue < 0 { hue += 360 }
        switch hue {
        case ..<15, 345...: return "Rot"
        case ..<40: return "Orange"
        case ..<70: return "Gelb"
        case ..<160: return "Grün"
        case ..<200: return "Türkis"
        case ..<250: return "Blau"
        case ..<290: return "Violett"
        default: return "Pink"
        }
    }
}

extension PoolState {
    /// DMX light control with RGBW scenes (`DmxLichtsteuerungVorhanden`).
    public var hasDmxLight: Bool { bool("DmxLichtsteuerungVorhanden") }
    /// Active scene, 0-based (`LichtSzene`).
    public var lightScene: Int? { datapoints["LichtSzene"]?.intValue }
    /// The scenes the web app offers (six on this installation).
    public var lightScenes: [LightScene] {
        hasDmxLight ? LightScene.scenes(from: datapoints["AppLichtBtnFarben"]?.arrayValue ?? []) : []
    }
    /// Like the web app: the dimmer is only offered for dimmable lights without DMX control. With DMX, the
    /// controller sets `Uws1SchwimmbeckenDimmer` itself (100 for scene 0, 0 for the color scenes).
    public var lightDimmerAvailable: Bool { lightDimmable && !hasDmxLight }
}
