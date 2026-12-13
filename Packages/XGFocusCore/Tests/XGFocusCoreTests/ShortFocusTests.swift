import XGFocusCore
import Foundation
import Testing

@Suite("One-off short focus")
struct ShortFocusTests {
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

    @Test("A single round is capped at fifteen minutes and the next one uses normal settings", arguments: [10, 15, 25])
    func oneRound(minutes: Int) throws {
        let preferences = AppPreferences(eyeBreakEnabled: false, focusDurationSeconds: minutes * 60)
        var state = AppState.initial(now: start, preferences: preferences)
        let duration = min(minutes, 15) * 60
        #expect(state.canStartShortFocus)
        #expect(state.shortFocusDurationSeconds == duration)
        let started = events(send(.user(.startShortFocus), to: &state, at: 0))
        let id = try #require(state.pomodoro.currentSessionID)
        let payload = FocusPayload(durationSeconds: duration, sessionID: id)
        #expect(started.map(\.kind) == [.pomodoroStarted(payload)])
        #expect(started.first?.source == .user)
        #expect(state.pomodoro.deadline?.durationSeconds == duration)
        #expect(state.preferences == preferences)

        send(.user(.pausePomodoro), to: &state, at: duration / 2)
        #expect(state.pomodoro.remainingWhenPausedSeconds == duration / 2)
        send(.user(.resumePomodoro), to: &state, at: duration / 2 + 60)
        #expect(state.displaySnapshot(at: start.adding(seconds: duration / 2 + 60)).progress == 0.5)
        #expect(send(.clock(.tick), to: &state, at: duration + 59).isEmpty)
        let completed = events(send(.clock(.tick), to: &state, at: duration + 60))
        #expect(completed.first?.kind == .pomodoroFocusCompleted(payload))
        #expect(state.pomodoro.completedFocusCount == 1)
        #expect(state.pomodoro.phase == .shortBreak)
        let summary = DailySummaryBuilder.build(events: started + completed, day: day, calendar: calendar)
        #expect(summary.focusSessionsCompleted == 1)
        #expect(summary.focusMinutes == duration / 60)

        send(.user(.endPomodoroBreak), to: &state, at: duration + 61)
        send(.user(.startPomodoro), to: &state, at: duration + 62)
        #expect(state.pomodoro.deadline?.durationSeconds == minutes * 60)
        #expect(state.preferences == preferences)
    }

    @Test("The action leaves existing timers and active eye breaks untouched")
    func busy() {
        var state = AppState.initial(now: start)
        for action in [UserAction.startPomodoro, .pausePomodoro, .skipPomodoroPhase, .pausePomodoro] {
            send(.user(action), to: &state, at: 0)
            let existing = state
            #expect(!state.canStartShortFocus)
            #expect(send(.user(.startShortFocus), to: &state, at: 0).isEmpty)
            #expect(state == existing)
        }
        send(.user(.endPomodoroBreak), to: &state, at: 0)
        send(.user(.requestEyeBreakNow), to: &state, at: 1)
        let existing = state
        #expect(!state.canStartShortFocus)
        #expect(send(.user(.startShortFocus), to: &state, at: 2).isEmpty)
        #expect(state == existing)
    }

    @Test("Recovery preserves the short phase and skipping counts only elapsed time")
    func recoveredSkip() throws {
        var state = AppState.initial(now: start)
        send(.user(.startShortFocus), to: &state, at: 0)
        let id = try #require(state.pomodoro.currentSessionID)
        state = state.recovered(
            savedAt: start.adding(seconds: 120), now: start, wallDate: day,
            calendar: calendar, preferences: state.preferences
        )
        #expect(state.pomodoro.remainingWhenPausedSeconds == 780)
        #expect(state.pomodoro.phaseDurationSeconds == 900)
        let skipped = events(send(.user(.skipPomodoroPhase), to: &state, at: 10))
        #expect(skipped.first?.kind == .pomodoroFocusSkipped(.init(durationSeconds: 120, sessionID: id)))
        #expect(state.pomodoro.completedFocusCount == 0)
        #expect(state.preferences.focusDurationSeconds == 1_500)
    }
}
