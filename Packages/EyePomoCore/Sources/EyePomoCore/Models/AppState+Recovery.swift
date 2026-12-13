import Foundation

public extension AppState {
    /// The saved uptime and the current uptime may belong to different boots.
    /// Only the saved one can measure time left on the old deadline.
    func recovered(
        savedAt savedInstant: AppInstant,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar,
        preferences: AppPreferences
    ) -> AppState {
        // Start a fresh eye-break interval and let system monitors repopulate presence.
        var result = AppState.initial(now: now, preferences: preferences)
        result.interruptionPolicy = interruptionPolicy
        result.interruptionPolicy.snoozeSeconds = preferences.snoozeSeconds

        result.pomodoro.completedFocusCount = pomodoro.completedFocusCount
        if pomodoro.phase != .idle, pomodoro.runState != .idle {
            let remaining = pomodoro.remainingSeconds(at: savedInstant)
            result.pomodoro = pomodoro
            result.pomodoro.runState = .paused
            // Older snapshots stored the configured duration only in preferences.
            result.pomodoro.phaseDurationSeconds = pomodoro.duration(using: self.preferences)
            result.pomodoro.remainingWhenPausedSeconds = max(1, remaining)
            result.pomodoro.deadline = nil
        }

        if let pauseUntil = suppression.pauseUntil, pauseUntil > wallDate {
            result.suppression.pauseUntil = pauseUntil
        }
        if suppression.mutedForDate == WorkHoursPolicy.dayKey(wallDate, calendar: calendar) {
            result.suppression.mutedForDate = suppression.mutedForDate
        }
        if suppression.isPresentationModeActive(at: wallDate) {
            result.suppression.presentationModeUntil = suppression.presentationModeUntil
        }
        return result
    }
}
