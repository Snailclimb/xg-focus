import XGFocusCore
import Foundation
import Testing
@testable import XGFocus

@Suite("Menu dial and review dates")
struct PanelPresentationTests {
    private let zero = AppInstant(milliseconds: 0)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("The idle dial previews the configured session without putting a false timer in the status bar")
    func ready() {
        let prefs = AppPreferences(eyeBreakEnabled: false, focusDurationSeconds: 35 * 60)
        let state = AppState.initial(now: zero, preferences: prefs)
        let panel = state.displaySnapshot(at: zero)
        #expect(panel.dialValue(focusSeconds: prefs.focusDurationSeconds) == "35:00")
        #expect(panel.countdown.isEmpty)
        #expect(!panel.showsSessionMenu)
        #expect(panel.primaryAction == .startPomodoro)
        #expect(panel.dialValue(focusSeconds: 120 * 60) == "120:00")
    }

    @Test("A moving hand and a fixed reminder marker share the actual one-off session length")
    func intentionalBreak() throws {
        var state = AppState.initial(now: zero, preferences: AppPreferences(workHoursEnabled: false))
        _ = AppReducer.reduce(state: &state, event: .user(.startFocusOnce(minutes: 45)),
                              now: zero, wallDate: day, calendar: .current)
        for elapsed in [0, 319, 1199] {
            let now = zero.adding(seconds: elapsed)
            let panel = state.displaySnapshot(at: now)
            let next = state.focusEyeBreak(at: now, wallDate: day.addingTimeInterval(Double(elapsed)), calendar: .current)
            let marker = try #require(panel.dialMarker(nextBreak: next, phaseSeconds: state.pomodoro.phaseDurationSeconds))
            #expect(abs(marker - 20.0 / 45.0) < 0.0001)
            #expect(panel.hasFocusControls && panel.showsSessionMenu)
            #expect(panel.dialMarker(nextBreak: .combinedWithBreak, phaseSeconds: 2700) == nil)
            #expect(panel.dialMarker(nextBreak: next, phaseSeconds: 0) == nil)
        }
    }

    @Test("An eye break hides the paused session menu and its reminder marker")
    func overlayPriority() {
        var state = AppState.initial(now: zero, preferences: AppPreferences(workHoursEnabled: false))
        state.pomodoro = .init(phase: .focus, runState: .paused, remainingWhenPausedSeconds: 800, phaseDurationSeconds: 1500)
        let paused = state.displaySnapshot(at: zero)
        #expect(paused.showsSessionMenu && paused.hasFocusControls)
        #expect(paused.dialValue(focusSeconds: 2100) == "13:20")
        _ = AppReducer.reduce(state: &state, event: .user(.requestEyeBreakNow), now: zero, wallDate: day, calendar: .current)
        let eye = state.displaySnapshot(at: zero)
        #expect(eye.mode == .eyeBreak)
        #expect(!eye.hasFocusControls && !eye.showsSessionMenu)
        #expect(eye.dialMarker(nextBreak: .duringFocus(inSeconds: 10), phaseSeconds: 1500) == nil)
    }

    @Test("A paused break allows ending the break without offering focus controls")
    func pausedBreak() {
        var state = AppState.initial(now: zero, preferences: AppPreferences())
        state.pomodoro = .init(phase: .shortBreak, runState: .paused, remainingWhenPausedSeconds: 45)
        let panel = state.displaySnapshot(at: zero)
        #expect(panel.showsSessionMenu && !panel.hasFocusControls)
        #expect(panel.primaryAction == .resumePomodoro)
    }

    @Test("Local date keys keep their weekday in both review languages")
    func reviewDates() {
        let saturday = ReviewDay("2026-12-12", english: true)
        #expect(saturday.weekday == "Sat")
        #expect(saturday.date == "Dec 12")
        #expect(ReviewDay("2026-12-12", english: false).weekday.contains("六"))
        #expect(ReviewDay("invalid", english: true).date == "invalid")
    }
}
