import Foundation
import Testing
import XGFocusCore

@Suite("Recovery after app restart")
struct RecoveryTests {
    private let saved = AppInstant(milliseconds: 1_200_250)
    private let launch = AppInstant(milliseconds: 10_000)
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    private func recover(_ state: AppState, preferences: AppPreferences = .init()) -> AppState {
        state.recovered(savedAt: saved, now: launch, wallDate: date, calendar: calendar, preferences: preferences)
    }

    @Test("Running phases pause at the saved uptime until explicitly resumed",
          arguments: [PomodoroPhase.focus, .shortBreak, .longBreak])
    func runningPhase(_ phase: PomodoroPhase) {
        let session = UUID()
        let pomodoro = PomodoroState(
            phase: phase, runState: .running,
            deadline: Deadline(startedAt: .init(milliseconds: 1_100_000), durationSeconds: 300),
            phaseDurationSeconds: 300, completedFocusCount: 3, currentSessionID: session
        )
        var state = recover(AppState(pomodoro: pomodoro))
        #expect(state.pomodoro.runState == .paused)
        #expect(state.pomodoro.phase == phase)
        #expect(state.pomodoro.deadline == nil)
        #expect(state.pomodoro.remainingWhenPausedSeconds == 200)
        #expect(state.pomodoro.phaseDurationSeconds == 300)
        #expect(state.pomodoro.currentSessionID == session)
        #expect(state.pomodoro.completedFocusCount == 3)

        let later = launch.adding(seconds: 600)
        let effects = AppReducer.reduce(state: &state, event: .clock(.tick), now: later, wallDate: date, calendar: calendar)
        #expect(effects.isEmpty)
        #expect(state.pomodoro.remainingSeconds(at: later) == 200)
        _ = AppReducer.reduce(state: &state, event: .user(.resumePomodoro), now: later, wallDate: date, calendar: calendar)
        #expect(state.pomodoro.deadline == Deadline(startedAt: later, durationSeconds: 200))
    }

    @Test("An immediate update keeps the active session and its original deadline")
    func liveUpdate() {
        let timer = PomodoroState(
            phase: .focus, runState: .running,
            deadline: Deadline(startedAt: saved.adding(seconds: -10), durationSeconds: 300),
            phaseDurationSeconds: 300, currentSessionID: UUID()
        )
        func restart(_ current: PomodoroState, start: AppInstant?, now: AppInstant) -> PomodoroState {
            AppState(pomodoro: current).recovered(
                savedAt: saved, now: now, wallDate: date, calendar: calendar,
                preferences: .init(), updateStartedAt: start
            ).pomodoro
        }
        let start = saved.adding(seconds: -1)
        let next = saved.adding(seconds: 3)
        let continued = restart(timer, start: start, now: next)
        #expect(continued == timer)
        #expect(continued.remainingSeconds(at: next) == 287)
        let paused = restart(timer, start: nil, now: next)
        #expect(paused.runState == .paused)
        #expect(restart(paused, start: start, now: next) == paused)
        #expect(restart(timer, start: start, now: launch) == paused)
        #expect(restart(timer, start: next, now: next) == paused)
        #expect(restart(timer, start: start, now: saved.adding(seconds: 61)) == paused)
    }

    @Test("An idle or already paused timer survives repeated restarts")
    func unchangedTimers() {
        let idle = PomodoroState(completedFocusCount: 2)
        let paused = PomodoroState(
            phase: .focus, runState: .paused, remainingWhenPausedSeconds: 57,
            phaseDurationSeconds: 300, completedFocusCount: 2, currentSessionID: UUID()
        )
        for timer in [idle, paused] {
            let restored = recover(AppState(pomodoro: timer))
            #expect(restored.pomodoro == timer)
            #expect(recover(restored).pomodoro == timer)
        }
    }

    @Test("Legacy snapshots keep the saved focus duration when preferences have changed")
    func legacyPhaseDuration() {
        let timer = PomodoroState(phase: .focus, runState: .paused, remainingWhenPausedSeconds: 300)
        let snapshot = AppState(preferences: AppPreferences(focusDurationSeconds: 900), pomodoro: timer)
        let restored = recover(snapshot, preferences: AppPreferences(focusDurationSeconds: 1_800))
        #expect(restored.pomodoro.phaseDurationSeconds == 900)
        #expect(restored.preferences.focusDurationSeconds == 1_800)
    }

    @Test("An expired deadline does not count as a completed focus on relaunch")
    func expiredDeadline() {
        let timer = PomodoroState(
            phase: .focus, runState: .running,
            deadline: Deadline(startedAt: saved.adding(seconds: -60), durationSeconds: 60)
        )
        var state = recover(AppState(pomodoro: timer))
        let effects = AppReducer.reduce(state: &state, event: .clock(.tick), now: launch, wallDate: date, calendar: calendar)
        #expect(effects.isEmpty)
        #expect(state.pomodoro.runState == .paused)
        #expect(state.pomodoro.completedFocusCount == 0)
    }

    @Test("Stale eye breaks, overlays and machine state are discarded",
          arguments: [EyeBreakPhase.active, .scheduled, .snoozed, .deferredToPomodoroBreak, .suppressed])
    func eyeBreak(_ phase: EyeBreakPhase) {
        let overdue = saved.adding(seconds: -10)
        var state = AppState()
        state.eyeBreak = EyeBreakState(
            phase: phase,
            nextDueAt: phase == .active ? nil : overdue,
            activeDeadline: phase == .active ? Deadline(startedAt: overdue, durationSeconds: 20) : nil,
            preReminderShownForDueAt: overdue,
            snoozeCount: 2
        )
        state.presentation.activeOverlay = .eyeBreak
        state.presence = PresenceState(isInputIdle: true, isSessionActive: false, isScreenAwake: false)
        state.suppression.isFullscreenActive = true
        let preferences = AppPreferences(eyeBreakIntervalSeconds: 600, workHoursEnabled: false)
        var restored = recover(state, preferences: preferences)
        #expect(restored.presence == PresenceState())
        #expect(restored.presentation.activeOverlay == nil)
        #expect(!restored.suppression.isFullscreenActive)
        #expect(restored.eyeBreak == EyeBreakState(nextDueAt: launch.adding(seconds: 600)))
        let effects = AppReducer.reduce(state: &restored, event: .clock(.tick), now: launch, wallDate: date, calendar: calendar)
        #expect(effects.isEmpty)
    }

    @Test("Only unexpired reminder suppression survives across calendar days")
    func suppression() {
        let active = SuppressionState(
            pauseUntil: date.addingTimeInterval(60),
            mutedForDate: WorkHoursPolicy.dayKey(date, calendar: calendar),
            presentationModeUntil: date.addingTimeInterval(120)
        )
        #expect(recover(AppState(suppression: active)).suppression == active)
        let expired = SuppressionState(
            pauseUntil: date,
            mutedForDate: WorkHoursPolicy.dayKey(date.addingTimeInterval(-86_400), calendar: calendar),
            presentationModeUntil: date.addingTimeInterval(-1)
        )
        #expect(recover(AppState(suppression: expired)).suppression == SuppressionState())
    }
}
