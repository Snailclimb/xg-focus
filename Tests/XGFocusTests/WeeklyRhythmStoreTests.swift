import XGFocusCore
import Foundation
import Testing
@testable import XGFocus

struct WeeklyRhythmStoreTests {
    @Test("The review reads both monthly logs in local time without generating caches or journals")
    func reviewAcrossYears() async throws {
        let paths = AppPaths(applicationSupportDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent("XGFocusReviewTests-\(UUID().uuidString)", isDirectory: true))
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let store = EventStore()
        let formatter = ISO8601DateFormatter()
        let cutoff = try #require(formatter.date(from: "2027-01-03T00:00:00Z"))
        let focus = EventKind.pomodoroFocusCompleted(FocusPayload(durationSeconds: 900, sessionID: UUID()))
        let skipped = EventKind.eyeBreakSkipped(EyeBreakPayload(durationSeconds: 20, trigger: "manual"))
        for (timestamp, kind) in [
            ("2026-12-30T18:00:00Z", focus),
            ("2027-01-02T05:00:00Z", skipped),
            ("2027-01-03T00:00:01Z", focus)
        ] {
            let event = EventEnvelope(
                occurredAt: try #require(formatter.date(from: timestamp)), timeZoneIdentifier: "UTC",
                kind: kind, source: .system
            )
            try await store.append(event, paths: paths)
        }

        let rhythm = await store.loadWeeklyRhythm(endingAt: cutoff, calendar: calendar, paths: paths)

        #expect(rhythm.activeDays == 2)
        #expect(rhythm.totals.focusMinutes == 15)
        #expect(rhythm.hours[2].focusSessions == 1)
        #expect(rhythm.hours[13].eyeBreaksSkipped == 1)
        for directory in [paths.journalsDirectory, paths.summariesDirectory] {
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            #expect(files.isEmpty)
        }
    }
}
