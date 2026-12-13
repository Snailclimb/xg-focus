import EyePomoCore
import Foundation
import Testing

struct ReviewBriefTests {
    private let end = Date(timeIntervalSince1970: 1_800_000_000)
    private let session = UUID()
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(secondsFromGMT: 0)!
        return result
    }

    private func week(_ kinds: [EventKind]) -> WeeklyRhythm {
        let events = kinds.enumerated().map { index, kind in
            EventEnvelope(occurredAt: end.addingTimeInterval(-86400 * Double(index)), timeZoneIdentifier: "PrivateZone", kind: kind, source: .user)
        }
        return WeeklyRhythm.build(events: events, endingAt: end, calendar: calendar)
    }

    private var focus: EventKind { .pomodoroFocusCompleted(FocusPayload(durationSeconds: 1500, sessionID: session)) }
    private var skip: EventKind { .eyeBreakSkipped(EyeBreakPayload(durationSeconds: 20, trigger: "private-trigger")) }

    @Test func scopedSummary() throws {
        let rhythm = week([focus, skip, focus])
        let brief = try #require(ReviewBrief(rhythm: rhythm, question: .focus, english: false))
        #expect(brief.text.contains("0 · 0 · 0 · 0 · 25 · 0 · 25"))
        #expect(brief.text.contains("08时 × 2"))
        #expect(!brief.text.contains("眼休"))
        let eyes = try #require(ReviewBrief(rhythm: rhythm, question: .eyeBreaks, english: true))
        #expect(!eyes.text.contains("Focus minutes"))
        #expect(eyes.text.contains("08h × 1"))
        for text in [brief.text, eyes.text] {
            #expect(!text.contains(session.uuidString))
            #expect(!text.contains("private-trigger"))
            #expect(!text.contains("PrivateZone"))
            #expect(!text.contains(rhythm.totals.dayKey))
        }
        #expect(rhythm.observation == .focused(hour: 8, count: 2))
    }

    @Test func noInventedPatterns() {
        #expect(week([]).observation == .empty)
        #expect(week([focus]).observation == .firstDay)
        #expect(week([skip, skip, focus]).observation == .skipped(hour: 8, count: 2))
        #expect(ReviewBrief(rhythm: week([]), question: .tomorrow, english: false) == nil)
        #expect(ReviewBrief(rhythm: week([skip]), question: .focus, english: false) == nil)
        #expect(ReviewBrief(rhythm: week([focus]), question: .eyeBreaks, english: true) == nil)
    }

    @Test func datedMarkdownKeepsAIGuidanceSeparate() {
        let rhythm = week([focus, skip])
        let markdown = rhythm.markdown(english: false, note: "这是设备端建议")
        #expect(markdown.contains("| \(rhythm.totals.dayKey) | 1 | 25 | 0 | 0 |"))
        #expect(markdown.contains("| 08:00 | 1 | 0 | 1 |"))
        #expect(markdown.contains("> 这是设备端建议"))
        #expect(!rhythm.markdown(english: true).contains("AI note"))
    }

    @Test func firstSessionRemainsScoped() throws {
        var events: [EventEnvelope] = []
        for offset in 0...3 {
            let day = end.addingTimeInterval(-86_400 * Double(offset))
            let payload = FocusPayload(durationSeconds: 900, sessionID: UUID())
            events.append(.init(occurredAt: day.addingTimeInterval(-900), timeZoneIdentifier: "UTC", kind: .pomodoroStarted(payload), source: .user))
            events.append(.init(occurredAt: day, timeZoneIdentifier: "UTC", kind: .pomodoroFocusCompleted(payload), source: .system))
        }
        events.append(.init(occurredAt: end, timeZoneIdentifier: "UTC", kind: skip, source: .user))
        let rhythm = WeeklyRhythm.build(events: events, endingAt: end, calendar: calendar)
        let pattern = try #require(rhythm.firstFocus)
        #expect(pattern.matchedDays == 4)
        #expect(pattern.durationMinutes == 15)
        for english in [false, true] {
            let summary = pattern.summary(english: english)
            #expect(rhythm.markdown(english: english).contains(summary))
            for question in ReviewQuestion.allCases {
                let brief = try #require(ReviewBrief(rhythm: rhythm, question: question, english: english))
                #expect(brief.text.contains(summary) == (question != .eyeBreaks))
                #expect(!brief.text.contains(rhythm.totals.dayKey))
                #expect(!brief.text.contains(events[0].id.uuidString))
            }
        }
    }
}
