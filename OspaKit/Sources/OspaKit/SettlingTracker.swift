import Foundation

/// Detects whether the water values are still settling after the filter pump started.
///
/// Right after a pump start the controller already reports `WasserwerteGueltig = true`, but the
/// probes still measure the water that stood in the equipment room. On 2026-11-26 the temperature
/// fell from 21.0 °C to about 5 °C within a few minutes (see docs/behavior.md in ospa-compactcontrol-api).
///
/// Rule (requested by the user): the values are settled once, within the last `window`, every
/// value only moved inside a small corridor. Settling starts only when a pump start is observed
/// (invalid → valid). It is latched: once settled, later jumps (e.g. chlorine dosing) do not bring
/// the hint back until the pump stops and starts again. Valid values after a filter backwash
/// (`BackwashTracker`) are no pump start: they continue where they were.
public struct SettlingTracker: Sendable {
    public struct Corridor: Sendable {
        public var temperature = 0.1
        public var pH = 0.02
        public var chlorine = 0.03
        public var redox = 3.0
        public init() {}
    }

    struct Sample: Sendable {
        let date: Date
        let values: [Double?]
    }

    public let window: TimeInterval
    public let corridor: Corridor

    private var samples: [Sample] = []
    private var settlingSince: Date?
    /// Whether the last observed state had invalid water values. `nil` before the first observation.
    private var lastWasInvalid: Bool?
    /// Fed by `observe`; tells whether a filter backwash runs.
    public private(set) var backwash = BackwashTracker()

    public init(window: TimeInterval = 30, corridor: Corridor = Corridor()) {
        self.window = window
        self.corridor = corridor
    }

    public mutating func observe(_ state: PoolState, at date: Date) {
        let afterBackwash = backwash.running
        backwash.observe(state)
        guard state.waterValuesValid else {
            samples = []
            settlingSince = nil
            lastWasInvalid = true
            return
        }
        if lastWasInvalid == true, !afterBackwash {
            // Pump start observed: values become valid but are not settled yet.
            settlingSince = date
            samples = []
        }
        lastWasInvalid = false
        guard settlingSince != nil else { return }
        let values = [state.waterTemperature, state.pH, state.chlorine, state.redox]
        if samples.last?.values != values {
            samples.append(Sample(date: date, values: values))
        }
    }

    /// Evaluates the rule at `now` and latches the result. Returns whether the values are still settling.
    public mutating func evaluate(at now: Date) -> Bool {
        guard let since = settlingSince else { return false }
        if now.timeIntervalSince(since) < window { return true }

        let windowStart = now.addingTimeInterval(-window)
        // The value held at the start of the window counts too, because the controller only sends changes.
        let held = samples.last { $0.date <= windowStart }
        let relevant = (held.map { [$0] } ?? []) + samples.filter { $0.date > windowStart }
        let limits = [corridor.temperature, corridor.pH, corridor.chlorine, corridor.redox]

        let settled = limits.indices.allSatisfy { index in
            let values = relevant.compactMap { $0.values[index] }
            guard let low = values.min(), let high = values.max() else { return true }
            return high - low <= limits[index] + 1e-9
        }
        if settled {
            settlingSince = nil
            samples = []
            return false
        }
        // Drop samples that can no longer matter.
        if let held, let index = samples.firstIndex(where: { $0.date == held.date }) {
            samples.removeFirst(index)
        }
        return true
    }
}
