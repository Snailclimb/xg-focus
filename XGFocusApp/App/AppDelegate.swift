import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var coordinator = AppCoordinator()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // Installer maintenance must not load or write a timer snapshot.
        if CommandLine.arguments.contains("--migrate-login-item") {
            do {
                try LaunchAtLoginService.migrateAfterRename()
                exit(EXIT_SUCCESS)
            } catch {
                print("Login item migration failed: \(error.localizedDescription)")
                exit(EXIT_FAILURE)
            }
        }
        coordinator.start()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let write = coordinator.shutdown() else { return .terminateNow }
        Task { @MainActor in
            await write.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        coordinator.showSettings()
        return false
    }
}
