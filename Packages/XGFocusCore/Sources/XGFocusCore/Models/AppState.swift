import Foundation

public enum PomodoroPhase: String, Codable, Sendable, Equatable, CaseIterable {
    case idle
    case focus
    case shortBreak
    case longBreak
}

public enum TimerRunState: String, Codable, Sendable, Equatable {
    case idle
    case running
    case paused
}

public struct PomodoroState: Codable, Sendable, Equatable {
    public var phase: PomodoroPhase
    public var runState: TimerRunState
    public var deadline: Deadline?
    public var remainingWhenPausedSeconds: Int?
    /// Original duration, preserved across pauses and changes to preferences.
    public var phaseDurationSeconds: Int?
    public var completedFocusCount: Int
    public var currentSessionID: UUID?

    public init(
        phase: PomodoroPhase = .idle,
        runState: TimerRunState = .idle,
        deadline: Deadline? = nil,
        remainingWhenPausedSeconds: Int? = nil,
        phaseDurationSeconds: Int? = nil,
        completedFocusCount: Int = 0,
        currentSessionID: UUID? = nil
    ) {
        self.phase = phase
        self.runState = runState
        self.deadline = deadline
        self.remainingWhenPausedSeconds = remainingWhenPausedSeconds
        self.phaseDurationSeconds = phaseDurationSeconds
        self.completedFocusCount = completedFocusCount
        self.currentSessionID = currentSessionID
    }

    public func remainingSeconds(at now: AppInstant) -> Int {
        switch runState {
        case .idle:
            return 0
        case .paused:
            return remainingWhenPausedSeconds ?? 0
        case .running:
            return deadline?.remainingSeconds(at: now) ?? 0
        }
    }

    public var isBreak: Bool {
        phase == .shortBreak || phase == .longBreak
    }

    public var isRunningBreak: Bool {
        isBreak && runState == .running
    }

    func duration(using preferences: AppPreferences) -> Int {
        if let phaseDurationSeconds { return phaseDurationSeconds }
        // Snapshots from before phase durations were stored.
        switch phase {
        case .idle: return 0
        case .focus: return preferences.focusDurationSeconds
        case .shortBreak: return preferences.shortBreakDurationSeconds
        case .longBreak: return preferences.longBreakDurationSeconds
        }
    }
}

public enum SnoozeAvailability: Sendable, Equatable {
    case available
    case limitReached
    case unavailable
}

public enum EyeBreakPhase: String, Codable, Sendable, Equatable {
    case scheduled
    case active
    case snoozed
    case deferredToPomodoroBreak
    case suppressed
}

public struct EyeBreakState: Codable, Sendable, Equatable {
    public var phase: EyeBreakPhase
    public var nextDueAt: AppInstant?
    public var activeDeadline: Deadline?
    public var lastSatisfiedAt: AppInstant?
    public var lastSuppressedAt: AppInstant?
    public var preReminderShownForDueAt: AppInstant?
    public var snoozeCount: Int

    public init(
        phase: EyeBreakPhase = .scheduled,
        nextDueAt: AppInstant? = nil,
        activeDeadline: Deadline? = nil,
        lastSatisfiedAt: AppInstant? = nil,
        lastSuppressedAt: AppInstant? = nil,
        preReminderShownForDueAt: AppInstant? = nil,
        snoozeCount: Int = 0
    ) {
        self.phase = phase
        self.nextDueAt = nextDueAt
        self.activeDeadline = activeDeadline
        self.lastSatisfiedAt = lastSatisfiedAt
        self.lastSuppressedAt = lastSuppressedAt
        self.preReminderShownForDueAt = preReminderShownForDueAt
        self.snoozeCount = snoozeCount
    }

    public func remainingSeconds(at now: AppInstant) -> Int {
        if phase == .active, let activeDeadline {
            return activeDeadline.remainingSeconds(at: now)
        }
        guard let nextDueAt else {
            return 0
        }
        return now.remainingSeconds(until: nextDueAt)
    }

    private enum CodingKeys: String, CodingKey {
        case phase
        case nextDueAt
        case activeDeadline
        case lastSatisfiedAt
        case lastSuppressedAt
        case preReminderShownForDueAt
        case snoozeCount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            phase: try container.decodeIfPresent(EyeBreakPhase.self, forKey: .phase) ?? .scheduled,
            nextDueAt: try container.decodeIfPresent(AppInstant.self, forKey: .nextDueAt),
            activeDeadline: try container.decodeIfPresent(Deadline.self, forKey: .activeDeadline),
            lastSatisfiedAt: try container.decodeIfPresent(AppInstant.self, forKey: .lastSatisfiedAt),
            lastSuppressedAt: try container.decodeIfPresent(AppInstant.self, forKey: .lastSuppressedAt),
            preReminderShownForDueAt: try container.decodeIfPresent(AppInstant.self, forKey: .preReminderShownForDueAt),
            snoozeCount: try container.decodeIfPresent(Int.self, forKey: .snoozeCount) ?? 0
        )
    }
}

public struct PresenceState: Codable, Sendable, Equatable {
    public var isInputIdle: Bool
    public var lastInputIdleSeconds: Int
    public var isSessionActive: Bool
    public var isScreenAwake: Bool

    public init(
        isInputIdle: Bool = false,
        lastInputIdleSeconds: Int = 0,
        isSessionActive: Bool = true,
        isScreenAwake: Bool = true
    ) {
        self.isInputIdle = isInputIdle
        self.lastInputIdleSeconds = lastInputIdleSeconds
        self.isSessionActive = isSessionActive
        self.isScreenAwake = isScreenAwake
    }
}

public struct SuppressionState: Codable, Sendable, Equatable {
    public var pauseUntil: Date?
    public var mutedForDate: String?
    public var presentationModeUntil: Date?
    public var isFullscreenActive: Bool

    public init(
        pauseUntil: Date? = nil,
        mutedForDate: String? = nil,
        presentationModeUntil: Date? = nil,
        isFullscreenActive: Bool = false
    ) {
        self.pauseUntil = pauseUntil
        self.mutedForDate = mutedForDate
        self.presentationModeUntil = presentationModeUntil
        self.isFullscreenActive = isFullscreenActive
    }

    public func isAutomaticReminderSuppressed(at date: Date, calendar: Calendar) -> Bool {
        hasPausedReminders(at: date, calendar: calendar) || isPresentationModeActive(at: date)
    }

    public func hasPausedReminders(at date: Date, calendar: Calendar) -> Bool {
        if let pauseUntil, date < pauseUntil { return true }
        guard let mutedForDate else { return false }
        return mutedForDate == WorkHoursPolicy.dayKey(date, calendar: calendar)
    }

    public func isPresentationModeActive(at date: Date) -> Bool {
        guard let presentationModeUntil else {
            return false
        }
        return date < presentationModeUntil
    }

    public func presentationModeRemainingSeconds(at date: Date) -> Int {
        guard let presentationModeUntil, date < presentationModeUntil else {
            return 0
        }
        return max(0, Int(ceil(presentationModeUntil.timeIntervalSince(date))))
    }

    private enum CodingKeys: String, CodingKey {
        case pauseUntil
        case mutedForDate
        case presentationModeUntil
        case isFullscreenActive
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            pauseUntil: try container.decodeIfPresent(Date.self, forKey: .pauseUntil),
            mutedForDate: try container.decodeIfPresent(String.self, forKey: .mutedForDate),
            presentationModeUntil: try container.decodeIfPresent(Date.self, forKey: .presentationModeUntil),
            isFullscreenActive: try container.decodeIfPresent(Bool.self, forKey: .isFullscreenActive) ?? false
        )
    }
}

public enum OverlayKind: String, Codable, Sendable, Equatable {
    case eyeBreak
    case shortBreak
    case longBreak
}

public struct PresentationState: Codable, Sendable, Equatable {
    public var activeOverlay: OverlayKind?

    public init(activeOverlay: OverlayKind? = nil) {
        self.activeOverlay = activeOverlay
    }
}

public struct AppState: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var preferences: AppPreferences
    public var interruptionPolicy: InterruptionPolicy
    public var pomodoro: PomodoroState
    public var eyeBreak: EyeBreakState
    public var presence: PresenceState
    public var suppression: SuppressionState
    public var presentation: PresentationState

    public init(
        schemaVersion: Int = 1,
        preferences: AppPreferences = AppPreferences(),
        interruptionPolicy: InterruptionPolicy = InterruptionPolicy(),
        pomodoro: PomodoroState = PomodoroState(),
        eyeBreak: EyeBreakState = EyeBreakState(),
        presence: PresenceState = PresenceState(),
        suppression: SuppressionState = SuppressionState(),
        presentation: PresentationState = PresentationState()
    ) {
        self.schemaVersion = schemaVersion
        self.preferences = preferences
        self.interruptionPolicy = interruptionPolicy
        self.pomodoro = pomodoro
        self.eyeBreak = eyeBreak
        self.presence = presence
        self.suppression = suppression
        self.presentation = presentation
    }

    public static func initial(now: AppInstant, preferences: AppPreferences = AppPreferences()) -> AppState {
        var state = AppState(preferences: preferences)
        state.eyeBreak.nextDueAt = now.adding(seconds: preferences.eyeBreakIntervalSeconds)
        return state
    }

    public static let focusMinuteRange = 5...90

    public var canStartFocus: Bool {
        pomodoro.runState == .idle && eyeBreak.phase != .active
    }

    public var canStartShortFocus: Bool { canStartFocus }

    public var shortFocusDurationSeconds: Int {
        min(preferences.focusDurationSeconds, 15 * 60)
    }

    public func snoozeAvailability(at date: Date, calendar: Calendar) -> SnoozeAvailability {
        let due = date.addingTimeInterval(TimeInterval(preferences.snoozeSeconds))
        guard eyeBreak.phase == .active, preferences.eyeBreakEnabled,
              WorkHoursPolicy.isInsideWorkHours(due, calendar: calendar, preferences: preferences),
              !suppression.isAutomaticReminderSuppressed(at: due, calendar: calendar) else {
            return .unavailable
        }
        return eyeBreak.snoozeCount < max(0, preferences.maxSnoozesPerEyeBreak) ? .available : .limitReached
    }
}
