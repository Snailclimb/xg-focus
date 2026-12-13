import Foundation
import ServiceManagement

enum LaunchAtLoginService {
    // Updating the bundle in place can leave an enabled login item at the old URL.
    // Only the installed app can renew its own registration. Respect System Settings.
    static func migrateAfterRename() throws {
        guard Bundle.main.bundleURL.path == "/Applications/XG Focus.app",
              Bundle.main.bundleIdentifier == AppPaths.bundleIdentifier,
              SettingsStore().load()?.launchAtLogin == true else { return }
        let service = SMAppService.mainApp
        switch service.status {
        case .enabled:
            try service.unregister()
            try service.register()
            if service.status == .enabled {
                print("Login item enabled for \(Bundle.main.bundleURL.path)")
            } else {
                print("Check the XG Focus login item in System Settings.")
            }
        case .requiresApproval:
            print("Login item needs approval in System Settings. Left unchanged.")
        case .notRegistered, .notFound:
            print("No active login item found. Left unchanged.")
        @unknown default:
            print("Unknown login item status. Left unchanged.")
        }
    }

    static func setEnabled(_ enabled: Bool) {
        if enabled {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
    }
}
