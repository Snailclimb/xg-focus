import AppKit
import XGFocusCore
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private unowned let coordinator: AppCoordinator
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var didFinishShowing = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        super.init()
    }

    func install() {
        popover.delegate = self
        popover.behavior = .transient
        let host = NSHostingController(rootView: MenuBarPanelView(coordinator: coordinator))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        Appearance.apply(coordinator.appSettings.appearance, toPopover: popover)

        guard let button = statusItem.button else {
            return
        }
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageLeading
    }

    func popoverDidShow(_ notification: Notification) {
        guard let window = popover.contentViewController?.view.window else { return }
        // Language and timer changes can replace SwiftUI controls between openings.
        window.contentView?.layoutSubtreeIfNeeded()
        window.recalculateKeyViewLoop()
        didFinishShowing = true
    }

    var isInstalledForDiagnostics: Bool {
        statusItem.button != nil
    }

    func checkPopoverForDiagnostics() async -> Bool {
        guard let button = statusItem.button, let view = popover.contentViewController?.view else { return false }
        // A synthetic opening has no initiating mouse event. Keep the panel open
        // during layout so a focus change cannot dismiss it before measurement.
        let behavior = popover.behavior
        let animates = popover.animates
        popover.behavior = .applicationDefined
        togglePopover(button)
        defer {
            popover.animates = false
            popover.close()
            popover.behavior = behavior
            popover.animates = animates
        }
        // Wait for AppKit to finish its opening animation before checking navigation.
        for _ in 0..<100 where !didFinishShowing {
            try? await Task.sleep(for: .milliseconds(25))
        }
        guard didFinishShowing else { return false }
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        let required = view.fittingSize
        print("Menu bar panel visible=\(popover.isShown) size=\(size) content=\(required)")
        let focusOK = view.window?.checkInitialFocusForDiagnostics("Menu") == true
        return popover.isShown && size.width >= 320 && size.height >= required.height - 1 && required.height > 0 && focusOK
    }

    /// 运行时切换外观模式时，更新菜单栏 popover。
    func applyAppearance(_ mode: AppearanceMode) {
        Appearance.apply(mode, toPopover: popover)
    }

    func update(snapshot: DisplaySnapshot) {
        guard let button = statusItem.button else {
            return
        }
        button.image = icon(for: snapshot)
        button.image?.isTemplate = true
        button.title = snapshot.countdown
        let label = snapshot.label(in: coordinator.appSettings.language)
        let description = ["XG Focus", label, snapshot.countdown].filter { !$0.isEmpty }.joined(separator: " ")
        var hint = description
        if let action = snapshot.focusShortcut {
            let verb: String = switch action {
            case .pausePomodoro: localized("暂停专注", "pause focus")
            case .resumePomodoro: localized("继续专注", "resume focus")
            default: localized("开始专注", "start focus")
            }
            hint += localized("\n⌥ 点按可", "\nOption-click to ") + verb
        }
        button.toolTip = hint
        button.setAccessibilityLabel(description)
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }
        if event.type == .rightMouseUp {
            showMenu(from: sender)
        } else if event.type == .leftMouseUp,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]) == .option,
                  performFocusShortcut() {
            popover.performClose(sender)
        } else {
            togglePopover(sender)
        }
    }

    @discardableResult
    func performFocusShortcut() -> Bool {
        guard let action = coordinator.displaySnapshot.focusShortcut else { return false }
        coordinator.send(action)
        return true
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            Appearance.apply(coordinator.appSettings.appearance, toPopover: popover)
            // The first click can precede the hosting controller's preferred-size update.
            if let view = popover.contentViewController?.view {
                popover.contentSize = view.fittingSize
            }
            didFinishShowing = false
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            if let window = popover.contentViewController?.view.window {
                window.makeKey()
                // Leave the window ready for Tab and Escape without highlighting a button.
                window.makeFirstResponder(nil)
            }
        }
    }

    private func showMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        menu.appearance = Appearance.nsAppearance(coordinator.appSettings.appearance)
        menu.autoenablesItems = false
        let eyeCareItem = menuItem(localized("护眼模式", "Eye Care Mode"), action: #selector(toggleEyeCareFilter))
        eyeCareItem.state = coordinator.state.preferences.eyeCareFilterEnabled ? .on : .off
        menu.addItem(eyeCareItem)
        menu.addItem(.separator())
        if coordinator.canResumeReminders {
            menu.addItem(menuItem(localized("恢复眼休提醒", "Resume Eye Reminders"), action: #selector(resumeReminders)))
        }
        menu.addItem(menuItem(localized("暂停提醒 1 小时", "Pause for 1 Hour"), action: #selector(pauseForOneHour)))
        menu.addItem(menuItem(localized("今日不再提醒", "Mute for Today"), action: #selector(muteToday)))
        menu.addItem(.separator())
        menu.addItem(menuItem(localized("关于 XG Focus", "About XG Focus"), action: #selector(openAbout)))
        menu.addItem(menuItem(localized("设置…", "Settings…"), action: #selector(openSettings)))
        menu.addItem(menuItem(localized("打开日志目录", "Open Logs Folder"), action: #selector(openLogs)))
        menu.addItem(.separator())
        menu.addItem(menuItem(localized("退出 XG Focus", "Quit XG Focus"), action: #selector(quit)))

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 2), in: button)
    }

    private func menuItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleEyeCareFilter() {
        let enabled = coordinator.state.preferences.eyeCareFilterEnabled
        coordinator.setEyeCareFilterEnabled(!enabled)
    }

    @objc private func resumeReminders() {
        coordinator.send(.resumeReminders)
    }

    @objc private func pauseForOneHour() {
        coordinator.send(.pauseReminders(seconds: 3_600))
    }

    @objc private func muteToday() {
        coordinator.send(.muteRemindersForToday)
    }

    @objc private func openSettings() {
        coordinator.showSettings()
    }

    @objc private func openAbout() {
        coordinator.showAbout()
    }

    @objc private func openLogs() {
        coordinator.openLogsDirectory()
    }

    @objc private func quit() {
        coordinator.quit()
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        coordinator.appSettings.language == .english ? english : chinese
    }

    private func icon(for snapshot: DisplaySnapshot) -> NSImage? {
        let name: String = switch snapshot.mode {
        case .focus: "timer"
        case .shortBreak, .longBreak: "cup.and.saucer"
        case .eyeBreak: "eye.fill"
        case .nextEyeBreak: "eye"
        case .snoozed: "clock.arrow.circlepath"
        case .disabled: "eye.slash"
        case .paused: "pause.circle"
        case .meeting: "person.2"
        case .outsideWorkHours: "moon"
        case .mutedToday, .remindersPaused: "bell.slash"
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: "XG Focus")
    }
}
