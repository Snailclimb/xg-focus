import EyePomoCore
import Foundation
import Testing
@testable import EyePomo

struct OnDeviceReviewTests {
    @Test("A note survives unrelated updates but never outlives the figures in its prompt")
    func noteMatchesQuestion() throws {
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        let focus = EventKind.pomodoroFocusCompleted(.init(durationSeconds: 900, sessionID: UUID()))
        let eye = EventKind.eyeBreakCompleted(.init(durationSeconds: 20, trigger: "manual"))
        func week(_ events: [EventKind]) -> WeeklyRhythm {
            WeeklyRhythm.build(events: events.map {
                EventEnvelope(occurredAt: end, timeZoneIdentifier: "UTC", kind: $0, source: .user)
            }, endingAt: end, calendar: Calendar(identifier: .gregorian))
        }
        let brief = try #require(ReviewBrief(rhythm: week([focus]), question: .focus, english: false))
        let note = ReviewNote(question: .focus, brief: brief, text: "完成了一轮专注。")
        #expect(note.matches(week([focus, eye]), language: .chinese))
        #expect(!note.matches(week([focus, eye, focus]), language: .chinese))
        #expect(!note.matches(week([focus]), language: .english))
        #expect(!note.matches(week([]), language: .chinese))
    }

    @Test("The two review fields produce a compact plain-text note")
    func plainText() throws {
        let text = try OnDeviceReview.validatedText(
            observation: "  本周有三天完成了番茄钟。 ",
            action: "\n明天可以在第一次眼休时看看窗外。\n",
            language: .chinese
        )
        #expect(text == "本周有三天完成了番茄钟。\n明天可以在第一次眼休时看看窗外。")
    }

    @Test("Blank, oversized, multiline or formatted output cannot reach the review card",
          arguments: [" ", "One\nTwo", "**bold**", "https://example.org", "<tag>", "a\u{0}b", String(repeating: "a", count: 201)])
    func invalidResponse(_ field: String) {
        #expect(throws: OnDeviceReview.ReviewError.invalidResponse) {
            try OnDeviceReview.validatedText(observation: "Two sessions this week.", action: field, language: .english)
        }
    }

    @Test("Missing summaries never trigger generation")
    func emptyPrompt() async {
        await #expect(throws: OnDeviceReview.ReviewError.invalidPrompt) {
            try await OnDeviceReview().generate(prompt: " \n", language: .chinese)
        }
    }

    @Test("A cancelled request exits before contacting the system model")
    func cancellation() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await OnDeviceReview().generate(prompt: "Test summary", language: .english)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
