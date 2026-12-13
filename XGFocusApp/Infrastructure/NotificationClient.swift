import XGFocusCore
import Foundation
import UserNotifications

struct NotificationSettingsSnapshot: Sendable, Equatable {
    var isAvailable: Bool
    var isAuthorized: Bool
    var alertsAllowed: Bool
    var soundsAllowed: Bool

    static let unknown = NotificationSettingsSnapshot(
        isAvailable: false,
        isAuthorized: false,
        alertsAllowed: false,
        soundsAllowed: false
    )

    static let unavailable = NotificationSettingsSnapshot(
        isAvailable: false,
        isAuthorized: false,
        alertsAllowed: false,
        soundsAllowed: false
    )

    var allowsAudibleAppCue: Bool {
        isAvailable && isAuthorized && alertsAllowed && soundsAllowed
    }

    init(
        isAvailable: Bool,
        isAuthorized: Bool,
        alertsAllowed: Bool,
        soundsAllowed: Bool
    ) {
        self.isAvailable = isAvailable
        self.isAuthorized = isAuthorized
        self.alertsAllowed = alertsAllowed
        self.soundsAllowed = soundsAllowed
    }

    init(settings: UNNotificationSettings, isAvailable: Bool) {
        self.init(
            isAvailable: isAvailable,
            isAuthorized: Self.isAuthorized(settings.authorizationStatus),
            alertsAllowed: settings.alertSetting == .enabled,
            soundsAllowed: settings.soundSetting == .enabled
        )
    }

    private static func isAuthorized(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional:
            return true
        case .denied, .notDetermined:
            return false
        case .ephemeral:
            return true
        @unknown default:
            return false
        }
    }
}

struct NotificationSoundCue: Sendable, Equatable {
    var soundName: String
    var title: String
    var body: String
}

final class NotificationClient {
    var isAvailable: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    func requestAuthorizationIfNeeded(
        completion: @MainActor @escaping (NotificationSettingsSnapshot) -> Void = { _ in }
    ) {
        guard isAvailable else {
            Task { @MainActor in completion(.unavailable) }
            return
        }

        let isAvailable = isAvailable
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            Self.loadSettings(isAvailable: isAvailable, completion: completion)
        }
    }

    func refreshSettings(
        completion: @MainActor @escaping (NotificationSettingsSnapshot) -> Void
    ) {
        guard isAvailable else {
            Task { @MainActor in completion(.unavailable) }
            return
        }

        Self.loadSettings(isAvailable: isAvailable, completion: completion)
    }

    private static func loadSettings(
        isAvailable: Bool,
        completion: @MainActor @escaping (NotificationSettingsSnapshot) -> Void
    ) {
        UNUserNotificationCenter.current().getNotificationSettings { [isAvailable] settings in
            let snapshot = NotificationSettingsSnapshot(settings: settings, isAvailable: isAvailable)
            Task { @MainActor in completion(snapshot) }
        }
    }

    func deliverOverlayNotification(_ request: OverlayRequest, language: SettingsLanguage, soundName: String? = nil) {
        guard isAvailable else {
            return
        }

        let content = UNMutableNotificationContent()
        let english = language == .english
        content.title = switch request.kind {
        case .eyeBreak: english ? "Time to rest your eyes" : "该休息眼睛了"
        case .shortBreak: english ? "Short break" : "短休开始"
        case .longBreak: english ? "Long break" : "长休开始"
        }
        let body = request.kind == .eyeBreak ? "Look at something 20 feet away" : "Take a break before you continue"
        content.body = english ? body : request.message
        content.sound = soundName.map(notificationSound(named:))

        let request = UNNotificationRequest(
            identifier: "xg-focus-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func deliverPreReminderNotification(_ request: PreReminderRequest, language: SettingsLanguage) {
        guard isAvailable else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = language == .english ? "Eye break coming up" : "眼休即将开始"
        content.body = language == .english ? "Your eye break starts in \(request.leadSeconds) seconds" : request.message
        content.sound = nil

        let request = UNNotificationRequest(
            identifier: "xg-focus-prereminder-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func deliverSoundCue(_ cue: NotificationSoundCue) {
        guard isAvailable else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = cue.title
        content.body = cue.body
        content.sound = notificationSound(named: cue.soundName)

        let request = UNNotificationRequest(
            identifier: "xg-focus-sound-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func notificationSound(named soundName: String) -> UNNotificationSound {
        UNNotificationSound(named: UNNotificationSoundName(rawValue: "\(soundName).caf"))
    }
}
