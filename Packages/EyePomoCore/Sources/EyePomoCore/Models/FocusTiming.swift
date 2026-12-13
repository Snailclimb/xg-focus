import Foundation

/// What the next automatic reminder will do if the current schedule is left alone.
public enum FocusEyeBreak: Equatable, Sendable {
    case duringFocus(inSeconds: Int)
    case combinedWithBreak
}

public extension AppState {
    /// Use the same due time as the reminder, read again when the action is pressed.
    /// A pause or manual eye break later on can still change the two schedules independently.
    func alignedFocusSeconds(at now: AppInstant, wallDate: Date, calendar: Calendar) -> Int? {
        guard canStartFocus, eyeBreak.phase == .scheduled || eyeBreak.phase == .suppressed,
              let seconds = nextReminderSeconds(at: now, wallDate: wallDate, calendar: calendar),
              seconds >= Self.focusMinuteRange.lowerBound * 60,
              seconds <= Self.focusMinuteRange.upperBound * 60,
              preferences.focusDurationSeconds - seconds > interruptionPolicy.mergeWindowSeconds,
              canCombineNextBreak else { return nil }
        return seconds
    }

    func focusEyeBreak(at now: AppInstant, wallDate: Date, calendar: Calendar) -> FocusEyeBreak? {
        guard pomodoro.phase == .focus, pomodoro.runState == .running, let deadline = pomodoro.deadline,
              !deadline.hasExpired(at: now),
              let seconds = nextReminderSeconds(at: now, wallDate: wallDate, calendar: calendar),
              let due = eyeBreak.nextDueAt, due <= deadline.endsAt else { return nil }
        if deadline.remainingSeconds(at: due) <= interruptionPolicy.mergeWindowSeconds {
            return canCombineNextBreak ? .combinedWithBreak : nil
        }
        return .duringFocus(inSeconds: seconds)
    }

    private var canCombineNextBreak: Bool {
        let isLong = (pomodoro.completedFocusCount + 1).isMultiple(of: max(1, preferences.longBreakEvery))
        let length = isLong ? preferences.longBreakDurationSeconds : preferences.shortBreakDurationSeconds
        return interruptionPolicy.pomodoroBreakSatisfiesEyeBreak && length >= preferences.eyeBreakDurationSeconds
    }

    private func nextReminderSeconds(at now: AppInstant, wallDate: Date, calendar: Calendar) -> Int? {
        guard preferences.eyeBreakEnabled, eyeBreak.phase != .active,
              presence.isSessionActive, presence.isScreenAwake, !presence.isInputIdle,
              !(preferences.reduceFullscreenInterruptions && suppression.isFullscreenActive),
              !suppression.isAutomaticReminderSuppressed(at: wallDate, calendar: calendar),
              let due = eyeBreak.nextDueAt, due > now,
              WorkHoursPolicy.isInsideWorkHours(wallDate, calendar: calendar, preferences: preferences)
        else { return nil }
        let seconds = now.remainingSeconds(until: due)
        let planned = wallDate.addingTimeInterval(TimeInterval(seconds))
        guard WorkHoursPolicy.isInsideWorkHours(planned, calendar: calendar, preferences: preferences) else { return nil }
        return seconds
    }
}
