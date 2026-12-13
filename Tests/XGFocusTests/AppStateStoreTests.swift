import XGFocusCore
import Foundation
import Testing
@testable import XGFocus

struct AppStateStoreTests {
    private let paths = AppPaths(applicationSupportDirectory: FileManager.default.temporaryDirectory
        .appendingPathComponent("XGFocusSnapshotTests-\(UUID().uuidString)", isDirectory: true))
    private let store = AppStateStore()

    @Test("A folder with an unrelated state file is not a safe migration destination")
    func unrelatedState() throws {
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        try paths.ensureBaseDirectories()
        #expect(try store.canUseSnapshotLocation(paths: paths))
        let unrelated = Data(#"{"other":"document"}"#.utf8)
        try unrelated.write(to: paths.stateURL)
        #expect(try !store.canUseSnapshotLocation(paths: paths))
        #expect(try Data(contentsOf: paths.stateURL) == unrelated)
    }

    @Test("A saved focus reloads paused across a restart and a change of day")
    func snapshotRoundTrip() throws {
        defer { try? FileManager.default.removeItem(at: paths.applicationSupportDirectory) }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let start = AppInstant(milliseconds: 10_000)
        var state = AppState.initial(now: start)
        _ = AppReducer.reduce(
            state: &state, event: .user(.startPomodoro), now: start, wallDate: date, calendar: .current
        )
        store.save(state, now: start.adding(seconds: 600), wallDate: date.addingTimeInterval(600), paths: paths)
        #expect(try store.canUseSnapshotLocation(paths: paths))
        let restart = AppInstant(milliseconds: 500)
        let loaded = try #require(store.load(
            now: restart, wallDate: date.addingTimeInterval(86400), paths: paths,
            preferences: AppPreferences(eyeBreakIntervalSeconds: 1800)
        ))
        #expect(loaded.pomodoro.runState == .paused)
        #expect(loaded.pomodoro.remainingSeconds(at: restart) == 900)
        #expect(loaded.pomodoro.currentSessionID == state.pomodoro.currentSessionID)
        #expect(loaded.eyeBreak.nextDueAt == restart.adding(seconds: 1800))
    }
}
