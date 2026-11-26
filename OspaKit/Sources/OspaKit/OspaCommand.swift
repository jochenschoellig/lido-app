import Foundation

/// The commands the app may send to the controller.
///
/// A closed list on purpose: every case is a reviewed write. Anything not listed here cannot be sent,
/// in particular the cover (see the safety concept in `docs/SPEC.md`).
public enum OspaCommand: Sendable, Equatable {
    /// Sets the pool's target temperature (`TempSoll_1`).
    case setTargetTemperature(Double)

    /// Range and step of the web app's settings dialog (3–38 °C, 0.2 °C).
    public static let targetTemperatureRange: ClosedRange<Double> = 3...38
    public static let targetTemperatureStep = 0.2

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
        }
    }

    /// Formats like JavaScript's `JSON.stringify`, which the web app uses: 28 → `28`, 28.2 → `28.2`.
    static func jsonNumber(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
