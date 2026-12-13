import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var settingsWindow: NSWindow?
    private var reviewWindow: NSWindow?
    private var onSettingsClose: (() -> Void)?

    var isWindowVisibleForDiagnostics: Bool {
        settingsWindow?.isVisible == true
    }

    func checkInitialFocusForDiagnostics() -> Bool {
        guard let settingsWindow else { return false }
        return settingsWindow.checkInitialFocusForDiagnostics("Settings")
    }

    var visibleReviewTitleForDiagnostics: String? {
        guard let reviewWindow, reviewWindow.isVisible else { return nil }
        return reviewWindow.title
    }

    func show(coordinator: AppCoordinator) {
        onSettingsClose = { [weak coordinator] in
            coordinator?.flushPendingPreferenceChanges()
        }
        let window = settingsWindow ?? makeWindow(
            content: SettingsView(coordinator: coordinator),
            size: NSSize(width: 660, height: 620),
            minimumSize: NSSize(width: 620, height: 560),
            fullSizeContent: true
        )
        settingsWindow = window
        present(window, coordinator: coordinator)
    }

    func showWeeklyReview(coordinator: AppCoordinator) {
        let window = reviewWindow ?? makeWindow(
            content: WeeklyReviewView(coordinator: coordinator),
            size: NSSize(width: 660, height: 600),
            minimumSize: NSSize(width: 600, height: 530),
            fullSizeContent: false
        )
        reviewWindow = window
        present(window, coordinator: coordinator)
    }

    private func makeWindow<Content: View>(
        content: Content, size: NSSize, minimumSize: NSSize, fullSizeContent: Bool
    ) -> NSWindow {
        let hostingController = NSHostingController(rootView: content)
        hostingController.sizingOptions = []
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        if fullSizeContent { style.insert(.fullSizeContentView) }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        if fullSizeContent {
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
        }
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.contentViewController = hostingController
        window.contentMinSize = minimumSize
        window.setContentSize(size)
        window.center()
        if let other = settingsWindow ?? reviewWindow, other.isVisible {
            let frame = NSRect(x: other.frame.minX + 24, y: other.frame.maxY - 24 - window.frame.height,
                               width: window.frame.width, height: window.frame.height)
            window.setFrame(window.constrainFrameRect(frame, to: other.screen), display: false)
        }
        window.delegate = self
        return window
    }

    private func present(_ window: NSWindow, coordinator: AppCoordinator) {
        let firstShow = !window.isVisible
        NSApp.setActivationPolicy(.regular)
        updateTitles(coordinator.appSettings.language)
        Appearance.apply(coordinator.appSettings.appearance, toWindow: window)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        // Avoid the automatic selection of the first control. Preserve the user's
        // keyboard selection when bringing an existing window back to the front.
        if firstShow { window.makeFirstResponder(nil) }
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
    }

    func closeSettingsForDiagnostics() {
        settingsWindow?.close()
    }

    func closeForDiagnostics() {
        settingsWindow?.close()
        reviewWindow?.close()
    }

    func applyAppearance(_ mode: AppearanceMode) {
        if let settingsWindow { Appearance.apply(mode, toWindow: settingsWindow) }
        if let reviewWindow { Appearance.apply(mode, toWindow: reviewWindow) }
    }

    func updateTitles(_ language: SettingsLanguage) {
        settingsWindow?.title = language == .english ? "XG Focus Settings" : "XG Focus 设置"
        reviewWindow?.title = language == .english ? "7-day review" : "7 天回顾"
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        if closing === settingsWindow {
            settingsWindow = nil
            onSettingsClose?()
            onSettingsClose = nil
        } else if closing === reviewWindow {
            reviewWindow = nil
        }
        if settingsWindow == nil && reviewWindow == nil {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

extension NSWindow {
    /// Exercise the same key-view loop as keyboard navigation, without posting system events.
    @MainActor
    func checkInitialFocusForDiagnostics(_ surface: String) -> Bool {
        let opensWithoutSelection = firstResponder === self
        guard NSApp.isFullKeyboardAccessEnabled else {
            print("\(surface) unselected on open=\(opensWithoutSelection), keyboard navigation disabled")
            return opensWithoutSelection
        }
        selectNextKeyView(nil)
        let navigates = firstResponder != nil && firstResponder !== self
        print("\(surface) unselected on open=\(opensWithoutSelection), Tab reaches a control=\(navigates)")
        return opensWithoutSelection && navigates
    }
}
