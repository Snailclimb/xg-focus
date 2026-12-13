import XGFocusCore
import Foundation
import Testing

@Suite("Focus timing and one-off sessions")
struct FocusTimingTests {
    private let zero = AppInstant(milliseconds: 0)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func fresh() -> AppState {
        .initial(now: zero, preferences: .init(workHoursEnabled: false))
    }

    @discardableResult
    private func send(_ event: AppEvent, to state: inout AppState, at seconds: Int) -> [AppEffect] {
        AppReducer.reduce(state: &state, event: event, now: zero.adding(seconds: seconds),
                          wallDate: day.addingTimeInterval(Double(seconds)), calendar: calendar)
    }

    @Test("Starting partway into an interval aligns both deadlines and generates just one break")
    func aligns() throws {
        var state = fresh()
        state.pomodoro.completedFocusCount = 3
        let prefs = state.preferences
        #expect(state.alignedFocusSeconds(at: zero, wallDate: day, calendar: calendar) == 1200)
        send(.user(.focusUntilEyeBreak), to: &state, at: 163)
        #expect(state.pomodoro.phaseDurationSeconds == 1037)
        #expect(state.pomodoro.deadline?.endsAt == state.eyeBreak.nextDueAt)
        #expect(state.focusEyeBreak(at: zero.adding(seconds: 163), wallDate: day, calendar: calendar) == .combinedWithBreak)
        #expect(send(.clock(.tick), to: &state, at: 1180).isEmpty)
        let id = try #require(state.pomodoro.currentSessionID)
        let effects = send(.clock(.tick), to: &state, at: 1200)
        let kinds = effects.compactMap { if case .appendEvent(let e) = $0 { e.kind } else { nil } }
        #expect(kinds == [
            .pomodoroFocusCompleted(.init(durationSeconds: 1037, sessionID: id)),
            .pomodoroBreakStarted(.init(phase: .longBreak, durationSeconds: 900, sessionID: id))
        ])
        #expect(state.presentation.activeOverlay == .longBreak)
        send(.clock(.tick), to: &state, at: 1220)
        #expect(state.eyeBreak.lastSatisfiedAt == zero.adding(seconds: 1220))
        send(.user(.endPomodoroBreak), to: &state, at: 1221)
        send(.user(.startPomodoro), to: &state, at: 1222)
        #expect(state.preferences == prefs)
        #expect(state.pomodoro.phaseDurationSeconds == prefs.focusDurationSeconds)
        #expect(state.focusEyeBreak(at: zero.adding(seconds: 1222), wallDate: day, calendar: calendar) == .duringFocus(inSeconds: 1198))
    }

    @Test("The option disappears when unsafe, redundant, suppressed or too short to count as a session")
    func guards() {
        let mutations: [(inout AppState) -> Void] = [
            { $0.preferences.eyeBreakEnabled = false },
            { $0.eyeBreak.nextDueAt = nil },
            { $0.eyeBreak.nextDueAt = zero.adding(seconds: 299) },
            { $0.eyeBreak.phase = .snoozed },
            { $0.eyeBreak.phase = .active },
            { $0.preferences.focusDurationSeconds = 22 * 60 },
            { $0.preferences.focusDurationSeconds = 15 * 60 },
            { $0.presence.isInputIdle = true },
            { $0.presence.isScreenAwake = false },
            { $0.suppression.pauseUntil = day.addingTimeInterval(3600) },
            { $0.suppression.presentationModeUntil = day.addingTimeInterval(30) },
            { $0.suppression.isFullscreenActive = true },
            { $0.pomodoro.runState = .paused },
            { $0.preferences.shortBreakDurationSeconds = 10 },
            { $0.preferences.workHoursEnabled = true; $0.preferences.workStartMinuteOfDay = 0; $0.preferences.workEndMinuteOfDay = 8 * 60 + 10 }
        ]
        for change in mutations {
            var state = fresh()
            change(&state)
            let before = state
            #expect(state.alignedFocusSeconds(at: zero, wallDate: day, calendar: calendar) == nil)
            #expect(send(.user(.focusUntilEyeBreak), to: &state, at: 0).isEmpty)
            #expect(state == before)
        }
    }

    @Test("The duration is frozen once chosen, even after pausing or moving the eye break")
    func pausesAndManualBreaks() {
        var state = fresh()
        send(.user(.focusUntilEyeBreak), to: &state, at: 10)
        send(.user(.pausePomodoro), to: &state, at: 20)
        #expect(state.focusEyeBreak(at: zero.adding(seconds: 20), wallDate: day, calendar: calendar) == nil)
        send(.user(.resumePomodoro), to: &state, at: 220)
        #expect(state.focusEyeBreak(at: zero.adding(seconds: 220), wallDate: day, calendar: calendar) == .duringFocus(inSeconds: 980))
        send(.user(.requestEyeBreakNow), to: &state, at: 230)
        send(.user(.completeEyeBreak), to: &state, at: 250)
        #expect(state.focusEyeBreak(at: zero.adding(seconds: 250), wallDate: day, calendar: calendar) == nil)
        #expect(state.pomodoro.phaseDurationSeconds == 1190)
        #expect(state.pomodoro.deadline?.endsAt == zero.adding(seconds: 1400))
    }

    @Test("One-off presets respect duration limits and protect active timers", arguments: [5, 10, 15, 45, 90])
    func presets(_ minutes: Int) {
        var state = fresh()
        for invalid in [Int.min, 4, 91, Int.max] {
            #expect(send(.user(.startFocusOnce(minutes: invalid)), to: &state, at: 0).isEmpty)
        }
        send(.user(.startFocusOnce(minutes: minutes)), to: &state, at: 0)
        let started = state
        #expect(send(.user(.startFocusOnce(minutes: 15)), to: &state, at: 1).isEmpty)
        #expect(state == started)
        #expect(state.pomodoro.phaseDurationSeconds == minutes * 60)
        #expect(state.preferences == fresh().preferences)
    }

    @Test("Seconds aggregate within a day and never spill over to another day")
    func aggregates() {
        let events = [0, 800, 86400].map { offset in
            EventEnvelope(occurredAt: day.addingTimeInterval(TimeInterval(offset)), timeZoneIdentifier: "UTC",
                          kind: .pomodoroFocusCompleted(.init(durationSeconds: 330, sessionID: UUID())), source: .system)
        }
        let week = WeeklyRhythm.build(events: events, endingAt: day.addingTimeInterval(86400), calendar: calendar)
        #expect(week.days.suffix(2).map(\.focusMinutes) == [11, 5])
        #expect(week.totals.focusMinutes == 16)
    }

    @Test("The focus shortcut starts, pauses and resumes without dismissing any break")
    func shortcut() {
        var state = fresh()
        func shortcut() -> UserAction? { state.displaySnapshot(at: zero).focusShortcut }
        #expect(shortcut() == .startPomodoro)
        send(.user(.startPomodoro), to: &state, at: 0)
        #expect(shortcut() == .pausePomodoro)
        send(.user(.pausePomodoro), to: &state, at: 1)
        #expect(shortcut() == .resumePomodoro)
        send(.user(.requestEyeBreakNow), to: &state, at: 2)
        #expect(shortcut() == nil)
        send(.user(.completeEyeBreak), to: &state, at: 3)
        #expect(shortcut() == .resumePomodoro)
        for phase in [PomodoroPhase.shortBreak, .longBreak] {
            for running in [TimerRunState.running, .paused] {
                state.pomodoro = PomodoroState(phase: phase, runState: running)
                #expect(shortcut() == nil)
            }
        }
    }
}

@Suite("Settings cycle preview")
struct CyclePreviewTests {
    @Test("The final long break replaces a short break, independent of the daily goal")
    func standard() throws {
        let preview = try #require(PomodoroCyclePreview(preferences: AppPreferences(dailyPomodoroGoal: 1)))
        #expect(preview.focusCount == 4)
        #expect(preview.shortBreakCount == 3)
        #expect(preview.totalSeconds == 130 * 60)
    }

    @Test("Adjusting the cycle immediately changes its total and break count")
    func custom() throws {
        var preferences = AppPreferences(focusDurationSeconds: 35 * 60, longBreakEvery: 2)
        let first = try #require(PomodoroCyclePreview(preferences: preferences))
        #expect(first.totalSeconds == 90 * 60)
        preferences.longBreakEvery = 3
        let next = try #require(PomodoroCyclePreview(preferences: preferences))
        #expect(next.shortBreakCount == 2)
        #expect(next.totalSeconds == 130 * 60)
        preferences.longBreakEvery = Int.max
        #expect(PomodoroCyclePreview(preferences: preferences) == nil)
    }
}
