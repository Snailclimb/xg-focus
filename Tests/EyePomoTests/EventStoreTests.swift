import EyePomoCore
import Foundation
import Testing
@testable import EyePomo

struct EventStoreTests {
    private let paths = AppPaths(applicationSupportDirectory: FileManager.default.temporaryDirectory
        .appendingPathComponent("EyePomoTests-\(UUID().uuidString)", isDirectory: true))
    private let store = EventStore()

    private func event(at offset: TimeInterval) -> EventEnvelope {
        EventEnvelope(
            occurredAt: Date(timeIntervalSince1970: 1_720_000_000 + offset),
            timeZoneIdentifier: "Asia/Shanghai",
            kind: .eyeBreakCompleted(EyeBreakPayload(durationSeconds: 20, trigger: "timer")),
            source: .system
        )
    }

    private func logFile() throws -> URL {
        let urls = try FileManager.default.contentsOfDirectory(at: paths.logsDirectory, includingPropertiesForKeys: nil)
        return try #require(urls.first { $0.pathExtension == "jsonl" })
    }

    @Test("Appending preserves a complete final event without a newline")
    func missingNewline() async throws {
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        let first = event(at: 0)
        let second = event(at: 1)
        try await store.append(first, paths: paths)
        let url = try logFile()
        let original = try Data(contentsOf: url)
        try original.dropLast().write(to: url)

        try await store.append(second, paths: paths)

        let result = await store.loadAllEvents(paths: paths)
        #expect(result.events == [first, second])
        #expect(result.failedLineCount == 0)
        let bytes = try Data(contentsOf: url)
        #expect(bytes.starts(with: original))
        #expect(bytes.filter { $0 == 0x0A }.count == 2)
    }

    @Test("A truncated UTF-8 character does not hide earlier events or absorb later appends")
    func truncatedUTF8() async throws {
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        let first = event(at: 0)
        let second = event(at: 1)
        let third = event(at: 2)
        try await store.append(first, paths: paths)
        let url = try logFile()
        var damaged = try Data(contentsOf: url)
        damaged.append(contentsOf: "{\"detail\":\"休".utf8.dropLast())
        try damaged.write(to: url)

        let before = await store.loadAllEvents(paths: paths)
        #expect(before.events == [first])
        #expect(before.recoveredCorruptFinalLine)
        #expect(before.failedLineCount == 1)

        try await store.append(second, paths: paths)
        try await store.append(third, paths: paths)
        let after = await store.loadAllEvents(paths: paths)
        #expect(after.events == [first, second, third])
        #expect(!after.recoveredCorruptFinalLine)
        #expect(after.failedLineCount == 1)
        let bytes = try Data(contentsOf: url)
        #expect(bytes.starts(with: damaged))
        #expect(bytes.filter { $0 == 0x0A }.count == 4)

        let summary = try await store.regenerateJournal(
            for: third.occurredAt, preferences: AppPreferences(), calendar: Calendar(identifier: .gregorian), paths: paths
        )
        let journalURL = paths.journalsDirectory.appendingPathComponent("2024-07.md")
        let markdown = try String(contentsOf: journalURL, encoding: .utf8)
        #expect(summary.eyeBreaksCompleted == 3)
        #expect(markdown.contains("eye_breaks_completed: 3"))
        #expect(markdown.contains("跳过了 1 行无法解析的记录"))
        let unchanged = try Data(contentsOf: url)
        #expect(unchanged == bytes)
    }

    @Test("Only monthly logs are read, with empty lines, tabs and CRLF accepted")
    func unrelatedFiles() async throws {
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        try paths.ensureBaseDirectories()
        let first = event(at: 0)
        let second = event(at: 1)
        let lines = try [first, second].map(EventLogCodec.encodeLine).joined(separator: "\r\n \t\r\n") + "\r\n"
        try Data(lines.utf8).write(to: paths.logsDirectory.appendingPathComponent("events-2024-07.jsonl"))
        try Data(lines.utf8).write(to: paths.logsDirectory.appendingPathComponent("backup.jsonl"))
        try Data("other format".utf8).write(to: paths.logsDirectory.appendingPathComponent("events-2024-13.jsonl"))

        let result = await store.loadAllEvents(paths: paths)
        #expect(result.events == [first, second])
        #expect(result.failedLineCount == 0)
    }

    @Test("Event logs never read or append through symbolic links")
    func symbolicLink() async throws {
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        try await store.append(event(at: 0), paths: paths)
        let url = try logFile()
        let target = paths.applicationSupportDirectory.appendingPathComponent("unrelated.jsonl")
        try FileManager.default.moveItem(at: url, to: target)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
        let original = try Data(contentsOf: target)

        let result = await store.loadAllEvents(paths: paths)
        #expect(result.events.isEmpty)
        await #expect(throws: CocoaError.self) {
            try await store.append(event(at: 1), paths: paths)
        }
        let unchanged = try Data(contentsOf: target)
        #expect(unchanged == original)
    }
}
