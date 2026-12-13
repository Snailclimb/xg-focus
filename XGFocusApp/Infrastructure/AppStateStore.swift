import XGFocusCore
import Foundation

struct AppStateStore {
    private struct Snapshot: Codable {
        var savedAt: Date
        var uptimeMilliseconds: Int64
        var state: AppState
    }

    /// Check a newly selected folder before committing its path or replacing state.json.
    func canUseSnapshotLocation(paths: AppPaths) throws -> Bool {
        guard let type = try AppPaths.itemType(at: paths.stateURL) else { return true }
        guard type == .typeRegular else { return false }
        let data = try Data(contentsOf: paths.stateURL)
        return (try? JSONDecoder().decode(Snapshot.self, from: data))?.state.schemaVersion == 1
    }

    func load(
        now: AppInstant,
        wallDate: Date,
        paths: AppPaths,
        preferences: AppPreferences? = nil,
        calendar: Calendar = Calendar(identifier: .gregorian),
        updateStartedAt: AppInstant? = nil
    ) -> AppState? {
        guard let data = try? Data(contentsOf: paths.stateURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        else {
            return nil
        }

        return snapshot.state.recovered(
            savedAt: AppInstant(milliseconds: snapshot.uptimeMilliseconds),
            now: now,
            wallDate: wallDate,
            calendar: calendar,
            preferences: preferences ?? snapshot.state.preferences,
            updateStartedAt: updateStartedAt
        )
    }

    func save(_ state: AppState, now: AppInstant, wallDate: Date, paths: AppPaths) {
        try? paths.ensureBaseDirectories()
        let snapshot = Snapshot(savedAt: wallDate, uptimeMilliseconds: now.milliseconds, state: state)
        guard let data = try? JSONEncoder().encode(snapshot) else {
            return
        }
        try? data.write(to: paths.stateURL, options: .atomic)
    }
}
