import Foundation

/// Recognizes a running filter backwash.
///
/// The controller has no datapoint for it, and its schedule is set on the display. A backwash shows as the water
/// values turning invalid for about three minutes while the filter pump keeps running; afterwards they continue where
/// they were (seen on two Fridays, see docs/behavior.md, "Filter backwash", in ospa-compactcontrol-api). The same rule
/// as in the Home Assistant integration (`ospa/backwash.py`).
///
/// Rule: a backwash runs while the water values are invalid, the pump runs, and the pump already ran with valid values
/// before they turned invalid. That last part tells it from a pump start, where the values are invalid before the pump
/// runs, and from a pump stop, where the pump stops before the values turn invalid. A low flow at the measuring cell
/// also makes the values invalid: that is no backwash.
public struct BackwashTracker: Sendable {
    public private(set) var running = false
    /// The pump runs and the values were valid since it was last seen off.
    private var ranWithValidValues = false

    public init() {}

    /// Takes the current state and returns `running`.
    @discardableResult
    public mutating func observe(_ state: PoolState) -> Bool {
        // Not reported yet, e.g. between the two messages of the full state.
        guard let valid = state["WasserwerteGueltig"]?.boolValue,
              let pump = state["FilteranlageBetrieb"]?.boolValue else { return running }
        if !pump {
            ranWithValidValues = false
            running = false
        } else if valid {
            ranWithValidValues = true
            running = false
        } else {
            running = ranWithValidValues && state["DurchflussmangelMesswertgeber"]?.boolValue != true
        }
        return running
    }
}
