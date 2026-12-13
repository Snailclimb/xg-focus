import EyePomoCore
import Foundation
import Testing
@testable import EyePomo

struct EventStoreCacheTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("EyePomoCache-\(UUID())", isDirectory: true)

    private func event(_ offset: TimeInterval) -> EventEnvelope {
        EventEnvelope(
            occurredAt: Date(timeIntervalSince1970: 1_722_470_400 + offset), // 2024-08-01 00:00 UTC
            timeZoneIdentifier: "UTC",
            kind: .eyeBreakCompleted(EyeBreakPayload(durationSeconds: 20, trigger: "timer")),
            source: .system
        )
    }

    private func line(_ event: EventEnvelope) throws -> Data {
        Data((try EventLogCodec.encodeLine(event) + "\n").utf8)
    }

    @Test("Refreshing an unchanged log decodes zero records, then only the appended line")
    func decodedBytes() throws {
        let first = try line(event(0))
        let added = try line(event(1))
        var month = Data()
        for _ in 0..<2_000 { month.append(first) }
        var sizes: [Int] = []
        func decode(_ data: Data) -> EventLogDecodeResult {
            sizes.append(data.count)
            return EventLogCodec.decodeJSONLLines(data)
        }

        let initial = EventLogSnapshot(data: month, previous: nil, decode: decode)
        let refreshed = EventLogSnapshot(data: month, previous: initial, decode: decode)
        let extended = EventLogSnapshot(data: month + added, previous: refreshed, decode: decode)
        #expect(sizes == [month.count, added.count])
        #expect(extended.result.events.count == 2_001)
        #expect(extended.result.failedLineCount == 0)
    }

    @Test("Incremental reads agree with a fresh replay across corrupt, blank, repaired and truncated lines")
    func damagedTail() throws {
        let first = try line(event(0))
        let second = try line(event(1))
        let damaged = first + Data("bad\r\n".utf8)
        let blank = damaged + Data(" \t\r\n".utf8)
        var previous: EventLogSnapshot?
        for data in [first, damaged, blank, blank + second, first, first + second.dropLast(8), first + second] {
            let current = EventLogSnapshot(data: data, previous: previous)
            #expect(current.result == EventLogCodec.decodeJSONLLines(data))
            previous = current
        }
    }

    @Test("Same-size rewrites, folder changes, removal and symlinks cannot serve cached events")
    func changedSource() async throws {
        let manager = FileManager.default
        defer { try? manager.removeItem(at: root) }
        let store = EventStore()
        let a = AppPaths(applicationSupportDirectory: root.appendingPathComponent("A"))
        let b = AppPaths(applicationSupportDirectory: root.appendingPathComponent("B"))
        try a.ensureBaseDirectories()
        try b.ensureBaseDirectories()
        let url = a.logsDirectory.appendingPathComponent("events-2024-08.jsonl")
        let other = b.logsDirectory.appendingPathComponent(url.lastPathComponent)
        let first = event(0)
        let second = event(1)
        let original = try line(first)
        let replacement = try line(second)
        #expect(original.count == replacement.count)
        try original.write(to: url)
        let modified = try manager.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        #expect(await store.loadAllEvents(paths: a).events == [first])
        try replacement.write(to: url)
        try manager.setAttributes([.modificationDate: try #require(modified)], ofItemAtPath: url.path)
        #expect(await store.loadAllEvents(paths: a).events == [second])

        try original.write(to: other)
        #expect(await store.loadAllEvents(paths: b).events == [first])
        try manager.removeItem(at: other)
        #expect(await store.loadAllEvents(paths: b).events.isEmpty)
        #expect(await store.loadAllEvents(paths: a).events == [second])
        try manager.moveItem(at: url, to: other)
        try manager.createSymbolicLink(at: url, withDestinationURL: other)
        #expect(await store.loadAllEvents(paths: a).events.isEmpty)
        try manager.removeItem(at: a.logsDirectory)
        try manager.createSymbolicLink(at: a.logsDirectory, withDestinationURL: b.logsDirectory)
        #expect(await store.loadAllEvents(paths: a).events.isEmpty)
    }

    @Test("Warm weekly and trend views regroup the same events at local day and month boundaries")
    func timeZoneChange() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = AppPaths(applicationSupportDirectory: root)
        let store = EventStore()
        let before = event(-60)
        let after = event(60)
        try await store.append(after, paths: paths)
        _ = await store.loadAllEvents(paths: paths)
        try await store.append(before, paths: paths)
        #expect(await store.loadAllEvents(paths: paths).events == [before, after])
        for offset in [0, -7 * 3_600] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(secondsFromGMT: offset))
            let end = after.occurredAt
            let expected = WeeklyRhythm.build(events: [before, after], endingAt: end, calendar: calendar)
            let week = await store.loadWeeklyRhythm(endingAt: end, calendar: calendar, paths: paths)
            let trend = await store.loadDailySummaries(endingAt: end, dayCount: 7, calendar: calendar, paths: paths)
            #expect(week == expected)
            #expect(trend == expected.days)
        }
    }

    @Test("A one-day trend includes all 25 hours of a fall-back day")
    func longDay() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = AppPaths(applicationSupportDirectory: root)
        let store = EventStore()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let start = try #require(calendar.date(from: DateComponents(year: 2024, month: 11, day: 3)))
        for hour in [-1, 0, 24, 25] {
            var entry = event(0)
            entry.occurredAt = start.addingTimeInterval(TimeInterval(hour * 3_600))
            try await store.append(entry, paths: paths)
        }
        let trend = await store.loadDailySummaries(endingAt: start, dayCount: 1, calendar: calendar, paths: paths)
        #expect(trend == [DailySummary(dayKey: "2024-11-03", eyeBreaksCompleted: 2)])
    }
}
