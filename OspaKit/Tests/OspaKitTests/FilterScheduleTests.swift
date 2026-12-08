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

    @Test func weekdayBitsStartWithMondayInBitSeven() {
        let monday = FilterSchedule.Window(start: 46800, end: 86400, weekdayMask: 128)
        let friday = FilterSchedule.Window(start: 3600, end: 7200, weekdayMask: 8)
        #expect((1...7).filter { monday.applies(onISOWeekday: $0) } == [1])
        #expect((1...7).filter { friday.applies(onISOWeekday: $0) } == [5])
        let everyDay = FilterSchedule.Window(start: 0, end: 3600, weekdayMask: 254)
        #expect((1...7).allSatisfy { everyDay.applies(onISOWeekday: $0) })
    }

    /// Single-day windows set on the controller's display on 2026-12-03: Monday 13:00-24:00, Friday 01:00-02:00.
    @Test func singleDayWindowsFindTheRightDay() {
        let program = FilterSchedule(raw: [43200, 57600, 254, 46800, 86400, 128, 3600, 7200, 8, 2])!
        // Thursday 26 November, 21:00: the next start is Friday 01:00, not a daily window.
        #expect(program.status(at: date(26, 21), calendar: calendar) == .nextStart(date(27, 1)))
        // Monday 23 November, 17:00: the Monday window runs until midnight.
        #expect(program.status(at: date(23, 17), calendar: calendar) == .runningUntil(date(24, 0)))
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

    @Test func filterModesFromTheDisplay() {
        var state = PoolState()
        #expect(state.filterMode == nil)
        for (raw, mode) in [(0.0, FilterMode.on), (1, .off), (2, .program)] {
            state.apply(["m_FilterBetriebsart": .number(raw)])
            #expect(state.filterMode == mode)
        }
        state.apply(["m_FilterBetriebsart": .number(7)])
        #expect(state.filterMode == nil)
    }
}
