import Foundation

public enum AppReducer {
    public static func reduce(
        state: inout AppState,
        event: AppEvent,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        var effects: [AppEffect] = []

        switch event {
        case .user(let action):
            effects.append(contentsOf: reduceUserAction(action, state: &state, now: now, wallDate: wallDate, calendar: calendar))
        case .clock(.tick):
            effects.append(contentsOf: reduceTick(state: &state, now: now, wallDate: wallDate, calendar: calendar))
        case .presence(let presenceEvent):
            effects.append(contentsOf: reducePresence(presenceEvent, state: &state, now: now, wallDate: wallDate, calendar: calendar))
        case .system(let systemEvent):
            effects.append(contentsOf: reduceSystem(systemEvent, state: &state, now: now, wallDate: wallDate, calendar: calendar))
        }

        if !effects.isEmpty {
            effects.append(.updateStatusItem)
        }
        return effects
    }

    private static func reduceUserAction(
        _ action: UserAction,
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        switch action {
        case .startPomodoro:
            guard state.canStartFocus else { return [] }
            return startFocus(durationSeconds: state.preferences.focusDurationSeconds, state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .startShortFocus:
            guard state.canStartFocus else { return [] }
            return startFocus(durationSeconds: state.shortFocusDurationSeconds, state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .startFocusOnce(let minutes):
            guard state.canStartFocus, AppState.focusMinuteRange.contains(minutes) else { return [] }
            return startFocus(durationSeconds: minutes * 60, state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .focusUntilEyeBreak:
            guard let seconds = state.alignedFocusSeconds(at: now, wallDate: wallDate, calendar: calendar) else { return [] }
            return startFocus(durationSeconds: seconds, state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .pausePomodoro:
            return pausePomodoro(state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .resumePomodoro:
            return resumePomodoro(state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .resetPomodoro:
            guard state.pomodoro.runState != .idle else { return [] }
            if state.pomodoro.isBreak, state.presentation.activeOverlay != .eyeBreak {
                state.presentation.activeOverlay = nil
            }
            state.pomodoro = PomodoroState(completedFocusCount: state.pomodoro.completedFocusCount)
            return [.persistState]
        case .skipPomodoroPhase:
            if state.pomodoro.phase == .focus {
                return startPomodoroBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar)
            }
            if state.pomodoro.isBreak {
                return completeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar)
            }
            return []
        case .endPomodoroBreak:
            return completeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar)
        case .requestEyeBreakNow:
            guard state.eyeBreak.phase != .active else { return [] }
            return activateEyeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar, trigger: "manual")
        case .completeEyeBreak:
            guard state.eyeBreak.phase == .active, let deadline = state.eyeBreak.activeDeadline else { return [] }
            return satisfyEyeBreak(
                state: &state,
                now: now,
                wallDate: wallDate,
                calendar: calendar,
                kind: .eyeBreakCompleted(EyeBreakPayload(durationSeconds: deadline.durationSeconds, trigger: "manual")),
                source: .user
            )
        case .snoozeEyeBreak:
            let snooze = state.preferences.snoozeSeconds
            guard state.snoozeAvailability(at: wallDate, calendar: calendar) == .available else {
                return []
            }
            state.eyeBreak.phase = .snoozed
            state.eyeBreak.lastSuppressedAt = now
            state.eyeBreak.activeDeadline = nil
            state.eyeBreak.nextDueAt = now.adding(seconds: snooze)
            state.eyeBreak.preReminderShownForDueAt = nil
            state.eyeBreak.snoozeCount += 1
            state.presentation.activeOverlay = nil
            return [
                .appendEvent(makeEvent(.eyeBreakSnoozed(SnoozePayload(snoozeSeconds: snooze)), source: .user, wallDate: wallDate, calendar: calendar)),
                .dismissOverlay,
                .persistState,
                .regenerateJournal(wallDate)
            ]
        case .skipEyeBreak:
            guard state.eyeBreak.phase == .active, let deadline = state.eyeBreak.activeDeadline else { return [] }
            let duration = deadline.durationSeconds
            resetEyeBreak(state: &state, now: now)
            return [
                .appendEvent(makeEvent(.eyeBreakSkipped(EyeBreakPayload(durationSeconds: duration, trigger: "user")), source: .user, wallDate: wallDate, calendar: calendar)),
                .dismissOverlay,
                .persistState,
                .regenerateJournal(wallDate)
            ]
        case .pauseReminders(let seconds):
            state.suppression.pauseUntil = wallDate.addingTimeInterval(TimeInterval(seconds))
            state.suppression.mutedForDate = nil
            return suppressEyeBreak(state: &state, until: now.adding(seconds: seconds))
        case .muteRemindersForToday:
            state.suppression.mutedForDate = WorkHoursPolicy.dayKey(wallDate, calendar: calendar)
            state.suppression.pauseUntil = nil
            return suppressEyeBreak(state: &state, until: now.adding(seconds: state.preferences.eyeBreakIntervalSeconds))
        case .resumeReminders:
            guard state.suppression.hasPausedReminders(at: wallDate, calendar: calendar) else { return [] }
            state.suppression.pauseUntil = nil
            state.suppression.mutedForDate = nil
            resumeEyeBreakSchedule(state: &state, now: now, wallDate: wallDate, calendar: calendar)
            return [.persistState]
        case .startPresentationMode(let seconds):
            let duration = max(60, seconds)
            state.suppression.presentationModeUntil = wallDate.addingTimeInterval(TimeInterval(duration))
            return suppressEyeBreak(state: &state, until: now.adding(seconds: duration))
        case .endPresentationMode:
            state.suppression.presentationModeUntil = nil
            resumeEyeBreakSchedule(state: &state, now: now, wallDate: wallDate, calendar: calendar)
            return [.persistState]
        case .previewPreferences(let preferences):
            return applyPreferences(preferences, to: &state, now: now)
        case .commitPreferences(let preferences):
            return applyPreferences(preferences, to: &state, now: now) + [
                .appendEvent(makeEvent(.settingsChanged(SettingsChangedPayload(preferences: preferences)), source: .user, wallDate: wallDate, calendar: calendar)),
                .persistState,
                .regenerateJournal(wallDate)
            ]
        case .updatePreferences(let preferences):
            return reduceUserAction(.commitPreferences(preferences), state: &state, now: now, wallDate: wallDate, calendar: calendar)
        }
    }

    private static func reduceTick(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        var effects: [AppEffect] = []

        effects.append(contentsOf: maybeCompleteActiveEyeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar))

        // A delayed tick may span the entire break. Check its elapsed time before clearing it.
        effects.append(contentsOf: maybeSatisfyEyeBreakFromPomodoroBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar))
        if state.pomodoro.runState == .running, let deadline = state.pomodoro.deadline, deadline.hasExpired(at: now) {
            if state.pomodoro.phase == .focus {
                effects.append(contentsOf: startPomodoroBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar))
            } else if state.pomodoro.isBreak {
                effects.append(contentsOf: completeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar))
            }
        }

        effects.append(contentsOf: maybeShowPreReminder(state: &state, now: now, wallDate: wallDate, calendar: calendar))
        effects.append(contentsOf: maybeStartDueEyeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar))
        return effects
    }

    private static func resetEyeBreak(state: inout AppState, now: AppInstant) {
        state.eyeBreak = EyeBreakState(
            nextDueAt: now.adding(seconds: state.preferences.eyeBreakIntervalSeconds),
            lastSatisfiedAt: state.eyeBreak.lastSatisfiedAt
        )
        state.presentation.activeOverlay = nil
    }

    private static func suppressEyeBreak(state: inout AppState, until dueAt: AppInstant) -> [AppEffect] {
        state.eyeBreak = EyeBreakState(nextDueAt: dueAt, lastSatisfiedAt: state.eyeBreak.lastSatisfiedAt)
        state.presentation.activeOverlay = nil
        return [.dismissOverlay, .persistState]
    }

    private static func resumeEyeBreakSchedule(state: inout AppState, now: AppInstant, wallDate: Date, calendar: Calendar) {
        guard !state.suppression.isAutomaticReminderSuppressed(at: wallDate, calendar: calendar),
              state.eyeBreak.phase == .scheduled else { return }
        state.eyeBreak.nextDueAt = now.adding(seconds: state.preferences.eyeBreakIntervalSeconds)
        state.eyeBreak.preReminderShownForDueAt = nil
    }

    private static func applyPreferences(
        _ preferences: AppPreferences,
        to state: inout AppState,
        now: AppInstant
    ) -> [AppEffect] {
        let old = state.preferences
        state.preferences = preferences
        state.interruptionPolicy.snoozeSeconds = preferences.snoozeSeconds

        if old.eyeBreakEnabled && !preferences.eyeBreakEnabled {
            resetEyeBreak(state: &state, now: now)
            return [.dismissOverlay]
        }
        if state.eyeBreak.phase == .active {
            return old.eyeBreakOverlayEnabled && !preferences.eyeBreakOverlayEnabled ? [.dismissOverlay] : []
        }
        let intervalChanged = old.eyeBreakIntervalSeconds != preferences.eyeBreakIntervalSeconds
        let regularSchedule = state.eyeBreak.phase == .scheduled || state.eyeBreak.phase == .suppressed
        if old.eyeBreakEnabled != preferences.eyeBreakEnabled || state.eyeBreak.nextDueAt == nil || (intervalChanged && regularSchedule) {
            state.eyeBreak = EyeBreakState(
                nextDueAt: now.adding(seconds: preferences.eyeBreakIntervalSeconds),
                lastSatisfiedAt: state.eyeBreak.lastSatisfiedAt
            )
        }
        return []
    }

    private static func reducePresence(
        _ event: PresenceEvent,
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        switch event {
        case .sleepStarted:
            state.presence.isScreenAwake = false
            resetEyeBreak(state: &state, now: now)
            return [
                .appendEvent(makeEvent(.sleepStarted(SystemPayload(detail: "system sleep")), source: .system, wallDate: wallDate, calendar: calendar)),
                .dismissOverlay,
                .persistState
            ]
        case .wakeDetected:
            state.presence.isScreenAwake = true
            resetEyeBreak(state: &state, now: now)
            return [
                .appendEvent(makeEvent(.wakeDetected(SystemPayload(detail: "system wake")), source: .system, wallDate: wallDate, calendar: calendar)),
                .dismissOverlay,
                .persistState
            ]
        case .screenLocked:
            state.presence.isSessionActive = false
            resetEyeBreak(state: &state, now: now)
            return [
                .appendEvent(makeEvent(.screenLocked(SystemPayload(detail: "screen locked")), source: .system, wallDate: wallDate, calendar: calendar)),
                .dismissOverlay,
                .persistState
            ]
        case .screenUnlocked:
            state.presence.isSessionActive = true
            resetEyeBreak(state: &state, now: now)
            return [
                .appendEvent(makeEvent(.screenUnlocked(SystemPayload(detail: "screen unlocked")), source: .system, wallDate: wallDate, calendar: calendar)),
                .dismissOverlay,
                .persistState
            ]
        case .idleThresholdReached(let idleSeconds):
            guard !state.presence.isInputIdle, idleSeconds >= state.preferences.idleThresholdSeconds else { return [] }
            state.presence.isInputIdle = true
            state.presence.lastInputIdleSeconds = idleSeconds
            return inferRest(
                state: &state,
                now: now,
                wallDate: wallDate,
                calendar: calendar,
                idleSeconds: idleSeconds,
                reason: "inputIdle"
            )
        case .userReturned(let idleSeconds):
            guard state.presence.isInputIdle else { return [] }
            state.presence.isInputIdle = false
            state.presence.lastInputIdleSeconds = idleSeconds
            // The threshold crossing already logged this absence.
            resumeEyeBreakSchedule(state: &state, now: now, wallDate: wallDate, calendar: calendar)
            return [.persistState]
        }
    }

    private static func reduceSystem(
        _ event: SystemEvent,
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        switch event {
        case .workHoursStarted:
            if state.eyeBreak.nextDueAt == nil {
                state.eyeBreak.nextDueAt = now.adding(seconds: state.preferences.eyeBreakIntervalSeconds)
                state.eyeBreak.preReminderShownForDueAt = nil
            }
            return [.persistState]
        case .workHoursEnded:
            state.presentation.activeOverlay = nil
            state.eyeBreak.activeDeadline = nil
            state.eyeBreak.phase = .scheduled
            state.eyeBreak.nextDueAt = now.adding(seconds: state.preferences.eyeBreakIntervalSeconds)
            state.eyeBreak.preReminderShownForDueAt = nil
            return [.dismissOverlay, .persistState]
        case .screensChanged:
            if state.eyeBreak.phase == .active {
                return [
                    .showOverlay(OverlayRequest(
                        kind: .eyeBreak,
                        durationSeconds: state.eyeBreak.remainingSeconds(at: now),
                        message: "看向 6 米外"
                    ))
                ]
            }
            return []
        case .fullscreenActivityChanged(let isActive):
            guard state.suppression.isFullscreenActive != isActive else {
                return []
            }
            state.suppression.isFullscreenActive = isActive
            return [.persistState]
        }
    }

    private static func startFocus(
        durationSeconds: Int,
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        let sessionID = UUID()
        state.pomodoro.phase = .focus
        state.pomodoro.runState = .running
        state.pomodoro.deadline = Deadline(startedAt: now, durationSeconds: durationSeconds)
        state.pomodoro.remainingWhenPausedSeconds = nil
        state.pomodoro.currentSessionID = sessionID
        state.pomodoro.phaseDurationSeconds = durationSeconds

        let payload = FocusPayload(durationSeconds: durationSeconds, sessionID: sessionID)
        return [
            .appendEvent(makeEvent(.pomodoroStarted(payload), source: .user, wallDate: wallDate, calendar: calendar)),
            .persistState,
            .regenerateJournal(wallDate)
        ]
    }

    private static func pausePomodoro(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.pomodoro.runState == .running else {
            return []
        }
        let remaining = state.pomodoro.remainingSeconds(at: now)
        state.pomodoro.runState = .paused
        state.pomodoro.remainingWhenPausedSeconds = remaining
        state.pomodoro.deadline = nil

        let sessionID = state.pomodoro.currentSessionID ?? UUID()
        return [
            .appendEvent(makeEvent(.pomodoroPaused(FocusPayload(durationSeconds: remaining, sessionID: sessionID)), source: .user, wallDate: wallDate, calendar: calendar)),
            .persistState,
            .regenerateJournal(wallDate)
        ]
    }

    private static func resumePomodoro(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.pomodoro.runState == .paused else {
            return []
        }
        let remaining = max(1, state.pomodoro.remainingWhenPausedSeconds ?? state.pomodoro.duration(using: state.preferences))
        state.pomodoro.runState = .running
        state.pomodoro.deadline = Deadline(startedAt: now, durationSeconds: remaining)
        state.pomodoro.remainingWhenPausedSeconds = nil

        let sessionID = state.pomodoro.currentSessionID ?? UUID()
        return [
            .appendEvent(makeEvent(.pomodoroResumed(FocusPayload(durationSeconds: remaining, sessionID: sessionID)), source: .user, wallDate: wallDate, calendar: calendar)),
            .persistState,
            .regenerateJournal(wallDate)
        ]
    }

    private static func startPomodoroBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        let sessionID = state.pomodoro.currentSessionID ?? UUID()
        let duration = state.pomodoro.duration(using: state.preferences)
        let completed = state.pomodoro.deadline?.hasExpired(at: now) == true
        let focusEvent: EventKind
        if completed {
            state.pomodoro.completedFocusCount += 1
            focusEvent = .pomodoroFocusCompleted(FocusPayload(durationSeconds: duration, sessionID: sessionID))
        } else {
            let elapsed = max(0, duration - state.pomodoro.remainingSeconds(at: now))
            focusEvent = .pomodoroFocusSkipped(FocusPayload(durationSeconds: elapsed, sessionID: sessionID))
        }
        let longBreak = completed && state.pomodoro.completedFocusCount % max(1, state.preferences.longBreakEvery) == 0
        let nextBreak: PomodoroPhase = longBreak ? .longBreak : .shortBreak
        let breakDuration = longBreak ? state.preferences.longBreakDurationSeconds : state.preferences.shortBreakDurationSeconds
        let source: EventSource = completed ? .system : .user

        state.pomodoro.phase = nextBreak
        state.pomodoro.runState = .running
        state.pomodoro.deadline = Deadline(startedAt: now, durationSeconds: breakDuration)
        state.pomodoro.phaseDurationSeconds = breakDuration
        state.pomodoro.remainingWhenPausedSeconds = nil

        var effects: [AppEffect] = [
            .appendEvent(makeEvent(focusEvent, source: source, wallDate: wallDate, calendar: calendar)),
            .appendEvent(makeEvent(.pomodoroBreakStarted(BreakPayload(phase: nextBreak, durationSeconds: breakDuration, sessionID: sessionID)), source: source, wallDate: wallDate, calendar: calendar))
        ]
        if state.eyeBreak.phase != .active {
            let kind: OverlayKind = longBreak ? .longBreak : .shortBreak
            state.presentation.activeOverlay = kind
            effects.append(.showOverlay(OverlayRequest(kind: kind, durationSeconds: breakDuration, message: "休息完成后再继续")))
        }
        return effects + [.persistState, .regenerateJournal(wallDate)]
    }

    private static func completeBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.pomodoro.isBreak else {
            return []
        }
        let phase = state.pomodoro.phase
        let sessionID = state.pomodoro.currentSessionID
        let duration = max(0, state.pomodoro.duration(using: state.preferences) - state.pomodoro.remainingSeconds(at: now))
        let source: EventSource = state.pomodoro.deadline?.hasExpired(at: now) == true ? .system : .user
        state.pomodoro = PomodoroState(completedFocusCount: state.pomodoro.completedFocusCount)
        if state.presentation.activeOverlay != .eyeBreak {
            state.presentation.activeOverlay = nil
        }
        return [
            .appendEvent(makeEvent(.pomodoroBreakCompleted(BreakPayload(phase: phase, durationSeconds: duration, sessionID: sessionID)), source: source, wallDate: wallDate, calendar: calendar)),
            .persistState,
            .regenerateJournal(wallDate)
        ]
    }

    private static func maybeStartDueEyeBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.preferences.eyeBreakEnabled, !state.pomodoro.isRunningBreak else {
            return []
        }
        guard state.eyeBreak.phase != .active else {
            return []
        }
        guard state.presence.isSessionActive && state.presence.isScreenAwake && !state.presence.isInputIdle else {
            return []
        }
        guard let dueAt = state.eyeBreak.nextDueAt, now >= dueAt else {
            return []
        }

        if state.suppression.isAutomaticReminderSuppressed(at: wallDate, calendar: calendar) {
            state.eyeBreak.phase = .scheduled
            let delay = state.suppression.presentationModeRemainingSeconds(at: wallDate)
            state.eyeBreak.nextDueAt = now.adding(seconds: max(60, delay > 0 ? delay : state.preferences.eyeBreakIntervalSeconds))
            state.eyeBreak.preReminderShownForDueAt = nil
            return [.persistState]
        }

        guard WorkHoursPolicy.isInsideWorkHours(wallDate, calendar: calendar, preferences: state.preferences) else {
            state.eyeBreak.phase = .suppressed
            state.eyeBreak.nextDueAt = now.adding(seconds: state.preferences.eyeBreakIntervalSeconds)
            state.eyeBreak.preReminderShownForDueAt = nil
            return [
                .appendEvent(makeEvent(.workHoursSuppressed(SystemPayload(detail: "outside work hours")), source: .system, wallDate: wallDate, calendar: calendar)),
                .persistState,
                .regenerateJournal(wallDate)
            ]
        }

        if state.preferences.reduceFullscreenInterruptions,
           state.suppression.isFullscreenActive,
           state.eyeBreak.snoozeCount < max(0, state.preferences.maxSnoozesPerEyeBreak) {
            let delay = min(max(60, state.preferences.snoozeSeconds), state.preferences.eyeBreakIntervalSeconds)
            state.eyeBreak.phase = .snoozed
            state.eyeBreak.lastSuppressedAt = now
            state.eyeBreak.nextDueAt = now.adding(seconds: delay)
            state.eyeBreak.preReminderShownForDueAt = nil
            state.eyeBreak.snoozeCount += 1
            return [
                .appendEvent(makeEvent(.eyeBreakSnoozed(SnoozePayload(snoozeSeconds: delay)), source: .system, wallDate: wallDate, calendar: calendar)),
                .persistState,
                .regenerateJournal(wallDate)
            ]
        }

        if state.pomodoro.phase == .focus && state.pomodoro.runState == .running {
            let remaining = state.pomodoro.remainingSeconds(at: now)
            if remaining <= state.interruptionPolicy.mergeWindowSeconds {
                state.eyeBreak.phase = .deferredToPomodoroBreak
                state.eyeBreak.nextDueAt = state.pomodoro.deadline?.endsAt
                state.eyeBreak.preReminderShownForDueAt = nil
                return [.persistState]
            }
        }

        return activateEyeBreak(state: &state, now: now, wallDate: wallDate, calendar: calendar, trigger: "scheduled")
    }

    private static func maybeShowPreReminder(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.preferences.eyeBreakEnabled, state.preferences.preReminderEnabled, !state.pomodoro.isRunningBreak else {
            return []
        }
        guard state.eyeBreak.phase == .scheduled || state.eyeBreak.phase == .snoozed else {
            return []
        }
        guard state.presentation.activeOverlay == nil else {
            return []
        }
        guard state.presence.isSessionActive && state.presence.isScreenAwake && !state.presence.isInputIdle else {
            return []
        }
        guard !state.suppression.isAutomaticReminderSuppressed(at: wallDate, calendar: calendar) else {
            return []
        }
        guard WorkHoursPolicy.isInsideWorkHours(wallDate, calendar: calendar, preferences: state.preferences) else {
            return []
        }
        guard !(state.preferences.reduceFullscreenInterruptions && state.suppression.isFullscreenActive) else {
            return []
        }
        guard let dueAt = state.eyeBreak.nextDueAt else {
            return []
        }

        let remaining = now.remainingSeconds(until: dueAt)
        let lead = max(10, min(30, state.preferences.preReminderLeadSeconds))
        guard remaining > 0, remaining <= lead else {
            return []
        }
        guard state.eyeBreak.preReminderShownForDueAt != dueAt else {
            return []
        }

        if state.pomodoro.phase == .focus,
           state.pomodoro.runState == .running,
           state.pomodoro.remainingSeconds(at: dueAt) <= state.interruptionPolicy.mergeWindowSeconds {
            return []
        }

        state.eyeBreak.preReminderShownForDueAt = dueAt
        return [
            .showPreReminder(PreReminderRequest(
                leadSeconds: remaining,
                message: "眼休将在 \(remaining) 秒后开始"
            )),
            .persistState
        ]
    }

    private static func maybeCompleteActiveEyeBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.eyeBreak.phase == .active, let deadline = state.eyeBreak.activeDeadline, deadline.hasExpired(at: now) else {
            return []
        }

        return satisfyEyeBreak(
            state: &state,
            now: now,
            wallDate: wallDate,
            calendar: calendar,
            kind: .eyeBreakCompleted(EyeBreakPayload(durationSeconds: deadline.durationSeconds, trigger: "timer")),
            source: .system
        )
    }

    private static func activateEyeBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar,
        trigger: String
    ) -> [AppEffect] {
        let duration = state.preferences.eyeBreakDurationSeconds
        state.eyeBreak.phase = .active
        state.eyeBreak.activeDeadline = Deadline(startedAt: now, durationSeconds: duration)
        state.eyeBreak.nextDueAt = nil
        state.eyeBreak.preReminderShownForDueAt = nil
        state.presentation.activeOverlay = .eyeBreak

        return [
            .appendEvent(makeEvent(.eyeBreakDue(EyeBreakPayload(durationSeconds: duration, trigger: trigger)), source: trigger == "manual" ? .user : .system, wallDate: wallDate, calendar: calendar)),
            .showOverlay(OverlayRequest(kind: .eyeBreak, durationSeconds: duration, message: "看向 6 米外")),
            .persistState,
            .regenerateJournal(wallDate)
        ]
    }

    private static func maybeSatisfyEyeBreakFromPomodoroBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar
    ) -> [AppEffect] {
        guard state.preferences.eyeBreakEnabled, state.interruptionPolicy.pomodoroBreakSatisfiesEyeBreak else {
            return []
        }
        guard state.pomodoro.isRunningBreak, let deadline = state.pomodoro.deadline else {
            return []
        }
        guard deadline.elapsedSeconds(at: now) >= state.preferences.eyeBreakDurationSeconds else {
            return []
        }
        let expiredDuringBreak = state.eyeBreak.nextDueAt.map { $0 <= min(now, deadline.endsAt) } ?? false
        guard state.eyeBreak.phase == .deferredToPomodoroBreak || expiredDuringBreak else {
            return []
        }

        if let satisfied = state.eyeBreak.lastSatisfiedAt, satisfied >= deadline.startedAt {
            // A long break can span multiple reminder intervals, but counts as one rest.
            state.eyeBreak.nextDueAt = now.adding(seconds: state.preferences.eyeBreakIntervalSeconds)
            state.eyeBreak.preReminderShownForDueAt = nil
            return [.persistState]
        }
        return inferRest(
            state: &state,
            now: now,
            wallDate: wallDate,
            calendar: calendar,
            idleSeconds: state.preferences.eyeBreakDurationSeconds,
            reason: "pomodoroBreak"
        )
    }

    private static func satisfyEyeBreak(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar,
        kind: EventKind,
        source: EventSource
    ) -> [AppEffect] {
        resetEyeBreak(state: &state, now: now)
        state.eyeBreak.lastSatisfiedAt = now

        return [
            .appendEvent(makeEvent(kind, source: source, wallDate: wallDate, calendar: calendar)),
            .dismissOverlay,
            .persistState,
            .regenerateJournal(wallDate)
        ]
    }

    private static func inferRest(
        state: inout AppState,
        now: AppInstant,
        wallDate: Date,
        calendar: Calendar,
        idleSeconds: Int,
        reason: String
    ) -> [AppEffect] {
        satisfyEyeBreak(
            state: &state, now: now, wallDate: wallDate, calendar: calendar,
            kind: .inferredRest(InferredRestPayload(idleSeconds: idleSeconds, reason: reason)),
            source: .system
        )
    }

    private static func makeEvent(
        _ kind: EventKind,
        source: EventSource,
        wallDate: Date,
        calendar: Calendar
    ) -> EventEnvelope {
        EventEnvelope(
            occurredAt: wallDate,
            timeZoneIdentifier: calendar.timeZone.identifier,
            kind: kind,
            source: source
        )
    }
}
