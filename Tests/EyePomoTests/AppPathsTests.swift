import Foundation
import Testing
@testable import EyePomo

@Suite("Data folder migration")
struct AppPathsTests {
    private let manager = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var source: AppPaths { AppPaths(applicationSupportDirectory: root.appendingPathComponent("old")) }
    private var destination: AppPaths { AppPaths(applicationSupportDirectory: root.appendingPathComponent("new")) }

    @Test("Only EyePomo data files are copied and existing files are preserved")
    func copiesKnownFilesOnly() throws {
        defer { try? manager.removeItem(at: root) }
        try source.ensureBaseDirectories()
        let expected = [
            "Logs/events-2026-01.jsonl", "Journals/2026-12.md",
            "Summaries/month-2026-10.json", "Summaries/year-2026.json"
        ]
        let unrelated = [
            "state.json", "private.txt", "Logs/other.jsonl", "Logs/events-2026-13.jsonl",
            "Journals/2026-12.md.bak", "Summaries/year-26.json", "Summaries/other.json"
        ]
        for name in expected + unrelated {
            try Data(name.utf8).write(to: source.applicationSupportDirectory.appendingPathComponent(name))
        }
        let nested = source.logsDirectory.appendingPathComponent("events-2026-05.jsonl")
        try manager.createDirectory(at: nested, withIntermediateDirectories: false)
        try Data().write(to: nested.appendingPathComponent("private.txt"))

        try source.copyExistingData(to: destination)
        for name in expected {
            let file = destination.applicationSupportDirectory.appendingPathComponent(name)
            #expect(try Data(contentsOf: file) == Data(name.utf8))
        }
        for name in unrelated + ["Logs/events-2026-05.jsonl"] {
            #expect(!manager.fileExists(atPath: destination.applicationSupportDirectory.appendingPathComponent(name).path))
        }

        let existing = destination.logsDirectory.appendingPathComponent("events-2026-01.jsonl")
        try Data("existing".utf8).write(to: existing)
        try source.copyExistingData(to: destination)
        #expect(try String(contentsOf: existing, encoding: .utf8) == "existing")
    }

    @Test("Source folder and file links are skipped, even with valid EyePomo names")
    func skipsSourceLinks() throws {
        defer { try? manager.removeItem(at: root) }
        try manager.createDirectory(at: source.logsDirectory, withIntermediateDirectories: true)
        let external = root.appendingPathComponent("outside")
        try manager.createDirectory(at: external, withIntermediateDirectories: false)
        let file = external.appendingPathComponent("2026-01.md")
        try Data().write(to: file)
        try manager.createSymbolicLink(at: source.journalsDirectory, withDestinationURL: external)
        try manager.createSymbolicLink(at: source.logsDirectory.appendingPathComponent("events-2026-01.jsonl"), withDestinationURL: file)

        try source.copyExistingData(to: destination)
        for directory in [destination.logsDirectory, destination.journalsDirectory, destination.summariesDirectory] {
            #expect(try manager.contentsOfDirectory(atPath: directory.path).isEmpty)
        }
    }

    @Test("A linked destination folder aborts migration before files can escape the selected folder")
    func rejectsDestinationLinks() throws {
        defer { try? manager.removeItem(at: root) }
        try source.ensureBaseDirectories()
        try Data().write(to: source.logsDirectory.appendingPathComponent("events-2026-01.jsonl"))
        try manager.createDirectory(at: destination.applicationSupportDirectory, withIntermediateDirectories: false)
        let external = root.appendingPathComponent("outside")
        try manager.createDirectory(at: external, withIntermediateDirectories: false)
        try manager.createSymbolicLink(at: destination.logsDirectory, withDestinationURL: external)

        #expect(throws: CocoaError.self) { try source.copyExistingData(to: destination) }
        #expect(try manager.contentsOfDirectory(atPath: external.path).isEmpty)
    }
}
