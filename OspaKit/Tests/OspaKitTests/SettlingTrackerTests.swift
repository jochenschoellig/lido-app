import Foundation
import Testing
@testable import OspaKit

@Suite struct SettlingTrackerTests {
    private struct Frame: Decodable {
        let t: String
        let data: String
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Berlin")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()

    private func date(_ text: String) -> Date { Self.formatter.date(from: "2026-11-26T" + text)! }

    /// Replays the real pump start of 2026-11-26 (pump on at 08:52:04) and evaluates once per second.
    /// Returns the evaluation result for each second.
    private func replayPumpStart() throws -> [Date: Bool] {
        let url = try #require(Bundle.module.url(forResource: "pump_start", withExtension: "jsonl", subdirectory: "Fixtures"))
        let frames = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n")
            .map { try JSONDecoder().decode(Frame.self, from: Data($0.utf8)) }

        var state = PoolState()
        var tracker = SettlingTracker()
        var results: [Date: Bool] = [:]
        var frameIndex = 0
        var now = date("08:51:40")
        while now <= date("09:01:00") {
            while frameIndex < frames.count, let frameDate = Self.formatter.date(from: frames[frameIndex].t), frameDate <= now {
                state.apply(json: Data(frames[frameIndex].data.utf8))
                tracker.observe(state, at: frameDate)
                frameIndex += 1
            }
            results[now] = tracker.evaluate(at: now)
            now = now.addingTimeInterval(1)
        }
        return results
    }

    @Test func notSettlingWhilePumpIsOff() throws {
        let results = try replayPumpStart()
        #expect(results[date("08:52:00")] == false)
    }

    @Test func settlingRightAfterPumpStartAndWhileTemperatureFalls() throws {
        let results = try replayPumpStart()
        #expect(results[date("08:52:06")] == true)
        #expect(results[date("08:53:30")] == true)
        #expect(results[date("08:55:00")] == true)
    }

    @Test func settledOnceTemperatureOnlyFlickers() throws {
        let results = try replayPumpStart()
        // From 08:59 the temperature only flickers between 5.0 and 5.1 °C.
        #expect(results[date("08:59:30")] == false)
        // Latched: the chlorine jump around 09:00:15 does not bring the hint back.
        #expect(results[date("09:00:20")] == false)
    }

    @Test func settlesWithinAFewMinutes() throws {
        let results = try replayPumpStart()
        let settled = results.filter { $0.key > date("08:52:06") && !$0.value }.keys.min()
        let seconds = try #require(settled).timeIntervalSince(date("08:52:04"))
        #expect((120...420).contains(seconds))
    }

    @Test func validValuesAtFirstObservationCountAsSettled() {
        var tracker = SettlingTracker()
        tracker.observe(.sampleSummer, at: .now)
        #expect(tracker.evaluate(at: .now) == false)
    }
}
