import EyePomoCore
import Foundation
import Testing

@Suite("First completed focus of the day")
struct FirstFocusPatternTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }()

    private func date(_ day: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: minute / 60, minute: minute % 60))!
    }

    private func event(_ date: Date, _ kind: EventKind) -> EventEnvelope {
        EventEnvelope(occurredAt: date, timeZoneIdentifier: "UTC", kind: kind, source: .system)
    }

    private func session(_ day: Int, _ minute: Int, seconds: Int = 300, elapsed: Int? = nil) -> [EventEnvelope] {
        let start = date(day, minute)
        let focus = FocusPayload(durationSeconds: seconds, sessionID: UUID())
        return [
            event(start, .pomodoroStarted(focus)),
            event(start.addingTimeInterval(Double(elapsed ?? seconds)), .pomodoroFocusCompleted(focus))
        ]
    }

    private func pattern(_ events: [EventEnvelope]) -> FirstFocusPattern? {
        WeeklyRhythm.build(events: events, endingAt: date(7, 12 * 60), calendar: calendar).firstFocus
    }

    @Test("Only the earliest valid pair per local day counts and its start determines the window")
    func firstRound() throws {
        var events = session(1, 540) + session(2, 560, seconds: 1_530) + session(3, 590, seconds: 5_400)
        for day in 1...4 { events += session(day, 960, seconds: 3_600) }
        let skipped = FocusPayload(durationSeconds: 300, sessionID: UUID())
        events += [event(date(1, 420), .pomodoroStarted(skipped)), event(date(1, 422), .pomodoroFocusSkipped(skipped))]
        let result = try #require(pattern(events.reversed()))
        #expect(result.windowStartMinute == 540)
        #expect(result.sampleDays == 4)
        #expect(result.matchedDays == 3)
        #expect(result.durationMinutes == 26)
        #expect(result == pattern(events))
    }

    @Test("Pauses do not inflate durations and fractional minutes round only after the median")
    func medianSeconds() throws {
        var paused = session(2, 545, seconds: 719, elapsed: 1_319)
        guard case .pomodoroStarted(let focus) = paused[0].kind else {
            Issue.record("Expected a start event in the fixture")
            return
        }
        let remaining = FocusPayload(durationSeconds: 419, sessionID: focus.sessionID)
        paused.append(event(date(2, 550), .pomodoroPaused(remaining)))
        paused.append(event(date(2, 560), .pomodoroResumed(remaining)))
        let events = session(1, 540) + paused + session(3, 550, seconds: 1_020) + session(4, 555, seconds: 5_400)
        let result = try #require(pattern(events))
        #expect(result.matchedDays == 4)
        // (719 + 1,020) / 2 = 869.5 seconds, just below 14.5 minutes.
        #expect(result.durationMinutes == 14)
    }

    @Test("No inference from missing, duplicated, skipped or mismatched records")
    func ambiguousSessions() {
        let base = session(1, 540) + session(2, 540)
        let third = session(3, 540)
        let other = session(3, 540, seconds: 1_500)
        let start = third[0]
        let end = third[1]
        guard case .pomodoroStarted(let focus) = start.kind else {
            Issue.record("Expected a start event in the fixture")
            return
        }
        let mismatch = FocusPayload(durationSeconds: 301, sessionID: focus.sessionID)
        let invalid: [[EventEnvelope]] = [
            [start], [end], [start, other[1]], [start, start, end], [start, end, end],
            [start, event(date(3, 541), .pomodoroFocusSkipped(focus)), end],
            [start, event(date(3, 546), .pomodoroFocusCompleted(mismatch))],
            third + other
        ]
        for records in invalid {
            #expect(pattern(base + records) == nil)
        }
    }

    @Test("Only plausible durations, chronological timestamps and fully observed sessions are eligible")
    func invalidTimes() {
        let base = session(1, 540) + session(2, 540)
        let invalid = [
            session(3, 540, seconds: -300, elapsed: 300), session(3, 540, seconds: 299),
            session(3, 540, seconds: 5_401), session(3, 540, elapsed: -60),
            session(3, 540, elapsed: 0), session(3, 540, elapsed: 299),
            session(0, 540), session(7, 540, elapsed: 10_801)
        ]
        for records in invalid {
            #expect(pattern(base + records) == nil)
        }
        let tonight = session(1, 1_410) + session(2, 1_420)
        #expect(pattern(tonight + session(3, 1_430, seconds: 900)) == nil)
    }

    @Test("Too few days, scattered starts, separate tied routines and midnight wrapping give no suggestion")
    func noPattern() {
        #expect(pattern([]) == nil)
        #expect(pattern(session(1, 540) + session(1, 550) + session(2, 550)) == nil)
        #expect(pattern(session(1, 540) + session(2, 570) + session(3, 600)) == nil)
        #expect(pattern(session(1, 1_410) + session(2, 1_420) + session(3, 5)) == nil)
        let morning = (1...3).flatMap { session($0, 540) }
        let evening = (4...6).flatMap { session($0, 1_080) }
        #expect(pattern(morning + evening) == nil)
    }

    @Test("The one-hour interval stays within a day and preserves edge samples when quarters cannot fit")
    func windowEdges() {
        #expect(pattern(session(1, 0) + session(2, 5) + session(3, 10))?.windowStartMinute == 0)
        #expect(pattern(session(1, 1_410) + session(2, 1_420) + session(3, 1_430))?.windowStartMinute == 1_380)
        #expect(pattern(session(1, 544) + session(2, 570) + session(3, 603))?.windowStartMinute == 544)
    }

    @Test("For overlapping windows covering the same number of days, use the tighter group")
    func overlappingWindows() throws {
        let events = session(1, 540) + session(2, 580) + session(3, 590) + session(4, 602)
        let result = try #require(pattern(events))
        #expect(result.matchedDays == 3)
        #expect(result.sampleDays == 4)
        #expect(result.windowStartMinute == 555)
    }

    @Test("A fall-back clock change may make a valid finish look earlier in local time")
    func repeatedHour() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let formatter = ISO8601DateFormatter()
        let timestamps = ["2026-10-31T08:50:00Z", "2026-11-01T08:50:00Z", "2026-11-02T09:50:00Z"]
        var events: [EventEnvelope] = []
        for text in timestamps {
            let date = try #require(formatter.date(from: text))
            let payload = FocusPayload(durationSeconds: 1_500, sessionID: UUID())
            events.append(event(date, .pomodoroStarted(payload)))
            events.append(event(date.addingTimeInterval(1_500), .pomodoroFocusCompleted(payload)))
        }
        let cutoff = try #require(formatter.date(from: "2026-11-02T12:00:00Z"))
        let result = try #require(WeeklyRhythm.build(events: events, endingAt: cutoff, calendar: local).firstFocus)
        #expect(result.matchedDays == 3)
        #expect(result.windowStartMinute == 75)
    }
}
