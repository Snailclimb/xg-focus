import EyePomoCore
import Foundation
import Testing

@Suite("Timing, controls and daily progress")
struct TimerBehaviorTests {
    private let start = AppInstant(milliseconds: 0)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    @discardableResult
    private func send(_ event: AppEvent, to state: inout AppState, at second: Int) -> [AppEffect] {
        AppReducer.reduce(
            state: &state, event: event, now: start.adding(seconds: second),
            wallDate: day.addingTimeInterval(Double(second)), calendar: calendar
        )
    }

    private func events(_ effects: [AppEffect]) -> [EventEnvelope] {
        effects.compactMap { if case .appendEvent(let event) = $0 { event } else { nil } }
    }

    @Test("Countdown rounds up while elapsed time rounds down")
    func rounding() {
        let deadline = Deadline(startedAt: start, durationSeconds: 20)
        let last = AppInstant(milliseconds: 19_999)
        #expect(deadline.elapsedSeconds(at: last) == 19)
        #expect(deadline.remainingSeconds(at: last) == 1)
        #expect(!deadline.hasExpired(at: last))
        #expect(deadline.remainingSeconds(at: deadline.endsAt) == 0)
        #expect(EyeBreakState(nextDueAt: deadline.endsAt).remainingSeconds(at: last) == 1)
    }

    @Test("Skipping focus starts a short break without credit, even when paused", arguments: [false, true])
    func skippedFocus(paused: Bool) throws {
        var state = AppState.initial(now: start, preferences: AppPreferences(workHoursEnabled: false))
        state.pomodoro.completedFocusCount = 3
        send(.user(.startPomodoro), to: &state, at: 0)
        let session = state.pomodoro.currentSessionID
        if paused { send(.user(.pausePomodoro), to: &state, at: 5) }
        let logged = events(send(.user(.skipPomodoroPhase), to: &state, at: 10))
        #expect(state.pomodoro.phase == .shortBreak)
        #expect(state.pomodoro.completedFocusCount == 3)
        #expect(logged.count == 2)
        let first = try #require(logged.first)
        guard case .pomodoroFocusSkipped(let payload) = first.kind else {
            Issue.record("Expected a skipped focus event")
            return
        }
        #expect(payload.sessionID == session)
        #expect(first.source == .user)
        #expect(payload.durationSeconds == (paused ? 5 : 10))
        let encoded = try EventLogCodec.encodeLine(first)
        #expect(EventLogCodec.decodeJSONLLines(encoded).events == [first])
        let summary = DailySummaryBuilder.build(events: logged, day: day, calendar: calendar)
        #expect(summary.focusSessionsCompleted == 0)
        #expect(summary.focusMinutes == 0)

        send(.user(.endPomodoroBreak), to: &state, at: 11)
        send(.user(.startPomodoro), to: &state, at: 12)
        send(.clock(.tick), to: &state, at: 1512)
        #expect(state.pomodoro.phase == .longBreak)
    }

    @Test("Changing duration during a pause only affects the next session")
    func stablePhaseDuration() {
        var state = AppState.initial(now: start, preferences: AppPreferences(workHoursEnabled: false))
        send(.user(.startPomodoro), to: &state, at: 0)
        send(.user(.pausePomodoro), to: &state, at: 750)
        var updated = state.preferences
        updated.focusDurationSeconds = 60 * 60
        send(.user(.updatePreferences(updated)), to: &state, at: 800)
        send(.user(.resumePomodoro), to: &state, at: 850)
        #expect(state.displaySnapshot(at: start.adding(seconds: 850)).progress == 0.5)
        let logged = events(send(.clock(.tick), to: &state, at: 1600))
        let summary = DailySummaryBuilder.build(events: logged, day: day, calendar: calendar)
        #expect(summary.focusSessionsCompleted == 1)
        #expect(summary.focusMinutes == 25)
        send(.user(.endPomodoroBreak), to: &state, at: 1601)
        send(.user(.startPomodoro), to: &state, at: 1602)
        #expect(state.pomodoro.deadline?.durationSeconds == 3600)
    }

    @Test("The menu controls the active eye break while focus continues in the background")
    func activeEyeBreak() {
        var state = AppState.initial(now: start, preferences: AppPreferences(eyeBreakEnabled: false))
        send(.user(.startPomodoro), to: &state, at: 0)
        let focus = state.pomodoro
        send(.user(.requestEyeBreakNow), to: &state, at: 10)
        #expect(send(.user(.requestEyeBreakNow), to: &state, at: 12).isEmpty)
        let snapshot = state.displaySnapshot(at: start.adding(seconds: 20))
        #expect(snapshot.mode == .eyeBreak)
        #expect(snapshot.primaryAction == .completeEyeBreak)
        #expect(snapshot.countdown == "00:10")
        #expect(snapshot.progress == 0.5)
        #expect(state.snoozeAvailability(at: day, calendar: calendar) == .unavailable)
        #expect(send(.user(.snoozeEyeBreak), to: &state, at: 20).isEmpty)
        let logged = events(send(.user(snapshot.primaryAction), to: &state, at: 20))
        #expect(logged.count == 1)
        for action in [UserAction.completeEyeBreak, .skipEyeBreak, .snoozeEyeBreak] {
            #expect(send(.user(action), to: &state, at: 21).isEmpty)
        }
        #expect(state.pomodoro == focus)
        #expect(state.displaySnapshot(at: start.adding(seconds: 21)).mode == .focus)
    }

    @Test("Editing the regular interval reschedules once and preserves a requested snooze")
    func intervalChange() {
        var state = AppState.initial(now: start, preferences: AppPreferences(workHoursEnabled: false))
        var updated = state.preferences
        updated.eyeBreakIntervalSeconds = 600
        send(.user(.previewPreferences(updated)), to: &state, at: 60)
        send(.user(.commitPreferences(updated)), to: &state, at: 61)
        #expect(state.eyeBreak.nextDueAt == start.adding(seconds: 660))
        send(.user(.requestEyeBreakNow), to: &state, at: 70)
        #expect(state.snoozeAvailability(at: day, calendar: calendar) == .available)
        send(.user(.snoozeEyeBreak), to: &state, at: 72)
        updated.eyeBreakIntervalSeconds = 1200
        updated.snoozeSeconds = 600
        send(.user(.updatePreferences(updated)), to: &state, at: 73)
        let snapshot = state.displaySnapshot(at: start.adding(seconds: 222))
        #expect(snapshot.mode == .snoozed)
        #expect(snapshot.countdown == "02:30")
        #expect(snapshot.progress == 0.5)
    }

    @Test("One idle period counts once and resets the interval on return")
    func singleIdlePeriod() {
        var state = AppState.initial(now: start, preferences: AppPreferences(workHoursEnabled: false))
        let entered = send(.presence(.idleThresholdReached(idleSeconds: 180)), to: &state, at: 180)
        let repeated = send(.presence(.idleThresholdReached(idleSeconds: 185)), to: &state, at: 185)
        let away = send(.clock(.tick), to: &state, at: 1800)
        let returned = send(.presence(.userReturned(idleSeconds: 1900)), to: &state, at: 1900)
        let summary = DailySummaryBuilder.build(events: events(entered + repeated + away + returned), day: day, calendar: calendar)
        #expect(summary.inferredRests == 1)
        #expect(!state.presence.isInputIdle)
        #expect(state.eyeBreak.nextDueAt == start.adding(seconds: 3100))
    }

    @Test("Paused breaks do not suppress independent eye reminders")
    func pausedBreak() {
        var state = AppState.initial(now: start, preferences: AppPreferences(workHoursEnabled: false))
        state.pomodoro = PomodoroState(phase: .shortBreak, runState: .paused, remainingWhenPausedSeconds: 180)
        send(.clock(.tick), to: &state, at: 1200)
        #expect(state.eyeBreak.phase == .active)
        send(.user(.endPomodoroBreak), to: &state, at: 1201)
        #expect(state.presentation.activeOverlay == .eyeBreak)
    }

    @Test("Temporary suppression can be reversed without dismissing meeting mode")
    func resumeReminders() {
        var state = AppState.initial(now: start, preferences: AppPreferences(workHoursEnabled: false))
        send(.user(.muteRemindersForToday), to: &state, at: 0)
        #expect(state.displaySnapshot(at: start, wallDate: day, calendar: calendar).mode == .mutedToday)
        #expect(!state.suppression.hasPausedReminders(at: day.addingTimeInterval(86400), calendar: calendar))
        send(.user(.startPresentationMode(seconds: 600)), to: &state, at: 1)
        send(.user(.resumeReminders), to: &state, at: 2)
        #expect(state.suppression.mutedForDate == nil)
        #expect(state.displaySnapshot(at: start, wallDate: day.addingTimeInterval(3), calendar: calendar).mode == .meeting)
        send(.user(.endPresentationMode), to: &state, at: 5)
        #expect(state.eyeBreak.nextDueAt == start.adding(seconds: 1205))
        send(.user(.pauseReminders(seconds: 3600)), to: &state, at: 10)
        send(.user(.resumeReminders), to: &state, at: 20)
        #expect(state.suppression.pauseUntil == nil)
        #expect(state.eyeBreak.nextDueAt == start.adding(seconds: 1220))
    }

    @Test("A reminder merging into the next break does not send an advance notification")
    func mergedReminder() {
        let preferences = AppPreferences(eyeBreakIntervalSeconds: 1380, workHoursEnabled: false)
        var state = AppState.initial(now: start, preferences: preferences)
        send(.user(.startPomodoro), to: &state, at: 0)
        #expect(send(.clock(.tick), to: &state, at: 1360).isEmpty)
        send(.clock(.tick), to: &state, at: 1380)
        #expect(state.eyeBreak.phase == .deferredToPomodoroBreak)
    }

    @Test("A long break spanning several intervals counts once even if the last tick is delayed")
    func singleBreak() {
        let preferences = AppPreferences(eyeBreakIntervalSeconds: 300, workHoursEnabled: false)
        var state = AppState.initial(now: start, preferences: preferences)
        state.pomodoro = PomodoroState(
            phase: .longBreak, runState: .running, deadline: Deadline(startedAt: start, durationSeconds: 900)
        )
        let first = send(.clock(.tick), to: &state, at: 300)
        let last = send(.clock(.tick), to: &state, at: 901)
        let summary = DailySummaryBuilder.build(events: events(first + last), day: day, calendar: calendar)
        #expect(summary.inferredRests == 1)
        #expect(state.eyeBreak.phase == .scheduled)
        #expect(state.eyeBreak.nextDueAt == start.adding(seconds: 1201))
        #expect(state.pomodoro.runState == .idle)
    }

    @Test("A scheduled eye break disappears outside work hours while manual focus stays available")
    func outsideWorkHours() throws {
        let date = try #require(calendar.date(bySettingHour: 22, minute: 0, second: 0, of: day))
        var state = AppState.initial(now: start)
        let snapshot = state.displaySnapshot(at: start, wallDate: date, calendar: calendar)
        #expect(snapshot.mode == .outsideWorkHours)
        #expect(snapshot.countdown.isEmpty)
        send(.user(snapshot.primaryAction), to: &state, at: 0)
        #expect(state.displaySnapshot(at: start, wallDate: date, calendar: calendar).mode == .focus)
    }
}
