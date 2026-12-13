import XGFocusCore
import SwiftUI

extension DisplaySnapshot {
    var hasFocusControls: Bool {
        mode == .focus || mode == .paused(.focus)
    }

    var showsSessionMenu: Bool {
        if case .paused = mode { return true }
        return mode == .focus
    }

    func dialValue(focusSeconds: Int) -> String {
        countdown.isEmpty ? AppState.format(seconds: focusSeconds) : countdown
    }

    func dialMarker(nextBreak: FocusEyeBreak?, phaseSeconds: Int?) -> Double? {
        guard mode == .focus, case let .duringFocus(seconds) = nextBreak,
              let duration = phaseSeconds, duration > 0 else { return nil }
        return min(1, progress + Double(seconds) / Double(duration))
    }

    func label(in language: SettingsLanguage) -> String {
        guard language == .english else { return stateLabel }
        switch mode {
        case .focus: return "Focusing"
        case .shortBreak: return "Short break"
        case .longBreak: return "Long break"
        case .paused(.shortBreak): return "Short break paused"
        case .paused(.longBreak): return "Long break paused"
        case .paused: return "Focus paused"
        case .eyeBreak: return "Rest your eyes"
        case .nextEyeBreak: return "Next eye break"
        case .snoozed: return "Eye break snoozed"
        case .disabled: return "Eye breaks off"
        case .meeting: return "Meeting mode"
        case .mutedToday: return "Muted for today"
        case .remindersPaused: return "Reminders paused"
        case .outsideWorkHours: return "Outside work hours"
        }
    }
}

struct MenuBarPanelView: View {
    @ObservedObject var coordinator: AppCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var snapshot: DisplaySnapshot { coordinator.displaySnapshot }
    private var preferences: AppPreferences { coordinator.state.preferences }
    private var language: SettingsLanguage { coordinator.appSettings.language }
    private var isFocus: Bool { snapshot.hasFocusControls }
    private var isReady: Bool { snapshot.countdown.isEmpty }
    private var meeting: Bool { coordinator.state.suppression.isPresentationModeActive(at: coordinator.wallDate) }
    private var warm: Bool { isReady || isFocus }
    private var tint: Color { warm ? XGFocusTheme.tomato : XGFocusTheme.teal }
    private var ink: Color { warm ? XGFocusTheme.tomatoInk : XGFocusTheme.tealInk }

    var body: some View {
        VStack(spacing: 0) {
            header
            timer
                .padding(.vertical, 10)
            controls
            TodayStatsView(
                summary: coordinator.todaySummary,
                dailyGoal: preferences.dailyPomodoroGoal,
                language: language,
                showReview: coordinator.showWeeklyReview
            )
            .padding(.top, 16)
        }
        .padding(.horizontal, 17)
        .padding(.top, 11)
        .padding(.bottom, 17)
        .frame(width: 320)
        .background(
            LinearGradient(colors: [tint.opacity(0.045), .clear], startPoint: .top, endPoint: .center)
        )
        .background(XGFocusTheme.panelBackground)
        .foregroundStyle(XGFocusTheme.primaryText)
        .id(coordinator.appSettings)
        .preferredColorScheme(Appearance.resolvedColorScheme(coordinator.appSettings.appearance))
    }

    private var header: some View {
        HStack(spacing: 6) {
            FocusMark()
                .frame(width: 26, height: 19.5)
                .accessibilityHidden(true)
            Text("XG Focus")
                .font(AppFont.font(15, weight: .bold, design: .rounded))
            Spacer(minLength: 2)
            if isFocus, let eye = coordinator.focusEyeBreak {
                eyeTiming(eye)
            } else if coordinator.canResumeReminders, snapshot.mode != .eyeBreak {
                Button { coordinator.send(.resumeReminders) } label: {
                    Label(localized("恢复提醒", "Resume alerts"), systemImage: "bell")
                        .font(AppFont.font(11, weight: .semibold))
                        .foregroundStyle(XGFocusTheme.tealInk)
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                }
                .buttonStyle(QuietButtonStyle(tint: XGFocusTheme.teal))
            }
            Button(action: coordinator.showSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(XGFocusTheme.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(QuietButtonStyle())
            .help(localized("设置", "Settings"))
            .accessibilityLabel(localized("设置", "Settings"))
            .keyboardShortcut(",", modifiers: .command)
        }
    }

    private func eyeTiming(_ eye: FocusEyeBreak) -> some View {
        let title: String = switch eye {
        case .combinedWithBreak: localized("结束后一起休息", "Combined break")
        case let .duringFocus(seconds):
            localized("眼休 \(AppState.format(seconds: seconds))", "Break in \(AppState.format(seconds: seconds))")
        }
        return Label(title, systemImage: "eye")
            .font(AppFont.font(11, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .foregroundStyle(XGFocusTheme.tealInk)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(XGFocusTheme.teal.opacity(0.11), in: Capsule())
            .help(eye == .combinedWithBreak
                  ? localized("这轮结束时一起休息", "Your eye break will coincide with the end of this session")
                  : localized("表盘上的实心圆点是下次眼休", "The solid dot on the dial shows the next eye break"))
    }

    private var timer: some View {
        let value = snapshot.dialValue(focusSeconds: preferences.focusDurationSeconds)
        let status = isReady ? localized("专注时长", "Focus duration") : snapshot.label(in: language)
        let detail = timerDetail
        return ZStack(alignment: .top) {
            TimerDial(progress: snapshot.progress, marker: eyeMarker, tint: tint)
                .frame(width: 218, height: 181)
            VStack(spacing: 4) {
                Label(status, systemImage: timerSymbol)
                    .font(AppFont.font(12, weight: .semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .frame(width: 152)
                Text(value)
                    .font(AppFont.font(47, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .tracking(-1)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: value)
                    .lineLimit(1)
                    .minimumScaleFactor(0.64)
                    .frame(width: 171)
                Text(detail)
                    .font(AppFont.font(12, weight: .medium))
                    .foregroundStyle(XGFocusTheme.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
                    .frame(width: 150)
            }
            .frame(height: 112)
            .padding(.top, 52)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status)
        .accessibilityValue(Text("\(value), \(detail)"))
    }

    private var timerSymbol: String {
        if isReady { return "timer" }
        switch snapshot.mode {
        case .paused: return "pause.fill"
        case .shortBreak, .longBreak: return "cup.and.saucer.fill"
        case .eyeBreak, .nextEyeBreak: return "eye"
        case .snoozed: return "clock.arrow.circlepath"
        default: return "timer"
        }
    }

    private var timerDetail: String {
        let now = coordinator.currentInstant
        let state = coordinator.state
        switch snapshot.mode {
        case .focus:
            guard let end = coordinator.estimatedFocusEnd else { return "" }
            return localized("\(clock(end)) 结束", "Ends at \(clock(end))")
        case .nextEyeBreak, .snoozed:
            let time = clock(coordinator.wallDate.addingTimeInterval(Double(state.eyeBreak.remainingSeconds(at: now))))
            return localized("\(time) 提醒", "At \(time)")
        case .eyeBreak: return localized("看向远处", "Look into the distance")
        case .shortBreak, .longBreak:
            let time = clock(coordinator.wallDate.addingTimeInterval(Double(state.pomodoro.remainingSeconds(at: now))))
            return localized("\(time) 结束", "Ends at \(time)")
        case .paused:
            let percent = Int(snapshot.progress * 100)
            return localized("已进行 \(percent)%", "\(percent)% elapsed")
        case .meeting:
            if let end = state.suppression.presentationModeUntil {
                return localized("会议至 \(clock(end))", "Meeting until \(clock(end))")
            }
        case .remindersPaused:
            if let end = state.suppression.pauseUntil {
                return localized("\(clock(end)) 恢复提醒", "Alerts at \(clock(end))")
            }
        default: break
        }
        return snapshot.label(in: language)
    }

    private func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "en_GB")))
    }

    private var eyeMarker: Double? {
        snapshot.dialMarker(nextBreak: coordinator.focusEyeBreak, phaseSeconds: coordinator.state.pomodoro.phaseDurationSeconds)
    }

    private var controls: some View {
        VStack(spacing: 9) {
            primaryButton
            if coordinator.alignedFocusSeconds != nil {
                Button { coordinator.send(.focusUntilEyeBreak) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eye")
                        Text(localized("专注到下次眼休", "Focus until next eye break"))
                        Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(AppFont.font(12, weight: .semibold))
                    .foregroundStyle(XGFocusTheme.tealInk)
                    .frame(maxWidth: .infinity, minHeight: 31)
                }
                .buttonStyle(QuietButtonStyle(tint: XGFocusTheme.teal))
                .help(localized("按眼休倒计时专注一轮，完成后计入今日目标。", "Use the eye break countdown for this session. It counts toward today’s goal."))
            }
            HStack(spacing: 8) {
                if snapshot.mode == .eyeBreak {
                    if coordinator.snoozeAvailability != .unavailable {
                        let canSnooze = coordinator.snoozeAvailability == .available
                        let minutes = preferences.snoozeSeconds / 60
                        secondaryButton(
                            canSnooze ? localized("稍后 \(minutes) 分钟", "Snooze \(minutes)m") : localized("稍后已达上限", "Snooze limit"),
                            icon: "clock.arrow.circlepath", action: .snoozeEyeBreak, disabled: !canSnooze
                        )
                    }
                    secondaryButton(localized("跳过眼休", "Skip eye break"), icon: "forward", action: .skipEyeBreak)
                } else {
                    secondaryButton(localized("立即眼休", "Eye break now"), icon: "eye", action: .requestEyeBreakNow)
                    secondaryButton(meeting ? localized("结束会议", "End meeting") : localized("会议模式", "Meeting mode"),
                                    icon: meeting ? "person.2.fill" : "person.2",
                                    action: meeting ? .endPresentationMode : .startPresentationMode(seconds: preferences.presentationModeDurationSeconds),
                                    selected: meeting)
                }
            }
        }
    }

    private var primaryButton: some View {
        let start = snapshot.primaryAction == .startPomodoro
        let menuTitle = start ? localized("选择本轮专注时长", "Choose a duration for this session") : localized("本轮操作", "Session actions")
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return HStack(spacing: 0) {
            Button { coordinator.send(snapshot.primaryAction) } label: {
                Label(actionLabel.title, systemImage: actionLabel.icon)
                    .font(AppFont.font(14, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 39)
                    .contentShape(Rectangle())
            }
            .buttonStyle(QuietButtonStyle(tint: XGFocusTheme.onAccent, rest: 0))
            if start || snapshot.showsSessionMenu {
                Rectangle().fill(XGFocusTheme.onAccent.opacity(0.30)).frame(width: 1, height: 19)
                Menu {
                    if start {
                        Text(localized("仅本轮生效", "This session only"))
                        ForEach([10, 15, 25, 45].filter { $0 != preferences.focusDurationSeconds / 60 }, id: \.self) { duration in
                            Button(localized("专注 \(duration) 分钟", "Focus for \(duration) min")) {
                                coordinator.send(.startFocusOnce(minutes: duration))
                            }
                        }
                    } else if isFocus {
                        Button { coordinator.send(.skipPomodoroPhase) } label: {
                            Label(localized("跳过专注，开始短休", "Skip focus and take a short break"), systemImage: "forward.end")
                        }
                        Divider()
                        Button(role: .destructive) { coordinator.send(.resetPomodoro) } label: {
                            Label(localized("重置番茄", "Reset timer"), systemImage: "arrow.counterclockwise")
                        }
                    } else {
                        Button(localized("结束休息", "End break")) { coordinator.send(.endPomodoroBreak) }
                    }
                } label: {
                    Image(systemName: start ? "chevron.down" : "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(XGFocusTheme.onAccent)
                        .frame(width: 42, height: 39)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(QuietButtonStyle(tint: XGFocusTheme.onAccent, rest: 0))
                .menuIndicator(.hidden)
                .frame(width: 42, height: 39)
                .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 8))
                .help(menuTitle)
                .accessibilityLabel(menuTitle)
            }
        }
        .foregroundStyle(XGFocusTheme.onAccent)
        .background(start || isFocus ? XGFocusTheme.tomatoInk : XGFocusTheme.tealInk, in: shape)
    }

    private var actionLabel: (title: String, icon: String) {
        switch snapshot.primaryAction {
        case .pausePomodoro: return (localized("暂停专注", "Pause focus"), "pause.fill")
        case .resumePomodoro: return (localized("继续", "Resume"), "play.fill")
        case .endPomodoroBreak: return (localized("结束休息", "End break"), "checkmark")
        case .completeEyeBreak: return (localized("完成眼休", "Finish eye break"), "checkmark")
        default:
            let minutes = preferences.focusDurationSeconds / 60
            return (isReady ? localized("开始专注", "Start focus") :
                        localized("开始专注 · \(minutes) 分钟", "Focus for \(minutes) min"), "play.fill")
        }
    }

    private func secondaryButton(_ title: String, icon: String, action: UserAction, disabled: Bool = false, selected: Bool = false) -> some View {
        Button { coordinator.send(action) } label: {
            Label(title, systemImage: icon)
                .font(AppFont.font(12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .foregroundStyle(selected ? XGFocusTheme.tealInk : XGFocusTheme.primaryText)
                .frame(maxWidth: .infinity, minHeight: 33)
        }
        .buttonStyle(QuietButtonStyle(tint: selected ? XGFocusTheme.teal : XGFocusTheme.primaryText,
                                      rest: selected ? 0.14 : 0.055))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .opacity(disabled ? 0.5 : 1)
        .disabled(disabled)
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        language == .english ? english : chinese
    }
}

/// The 256 × 192 mark from assets/brand/xg-focus.svg, tinted with the user's palette.
private struct FocusMark: View {
    var body: some View {
        let eye = XGFocusTheme.tealInk
        let marker = XGFocusTheme.teal
        let timer = XGFocusTheme.tomato
        Canvas { context, size in
            context.scaleBy(x: size.width / 256, y: size.height / 192)
            var outline = Path()
            outline.move(to: CGPoint(x: 152.3, y: 23.89))
            outline.addCurve(to: CGPoint(x: 128, y: 21),
                             control1: CGPoint(x: 144.48, y: 21.99), control2: CGPoint(x: 136.37, y: 21))
            outline.addCurve(to: CGPoint(x: 18, y: 96),
                             control1: CGPoint(x: 82, y: 21), control2: CGPoint(x: 44, y: 51))
            outline.addCurve(to: CGPoint(x: 128, y: 171),
                             control1: CGPoint(x: 44, y: 141), control2: CGPoint(x: 82, y: 171))
            outline.addCurve(to: CGPoint(x: 238, y: 96),
                             control1: CGPoint(x: 174, y: 171), control2: CGPoint(x: 212, y: 141))
            outline.addCurve(to: CGPoint(x: 210.68, y: 59.13),
                             control1: CGPoint(x: 229.99, y: 82.14), control2: CGPoint(x: 220.85, y: 69.7))
            context.stroke(outline, with: .color(eye),
                           style: StrokeStyle(lineWidth: 25, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: 172.35, y: 25.25, width: 25.5, height: 25.5)), with: .color(marker))
            context.fill(Path(ellipseIn: CGRect(x: 83, y: 51, width: 90, height: 90)), with: .color(timer))
            var hand = Path()
            hand.move(to: CGPoint(x: 128, y: 96))
            hand.addLine(to: CGPoint(x: 148, y: 75.69))
            context.stroke(hand, with: .color(.white), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: 117.5, y: 85.5, width: 21, height: 21)), with: .color(.white))
        }
    }
}
