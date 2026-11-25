import Foundation
import Testing
@testable import OspaKit

@Suite struct FilterScheduleTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    /// The real program captured on 2026-11-24: daily 12:00-16:00, second window disabled.
    private let captured = FilterSchedule(raw: [43200, 57600, 254, 46800, 86400, 0, 0, 0, 0, 2])!

    @Test func parsesWindows() {
        #expect(captured.windows.count == 3)
        #expect(captured.enabledWindows == [.init(start: 43200, end: 57600, weekdayMask: 254)])
        #expect(FilterSchedule(raw: [1, 2, 3]) == nil)
    }

    @Test func beforeWindowShowsNextStartToday() {
        #expect(captured.status(at: date(25, 9), calendar: calendar) == .nextStart(date(25, 12)))
    }

    @Test func insideWindowShowsEnd() {
        #expect(captured.status(at: date(25, 13, 30), calendar: calendar) == .runningUntil(date(25, 16)))
    }

    @Test func afterWindowShowsNextStartTomorrow() {
        #expect(captured.status(at: date(25, 21, 46), calendar: calendar) == .nextStart(date(26, 12)))
    }

    @Test func noEnabledWindowMeansNoProgram() {
        let empty = FilterSchedule(raw: [0, 0, 0, 0, 0, 0, 0, 0, 0, 2])!
        #expect(empty.status(at: date(25, 12), calendar: calendar) == .noProgram)
    }

    @Test func sampleStateExposesSchedule() {
        var state = PoolState()
        state.apply(["m_FilterLaufzeiten": .array([43200, 57600, 254, 46800, 86400, 0, 0, 0, 0, 2])])
        #expect(state.filterSchedule == captured)
    }
}
