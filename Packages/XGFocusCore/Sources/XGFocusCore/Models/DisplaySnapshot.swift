import Foundation

public enum DisplayMode: Sendable, Equatable {
    case focus
    case shortBreak
    case longBreak
    case paused(PomodoroPhase)
    case eyeBreak
    case nextEyeBreak
    case snoozed
    case disabled
    case meeting
    case mutedToday
    case remindersPaused
    case outsideWorkHours
}

public enum DisplayAccent: String, Sendable, Equatable {
    case teal
    case tomato
    case neutral
}

public struct DisplaySnapshot: Sendable, Equatable {
    public let mode: DisplayMode
    public let countdown: String
    public let progress: Double

    init(_ mode: DisplayMode, remaining: Int? = nil, total: Int = 0) {
        self.mode = mode
        self.countdown = remaining.map(AppState.format(seconds:)) ?? ""
        if let remaining, total > 0 {
            self.progress = min(1, max(0, 1 - Double(remaining) / Double(total)))
        } else {
            self.progress = 0
        }
    }

    public var accent: DisplayAccent {
        switch mode {
        case .focus: .tomato
        case .eyeBreak, .nextEyeBreak, .snoozed, .shortBreak, .longBreak: .teal
        default: .neutral
        }
    }

    public var primaryAction: UserAction {
        switch mode {
        case .focus: .pausePomodoro
        case .paused: .resumePomodoro
        case .shortBreak, .longBreak: .endPomodoroBreak
        case .eyeBreak: .completeEyeBreak
        default: .startPomodoro
        }
    }

    /// A quick click can control a focus session but must never end or resume a rest.
    public var focusShortcut: UserAction? {
        switch mode {
        case .eyeBreak, .shortBreak, .longBreak, .paused(.shortBreak), .paused(.longBreak): nil
        default: primaryAction
        }
    }

    public var stateLabel: String {
        switch mode {
        case .focus: "专注中"
        case .shortBreak: "短休中"
        case .longBreak: "长休中"
        case .paused(.shortBreak): "短休已暂停"
        case .paused(.longBreak): "长休已暂停"
        case .paused: "专注已暂停"
        case .eyeBreak: "眼休中"
        case .nextEyeBreak: "下一次眼休"
        case .snoozed: "眼休已延后"
        case .disabled: "眼休已关闭"
        case .meeting: "会议模式"
        case .mutedToday: "今日不再提醒"
        case .remindersPaused: "提醒已暂停"
        case .outsideWorkHours: "非工作时段"
        }
    }

    public var primaryTitle: String {
        switch primaryAction {
        case .pausePomodoro: "暂停"
        case .resumePomodoro: "继续"
        case .endPomodoroBreak: "结束休息"
        case .completeEyeBreak: "完成眼休"
        default: "开始专注"
        }
    }

    public var statusTitle: String {
        switch mode {
        case .focus: "🍅 \(countdown)"
        case .shortBreak, .longBreak: "☕ \(countdown)"
        case .eyeBreak, .nextEyeBreak, .snoozed: "👁 \(countdown)"
        case .disabled: "Eye breaks off"
        default: "Paused"
        }
    }
}

public extension AppState {
    func displaySnapshot(at now: AppInstant, wallDate: Date? = nil, calendar: Calendar = .current) -> DisplaySnapshot {
        // Manual breaks are also available when automatic reminders are disabled.
        if eyeBreak.phase == .active, let deadline = eyeBreak.activeDeadline {
            return DisplaySnapshot(.eyeBreak, remaining: deadline.remainingSeconds(at: now), total: deadline.durationSeconds)
        }

        if pomodoro.runState != .idle, pomodoro.phase != .idle {
            let mode: DisplayMode
            if pomodoro.runState == .paused {
                mode = .paused(pomodoro.phase)
            } else {
                switch pomodoro.phase {
                case .shortBreak: mode = .shortBreak
                case .longBreak: mode = .longBreak
                default: mode = .focus
                }
            }
            return DisplaySnapshot(mode, remaining: pomodoro.remainingSeconds(at: now), total: pomodoro.duration(using: preferences))
        }

        guard preferences.eyeBreakEnabled else { return DisplaySnapshot(.disabled) }
        if let wallDate {
            if suppression.isPresentationModeActive(at: wallDate) { return DisplaySnapshot(.meeting) }
            if suppression.hasPausedReminders(at: wallDate, calendar: calendar) {
                let muted = suppression.mutedForDate == WorkHoursPolicy.dayKey(wallDate, calendar: calendar)
                return DisplaySnapshot(muted ? .mutedToday : .remindersPaused)
            }
            if !WorkHoursPolicy.isInsideWorkHours(wallDate, calendar: calendar, preferences: preferences) {
                return DisplaySnapshot(.outsideWorkHours)
            }
        }

        let remaining = eyeBreak.remainingSeconds(at: now)
        if eyeBreak.phase == .snoozed, let due = eyeBreak.nextDueAt {
            let duration = eyeBreak.lastSuppressedAt?.seconds(until: due) ?? preferences.snoozeSeconds
            return DisplaySnapshot(.snoozed, remaining: remaining, total: duration)
        }
        return DisplaySnapshot(.nextEyeBreak, remaining: remaining, total: preferences.eyeBreakIntervalSeconds)
    }

    static func format(seconds: Int) -> String {
        let clamped = max(0, seconds)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }
}
