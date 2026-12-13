import Foundation
import Testing
@testable import XGFocus

@Test("XG Focus opens the original logs and reads both EyePomo preference keys")
func existingSettings() throws {
    let suite = "XGFocusUpgradeTests-\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(Data(#"{"focusDurationSeconds":2100,"launchAtLogin":true}"#.utf8),
                 forKey: "EyePomo.preferences.v1")
    defaults.set(Data(#"{"language":"english","customDataDirectoryPath":"/tmp/My Focus"}"#.utf8),
                 forKey: "EyePomo.appSettings.v1")

    #expect(AppPaths.bundleIdentifier == "com.snailclimb.EyePomo")
    #expect(AppSettings().dataDirectoryURL.lastPathComponent == "EyePomo")
    let preferences = try #require(SettingsStore(defaults: defaults).load())
    #expect(preferences.focusDurationSeconds == 2100)
    #expect(preferences.launchAtLogin)
    let settings = try #require(AppSettingsStore(defaults: defaults).load())
    #expect(settings.language == .english)
    #expect(settings.dataDirectoryURL.path == "/tmp/My Focus")
}
