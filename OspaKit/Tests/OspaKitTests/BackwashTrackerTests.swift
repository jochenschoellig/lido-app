import Foundation
import Testing
@testable import OspaKit

/// The rule that recognizes a running filter backwash, and that it is no pump start (same cases as in the
/// Home Assistant integration's `tests/test_backwash.py`).
@Suite struct BackwashTrackerTests {
    private static let values: [String: DatapointValue] = [
        "TempIst_1_2": .number(5.5), "pHIst": .number(7.12), "ChlorIst": .number(0.62), "RedoxIst": .number(741),
    ]

    private func state(pump: Bool = true, valid: Bool = true, extra: [String: DatapointValue] = [:]) -> PoolState {
        var datapoints = Self.values.merging(extra) { $1 }
        datapoints["FilteranlageBetrieb"] = .bool(pump)
        datapoints["WasserwerteGueltig"] = .bool(valid)
        return PoolState(datapoints: datapoints)
    }

    @Test func backwashWhileThePumpRuns() {
        // As on 2026-12-04 and 2026-12-11: the values are invalid for three minutes at 13:00.
        var tracker = BackwashTracker()
        #expect(tracker.observe(state()) == false)
        #expect(tracker.observe(state(valid: false)) == true)
        // The fresh water valve opens a second before the values are valid again.
        #expect(tracker.observe(state(valid: false, extra: ["MvFrischwasser": .bool(true)])) == true)
        #expect(tracker.observe(state(extra: ["MvFrischwasser": .bool(true)])) == false)
    }

    @Test func noBackwashAtAPumpStart() {
        var tracker = BackwashTracker()
        #expect(tracker.observe(state(pump: false, valid: false)) == false)
        // The pump reports running about a second before the values are valid.
        #expect(tracker.observe(state(valid: false)) == false)
        #expect(tracker.observe(state()) == false)
    }

    @Test func noBackwashAtAPumpStop() {
        // The pump stops 0.5 to 1 s before the values turn invalid.
        var tracker = BackwashTracker()
        tracker.observe(state())
        #expect(tracker.observe(state(pump: false)) == false)
        #expect(tracker.observe(state(pump: false, valid: false)) == false)
    }

    @Test func noBackwashWhenConnectedToInvalidValues() {
        // Nobody knows why the values are invalid when the first state shows it.
        var tracker = BackwashTracker()
        #expect(tracker.observe(state(valid: false)) == false)
    }

    @Test func lowFlowIsNoBackwash() {
        var tracker = BackwashTracker()
        tracker.observe(state())
        #expect(tracker.observe(state(valid: false, extra: ["DurchflussmangelMesswertgeber": .bool(true)])) == false)
    }

    @Test func missingDatapointsKeepTheLastResult() {
        var tracker = BackwashTracker()
        tracker.observe(state())
        tracker.observe(state(valid: false))
        #expect(tracker.observe(PoolState()) == true)
    }

    @Test func valuesAfterABackwashAreNotSettling() {
        let start = Date(timeIntervalSince1970: 0)
        var tracker = SettlingTracker()
        tracker.observe(state(), at: start)
        tracker.observe(state(valid: false), at: start + 1)
        #expect(tracker.backwash.running)
        #expect(tracker.evaluate(at: start + 1) == false)
        tracker.observe(state(), at: start + 181)
        #expect(tracker.backwash.running == false)
        #expect(tracker.evaluate(at: start + 181) == false)
        #expect(tracker.evaluate(at: start + 200) == false)
    }

    @Test func aPumpStartAfterABackwashStillSettles() {
        let start = Date(timeIntervalSince1970: 0)
        var tracker = SettlingTracker()
        tracker.observe(state(), at: start)
        tracker.observe(state(valid: false), at: start + 1)
        tracker.observe(state(pump: false, valid: false), at: start + 2)
        tracker.observe(state(valid: false), at: start + 100)
        tracker.observe(state(extra: ["TempIst_1_2": .number(21.0)]), at: start + 101)
        #expect(tracker.evaluate(at: start + 101) == true)
    }
}
