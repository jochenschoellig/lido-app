import Foundation

/// The filter pump timer program from the `FilterLaufzeiten` datapoint.
///
/// Layout (see docs/datapoints.md in ospa-compactcontrol-api): three windows of
/// `[start, end, weekdayMask]` with times in seconds since midnight, followed by one trailing value.
public struct FilterSchedule: Sendable, Equatable {
    public struct Window: Sendable, Equatable {
        /// Seconds since midnight.
        public let start: Int
        /// Seconds since midnight, 86400 means midnight at the end of the day.
        public let end: Int
        /// Weekday bit mask: bit 7 is Monday ... bit 1 is Sunday, bit 0 is unused. 254 means every day,
        /// a mask of 0 disables the window.
        public let weekdayMask: Int

        public var isEnabled: Bool { weekdayMask != 0 && end > start }

        /// Whether the window applies on the given ISO weekday (1 = Monday ... 7 = Sunday).
        ///
        /// Monday is the highest bit (128), Sunday bit 1 (2). Confirmed on the controller's display.
        public func applies(onISOWeekday weekday: Int) -> Bool {
            weekdayMask & (1 << (8 - weekday)) != 0
        }
    }

    public let windows: [Window]
    public let raw: [Double]

    public init?(raw: [Double]) {
        guard raw.count >= 9 else { return nil }
        self.raw = raw
        var windows: [Window] = []
        for index in 0..<3 {
            let base = index * 3
            let start = Int(raw[base])
            let end = Int(raw[base + 1])
            let mask = Int(raw[base + 2])
            windows.append(Window(start: start, end: end, weekdayMask: mask))
        }
        self.windows = windows
    }

    public var enabledWindows: [Window] { windows.filter(\.isEnabled) }

    /// What the program does relative to `date`.
    public enum Status: Sendable, Equatable {
        /// A window is active and ends at the given time.
        case runningUntil(Date)
        /// No window is active, the next one starts at the given time.
        case nextStart(Date)
        /// No window is enabled.
        case noProgram
    }

    public func status(at date: Date, calendar: Calendar = .current) -> Status {
        let enabled = enabledWindows
        guard !enabled.isEmpty else { return .noProgram }

        let startOfToday = calendar.startOfDay(for: date)
        // Active window today (windows do not span midnight, `end` is at most 86400).
        for window in enabled where window.applies(onISOWeekday: isoWeekday(of: date, calendar: calendar)) {
            let start = startOfToday.addingTimeInterval(TimeInterval(window.start))
            let end = startOfToday.addingTimeInterval(TimeInterval(window.end))
            if start <= date && date < end {
                return .runningUntil(end)
            }
        }
        // Next start within the coming week.
        for dayOffset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { continue }
            let weekday = isoWeekday(of: day, calendar: calendar)
            let starts = enabled
                .filter { $0.applies(onISOWeekday: weekday) }
                .map { day.addingTimeInterval(TimeInterval($0.start)) }
                .filter { $0 > date }
                .sorted()
            if let next = starts.first { return .nextStart(next) }
        }
        return .noProgram
    }

    /// The next start of any window after `date`, also while a window is running. A temporary override ends there
    /// (the controller resets it at the next program start).
    public func nextStart(after date: Date, calendar: Calendar = .current) -> Date? {
        let enabled = enabledWindows
        let startOfToday = calendar.startOfDay(for: date)
        for dayOffset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { continue }
            let weekday = isoWeekday(of: day, calendar: calendar)
            let starts = enabled
                .filter { $0.applies(onISOWeekday: weekday) }
                .map { day.addingTimeInterval(TimeInterval($0.start)) }
                .filter { $0 > date }
                .sorted()
            if let next = starts.first { return next }
        }
        return nil
    }

    private func isoWeekday(of date: Date, calendar: Calendar) -> Int {
        // Calendar weekday: 1 = Sunday ... 7 = Saturday. ISO: 1 = Monday ... 7 = Sunday.
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 ? 7 : weekday - 1
    }
}

extension PoolState {
    /// The filter pump timer program, if the controller sent one.
    public var filterSchedule: FilterSchedule? {
        datapoints["FilterLaufzeiten"]?.arrayValue.flatMap(FilterSchedule.init(raw:))
    }

    /// `FilterBetriebsart`, set on the controller's display; nil for a value the API documentation does not know.
    public var filterMode: FilterMode? { datapoints["FilterBetriebsart"]?.intValue.flatMap(FilterMode.init(rawValue:)) }
}

/// The filter mode set on the controller's display (`FilterBetriebsart`). Recorded on 2026-12-08 while switching
/// it on the display (API documentation, docs/behavior.md, "Filter mode"). The web app only allows temporary on/off
/// in `.program`; changing to `.off` resets the override.
public enum FilterMode: Int, Sendable {
    /// "Ein": the pump runs continuously, also outside the program's windows.
    case on = 0
    /// "Aus": the pump is off.
    case off = 1
    /// "Uhrzeit": the timer program.
    case program = 2
}
