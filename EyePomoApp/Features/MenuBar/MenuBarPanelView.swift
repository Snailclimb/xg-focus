import EyePomoCore
import SwiftUI

extension DisplaySnapshot {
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

    private var snapshot: DisplaySnapshot { coordinator.displaySnapshot }
    private var preferences: AppPreferences { coordinator.state.preferences }

    var body: some View {
        VStack(spacing: 14) {
            header
            timerCard
            actionGrid
            TodayStatsView(
                summary: coordinator.todaySummary,
                dailyGoal: preferences.dailyPomodoroGoal,
                language: coordinator.appSettings.language
            )
            footer
        }
        .padding(16)
        .frame(width: 320)
        .background(EyePomoTheme.panelBackground)
        .foregroundStyle(EyePomoTheme.primaryText)
        .id(coordinator.appSettings)
        .preferredColorScheme(Appearance.resolvedColorScheme(coordinator.appSettings.appearance))
    }

    private var header: some View {
        HStack {
            Text("EyePomo")
                .font(AppFont.font(15, weight: .semibold))
            Spacer()
            Circle()
                .fill(accentColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(snapshot.label(in: coordinator.appSettings.language))
                .font(AppFont.font(12, weight: .medium))
                .foregroundStyle(EyePomoTheme.secondaryText)
        }
    }

    private var timerCard: some View {
        VStack(spacing: 10) {
            if snapshot.countdown.isEmpty {
                Label(localized("准备开始", "Ready to focus"), systemImage: "timer")
                    .font(AppFont.font(16, weight: .medium))
                    .padding(.vertical, 8)
            } else {
                Text(snapshot.countdown)
                    .font(AppFont.font(48, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(EyePomoTheme.primaryText)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                timeTrack
                if snapshot.mode == .focus, let end = coordinator.estimatedFocusEnd {
                    focusTiming(end)
                }
            }

            if snapshot.primaryAction == .startPomodoro {
                focusActions
            } else {
                Button {
                    coordinator.send(snapshot.primaryAction)
                } label: {
                    Label(primaryButton.title, systemImage: primaryButton.icon)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryPanelButtonStyle(accent: accentColor))
            }
        }
        .padding(14)
        .background(EyePomoTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(EyePomoTheme.border, lineWidth: 1)
        )
    }

    private var timeTrack: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(EyePomoTheme.border)
                Capsule().fill(accentColor).frame(width: geometry.size.width * snapshot.progress)
                if snapshot.mode == .focus,
                   case let .duringFocus(seconds) = coordinator.focusEyeBreak,
                   let length = coordinator.state.pomodoro.phaseDurationSeconds, length > 0 {
                    let position = min(1, snapshot.progress + Double(seconds) / Double(length))
                    Circle().fill(EyePomoTheme.teal)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(EyePomoTheme.cardBackground, lineWidth: 1.5))
                        .offset(x: (geometry.size.width - 8) * position)
                }
            }
            .frame(height: 5)
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private func focusTiming(_ end: Date) -> some View {
        HStack(spacing: 4) {
            let clock = end.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
                .locale(Locale(identifier: "en_GB")))
            Text(localized("\(clock) 结束", "Ends \(clock)"))
            Spacer(minLength: 0)
            if let eye = coordinator.focusEyeBreak {
                Image(systemName: "eye").foregroundStyle(EyePomoTheme.teal)
                switch eye {
                case .combinedWithBreak:
                    Text(localized("眼休与番茄休息合并", "Combined break"))
                case let .duringFocus(seconds):
                    let time = AppState.format(seconds: seconds)
                    Text(localized("眼休倒计时 \(time)", "Break in \(time)"))
                }
            }
        }
        .font(AppFont.font(11, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(EyePomoTheme.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
    }

    private var focusActions: some View {
        let minutes = preferences.focusDurationSeconds / 60
        let other = localized("选择本轮专注时长", "Choose a duration for this session")
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    coordinator.send(.startPomodoro)
                } label: {
                    Label(localized("开始专注 · \(minutes) 分钟", "Focus for \(minutes) min"), systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryPanelButtonStyle(accent: EyePomoTheme.tomato))
                Menu {
                    Text(localized("仅本轮生效", "This session only"))
                    ForEach([10, 15, 25, 45].filter { $0 != minutes }, id: \.self) { duration in
                        Button(localized("专注 \(duration) 分钟", "Focus for \(duration) min")) {
                            coordinator.send(.startFocusOnce(minutes: duration))
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(AppFont.font(12, weight: .semibold))
                        .foregroundStyle(EyePomoTheme.primaryText)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 34, height: 34)
                .background(EyePomoTheme.tomato.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
                .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 7))
                .help(other)
                .accessibilityLabel(other)
            }
            if coordinator.alignedFocusSeconds != nil {
                Button {
                    coordinator.send(.focusUntilEyeBreak)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eye").foregroundStyle(EyePomoTheme.teal)
                        Text(localized("专注到下次眼休", "Focus until next eye break"))
                        Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(AppFont.font(12, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(EyePomoTheme.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                    .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help(localized("按上方倒计时专注一轮，完成后计入今日目标，常规时长不变。",
                                "Use the countdown above for one session. It counts toward today’s goal and leaves the default unchanged."))
            }
        }
    }

    private var actionGrid: some View {
        VStack(spacing: 8) {
            if snapshot.mode == .eyeBreak {
                HStack(spacing: 8) {
                    if coordinator.snoozeAvailability != .unavailable {
                        let canSnooze = coordinator.snoozeAvailability == .available
                        let minutes = preferences.snoozeSeconds / 60
                        secondaryButton(
                            canSnooze ? localized("稍后 \(minutes) 分钟", "Snooze \(minutes)m") : localized("稍后已达上限", "Snooze limit"),
                            icon: "clock.arrow.circlepath", action: .snoozeEyeBreak, disabled: !canSnooze
                        )
                    }
                    secondaryButton(localized("跳过眼休", "Skip eye break"), icon: "forward", action: .skipEyeBreak)
                }
            } else {
                HStack(spacing: 8) {
                    secondaryButton(localized("立即眼休", "Eye break now"), icon: "eye", action: .requestEyeBreakNow)
                    if coordinator.state.suppression.isPresentationModeActive(at: coordinator.wallDate) {
                        secondaryButton(localized("结束会议", "End meeting"), icon: "person.2", action: .endPresentationMode)
                    } else {
                        secondaryButton(localized("会议模式", "Meeting mode"), icon: "person.2", action: .startPresentationMode(seconds: preferences.presentationModeDurationSeconds))
                    }
                }
                if coordinator.state.pomodoro.phase == .focus {
                    HStack(spacing: 8) {
                        secondaryButton(localized("跳过专注", "Skip focus"), icon: "forward.end", action: .skipPomodoroPhase)
                            .help(localized("进入短休，不计入今日目标", "Start a short break without counting this session"))
                        secondaryButton(localized("重置番茄", "Reset timer"), icon: "arrow.counterclockwise", action: .resetPomodoro)
                    }
                } else if coordinator.state.pomodoro.isBreak && coordinator.state.pomodoro.runState == .paused {
                    secondaryButton(localized("结束休息", "End break"), icon: "forward.end", action: .endPomodoroBreak)
                }
                if coordinator.canResumeReminders {
                    secondaryButton(localized("恢复眼休提醒", "Resume eye reminders"), icon: "bell", action: .resumeReminders)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button(action: coordinator.showWeeklyReview) {
                Label(localized("7 天回顾", "7-day review"), systemImage: "chart.bar.xaxis")
                    .frame(maxWidth: .infinity)
            }
            Button(action: coordinator.showSettings) {
                Label(localized("设置", "Settings"), systemImage: "gearshape")
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(SecondaryPanelButtonStyle())
    }

    private func secondaryButton(_ title: String, icon: String, action: UserAction, disabled: Bool = false) -> some View {
        Button {
            coordinator.send(action)
        } label: {
            Label(title, systemImage: icon)
                .font(AppFont.font(12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(SecondaryPanelButtonStyle())
        .opacity(disabled ? 0.45 : 1)
        .disabled(disabled)
    }

    private var accentColor: Color {
        switch snapshot.accent {
        case .teal: EyePomoTheme.teal
        case .tomato: EyePomoTheme.tomato
        case .neutral: EyePomoTheme.secondaryText
        }
    }

    private var primaryButton: (title: String, icon: String) {
        let chinese = snapshot.primaryTitle
        switch snapshot.primaryAction {
        case .pausePomodoro: return (localized(chinese, "Pause"), "pause.fill")
        case .resumePomodoro: return (localized(chinese, "Resume"), "play.fill")
        case .endPomodoroBreak: return (localized(chinese, "End break"), "checkmark")
        case .completeEyeBreak: return (localized(chinese, "Finish eye break"), "checkmark")
        default: return (localized(chinese, "Start focus"), "play.fill")
        }
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        coordinator.appSettings.language == .english ? english : chinese
    }
}
