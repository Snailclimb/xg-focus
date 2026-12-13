import EyePomoCore
import Foundation
import Testing

@Suite("Seven-day rhythm")
struct WeeklyRhythmTests {
    private let focus = FocusPayload(durationSeconds: 1_500, sessionID: UUID())
    private let eyeBreak = EyeBreakPayload(durationSeconds: 20, trigger: "manual")

    private func calendar(_ zone: String) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!
        return value
    }

    private func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private func event(_ timestamp: String, _ kind: EventKind) -> EventEnvelope {
        EventEnvelope(occurredAt: date(timestamp), timeZoneIdentifier: "UTC", kind: kind, source: .system)
    }

    @Test("Empty weeks retain all days and hours without inventing a peak")
    func emptyWeek() {
        let week = WeeklyRhythm.build(events: [], endingAt: date("2026-03-01T09:00:00Z"), calendar: calendar("UTC"))
        #expect(week.days.map(\.dayKey) == [
            "2026-02-23", "2026-02-24", "2026-02-25", "2026-02-26", "2026-02-27", "2026-02-28", "2026-03-01"
        ])
        #expect(week.hours.map(\.hour) == Array(0..<24))
        #expect(week.totals == DailySummary(dayKey: "2026-03-01"))
        #expect(!week.hasData)
        #expect(week.activeDays == 0)
        #expect(week.peakFocusHour == nil)
        #expect(week.peakSkipHour == nil)
    }

    @Test("Both edges are inclusive across a year boundary and later events today are excluded")
    func localWeek() {
        let events = [
            event("2027-01-04T04:00:01Z", .pomodoroFocusCompleted(focus)),
            event("2027-01-04T04:00:00Z", .eyeBreakSkipped(eyeBreak)),
            event("2027-01-02T16:06:00Z", .pomodoroFocusCompleted(focus)),
            event("2027-01-01T04:10:00Z", .eyeBreakSkipped(eyeBreak)),
            event("2027-01-01T04:05:00Z", .eyeBreakCompleted(eyeBreak)),
            event("2026-12-30T04:10:00Z", .pomodoroFocusCompleted(focus)),
            event("2026-12-28T16:00:00Z", .pomodoroFocusCompleted(focus)),
            event("2026-12-28T15:59:59Z", .eyeBreakSkipped(eyeBreak))
        ]
        let week = WeeklyRhythm.build(events: events, endingAt: date("2027-01-04T04:00:00Z"), calendar: calendar("Asia/Shanghai"))
        #expect(week.days.first?.dayKey == "2026-12-29")
        #expect(week.days.last?.dayKey == "2027-01-04")
        #expect(week.days.map(\.focusSessionsCompleted) == [1, 1, 0, 0, 0, 1, 0])
        #expect(week.activeDays == 5)
        #expect(week.hasData)
        #expect(week.totals.focusMinutes == 75)
        #expect(week.totals.focusSessionsCompleted == 3)
        #expect(week.totals.eyeBreaksCompleted == 1)
        #expect(week.totals.eyeBreaksSkipped == 2)
        #expect(week.hours[0].focusSessions == 2)
        #expect(week.hours[12].focusSessions == 1)
        #expect(week.hours[12].eyeBreaksCompleted == 1)
        #expect(week.hours[12].eyeBreaksSkipped == 2)
        #expect(week.peakFocusHour == 0)
        #expect(week.peakSkipHour == 12)
    }

    @Test("Inferred rests and incomplete focus sessions do not count as focus or eye-break activity")
    func incompleteSessions() {
        let events = [
            event("2026-06-04T08:00:00Z", .pomodoroStarted(focus)),
            event("2026-06-04T08:10:00Z", .pomodoroFocusSkipped(focus)),
            event("2026-06-04T08:30:00Z", .inferredRest(.init(idleSeconds: 180, reason: "inputIdle"))),
            event("2026-06-05T09:00:00Z", .eyeBreakDue(eyeBreak)),
            event("2026-06-05T09:05:00Z", .eyeBreakSnoozed(.init(snoozeSeconds: 300)))
        ]
        let week = WeeklyRhythm.build(events: events, endingAt: date("2026-06-06T12:00:00Z"), calendar: calendar("UTC"))
        #expect(!week.hasData)
        #expect(week.activeDays == 0)
        #expect(week.totals == DailySummary(dayKey: "2026-06-06", inferredRests: 1, longestContinuousUsageMinutes: 30))
        #expect(week.hours.allSatisfy { $0.focusSessions == 0 && $0.eyeBreaksCompleted == 0 && $0.eyeBreaksSkipped == 0 })
    }

    @Test("A single event and ties do not identify a preferred hour")
    func ambiguousPeaks() {
        let events = [
            event("2026-06-01T08:30:00Z", .eyeBreakSkipped(eyeBreak)),
            event("2026-06-01T07:05:00Z", .pomodoroFocusCompleted(focus)),
            event("2026-06-01T07:40:00Z", .pomodoroFocusCompleted(focus)),
            event("2026-06-02T11:10:00Z", .pomodoroFocusCompleted(focus)),
            event("2026-06-03T11:25:00Z", .pomodoroFocusCompleted(focus))
        ]
        let week = WeeklyRhythm.build(events: events, endingAt: date("2026-06-03T12:00:00Z"), calendar: calendar("UTC"))
        #expect(week.peakFocusHour == nil)
        #expect(week.peakSkipHour == nil)
    }

    @Test("A repeated DST hour shares a bucket and seven days can span 169 hours")
    func fallBack() {
        let events = [
            event("2026-10-31T07:00:00Z", .eyeBreakCompleted(eyeBreak)),
            event("2026-11-01T08:30:00Z", .pomodoroFocusCompleted(focus)),
            event("2026-11-01T09:30:00Z", .pomodoroFocusCompleted(focus))
        ]
        let week = WeeklyRhythm.build(events: events, endingAt: date("2026-11-07T07:59:59Z"), calendar: calendar("America/Los_Angeles"))
        #expect(week.days.first?.dayKey == "2026-10-31")
        #expect(week.days.first?.eyeBreaksCompleted == 1)
        #expect(week.hours[1].focusSessions == 2)
        #expect(week.peakFocusHour == 1)
    }

    @Test("A skipped DST hour remains empty and the local start boundary is retained")
    func springForward() {
        let events = [
            event("2026-03-07T07:59:59Z", .eyeBreakSkipped(eyeBreak)),
            event("2026-03-08T09:59:59Z", .eyeBreakCompleted(eyeBreak)),
            event("2026-03-08T10:00:00Z", .eyeBreakCompleted(eyeBreak))
        ]
        let week = WeeklyRhythm.build(events: events, endingAt: date("2026-03-14T06:59:59Z"), calendar: calendar("America/Los_Angeles"))
        #expect(week.days.first?.dayKey == "2026-03-07")
        #expect(week.totals.eyeBreaksSkipped == 0)
        #expect(week.hours[1].eyeBreaksCompleted == 1)
        #expect(week.hours[2].eyeBreaksCompleted == 0)
        #expect(week.hours[3].eyeBreaksCompleted == 1)
    }
}
