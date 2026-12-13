import Foundation

/// Seven local calendar days through the supplied instant, including a partial last day.
public struct WeeklyRhythm: Equatable, Sendable {
    public struct Hour: Equatable, Sendable {
        public let hour: Int
        public fileprivate(set) var focusSessions = 0
        public fileprivate(set) var eyeBreaksCompleted = 0
        public fileprivate(set) var eyeBreaksSkipped = 0
    }

    public let days: [DailySummary]
    /// Local clock hours 0...23, grouped by the time of completion or skip.
    public let hours: [Hour]
    public let totals: DailySummary
    public let activeDays: Int
    public let peakFocusHour: Int?
    public let peakSkipHour: Int?
    public let firstFocus: FirstFocusPattern?
    public var hasData: Bool { activeDays > 0 }

    public static func build(events: [EventEnvelope], endingAt end: Date, calendar: Calendar) -> WeeklyRhythm {
        let today = calendar.startOfDay(for: end)
        let dates = (0..<7).reversed().map { offset in
            calendar.date(byAdding: .day, value: -offset, to: today) ?? today
        }
        // Normalize again because midnight can be skipped on some daylight saving transitions.
        let start = calendar.startOfDay(for: dates[0])
        let recent = events.filter { $0.occurredAt >= start && $0.occurredAt <= end }
        let summaries = DailySummaryBuilder.buildAll(events: recent, calendar: calendar)
        let days = dates.map { date in
            let key = WorkHoursPolicy.dayKey(date, calendar: calendar)
            return summaries[key] ?? DailySummary(dayKey: key)
        }

        var totals = DailySummary(dayKey: WorkHoursPolicy.dayKey(end, calendar: calendar))
        var activeDays = 0
        for day in days {
            totals.focusSessionsCompleted += day.focusSessionsCompleted
            totals.focusMinutes += day.focusMinutes
            totals.eyeBreaksCompleted += day.eyeBreaksCompleted
            totals.eyeBreaksSkipped += day.eyeBreaksSkipped
            totals.inferredRests += day.inferredRests
            totals.longestContinuousUsageMinutes = max(totals.longestContinuousUsageMinutes, day.longestContinuousUsageMinutes)
            if day.focusSessionsCompleted > 0 || day.eyeBreaksCompleted > 0 || day.eyeBreaksSkipped > 0 {
                activeDays += 1
            }
        }

        var hours = (0..<24).map { Hour(hour: $0) }
        for event in recent {
            let hour = calendar.component(.hour, from: event.occurredAt)
            switch event.kind {
            case .pomodoroFocusCompleted: hours[hour].focusSessions += 1
            case .eyeBreakCompleted: hours[hour].eyeBreaksCompleted += 1
            case .eyeBreakSkipped: hours[hour].eyeBreaksSkipped += 1
            default: break
            }
        }
        return WeeklyRhythm(
            days: days, hours: hours, totals: totals, activeDays: activeDays,
            peakFocusHour: peak(in: hours, by: \.focusSessions),
            peakSkipHour: peak(in: hours, by: \.eyeBreaksSkipped),
            firstFocus: FirstFocusPattern.infer(from: recent, calendar: calendar)
        )
    }

    private static func peak(in hours: [Hour], by count: KeyPath<Hour, Int>) -> Int? {
        guard let maximum = hours.map({ $0[keyPath: count] }).max(), maximum >= 2 else { return nil }
        let peaks = hours.filter { $0[keyPath: count] == maximum }
        return peaks.count == 1 ? peaks[0].hour : nil
    }
}
