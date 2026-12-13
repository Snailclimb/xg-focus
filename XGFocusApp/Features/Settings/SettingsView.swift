import XGFocusCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @State private var selectedTab: SettingsTab = .eye
    @State private var isRefreshingJournal = false
    // Key results by the source and the selected period. A late response from a
    // previous month or data folder must never appear under the new title.
    private struct DataSource: Equatable {
        let directory: String
        let timeZone: TimeZone
        let today: DailySummary
    }
    private struct Period: Equatable {
        let source: DataSource
        let scope: DataScope
        let year: Int
        let month: Int
    }
    @State private var trend: (DataSource, [DailySummary])?
    @State private var dataScope: DataScope = .today
    @State private var selectedYear: Int = Calendar.current.component(.year, from: Date())
    @State private var selectedMonth: Int = Calendar.current.component(.month, from: Date())
    @State private var loadedPeriod: (Period, [String: DailySummary])?

    private var source: DataSource {
        DataSource(directory: coordinator.dataDirectoryPath, timeZone: .current, today: coordinator.todaySummary)
    }
    private var period: Period {
        Period(source: source, scope: dataScope, year: selectedYear, month: selectedMonth)
    }
    private var trendSummaries: [DailySummary] { trend?.0 == source ? trend?.1 ?? [] : [] }
    private var scopeSummaries: [String: DailySummary] { loadedPeriod?.0 == period ? loadedPeriod?.1 ?? [:] : [:] }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var hoveredTab: SettingsTab?

    var body: some View {
        VStack(spacing: 0) {
            Text(localized("XG Focus 设置", "XG Focus Settings"))
                .font(AppFont.font(14, weight: .semibold))
                .padding(.horizontal, 84) // Leave room for the window controls.
                .frame(height: 40)
            tabToolbar
            Divider()
            ScrollView {
                selectedContent
                    .padding(.horizontal, AppDensityProfile.metrics.contentPadding)
                    .padding(.top, 16)
                    .padding(.bottom, 24)
            }
            .id(selectedTab) // Open each pane at its first group.
        }
        .id(coordinator.appSettings)
        .frame(minWidth: 620, minHeight: 560)
        .background(XGFocusTheme.settingsBackground.ignoresSafeArea())
        .font(AppFont.font(13))
        .foregroundStyle(SettingsStyle.primaryText)
        .preferredColorScheme(Appearance.resolvedColorScheme(coordinator.appSettings.appearance))
    }

    private var tabToolbar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                let selected = selectedTab == tab
                let label = tab.title(language: coordinator.appSettings.language)
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(AppFont.font(18, weight: .medium))
                            .frame(height: 22)
                            .accessibilityHidden(true)
                        Text(label)
                            .font(AppFont.font(12, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundStyle(selected ? XGFocusTheme.tealInk : SettingsStyle.mutedText)
                    .background(selected ? SettingsStyle.selectionFill
                                : hoveredTab == tab ? SettingsStyle.subtleFill : Color.clear, in: shape)
                    .contentShape(Rectangle())
                    .contentShape(.focusEffect, shape)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character(String(tab.rawValue))), modifiers: .command)
                .help("\(label)  ⌘\(tab.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .onHover { inside in
                    if inside { hoveredTab = tab }
                    else if hoveredTab == tab { hoveredTab = nil }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .eye:
            eyeTab
        case .audio:
            audioTab
        case .pomodoro:
            pomodoroTab
        case .time:
            timeTab
        case .data:
            dataTab
        case .interface:
            interfaceTab
        }
    }

    private var eyeTab: some View {
        VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
            SettingGroup(localized("眼休节奏", "Break schedule")) {
                switchRow(localized("眼休提醒", "Eye break reminders"),
                          sub: localized("定时提醒你移开视线，看看远处", "A gentle reminder to look away from the screen"),
                          isOn: boolBinding(\.eyeBreakEnabled))
                SettingRow(localized("提醒间隔", "Remind me every")) {
                    SettingStepper(value: minutesBinding(\.eyeBreakIntervalSeconds), range: 5...90, unit: localized("分钟", "min"))
                }
                SettingRow(localized("眼休时长", "Break duration")) {
                    SettingStepper(value: secondsBinding(\.eyeBreakDurationSeconds), range: 10...120, unit: localized("秒", "sec"))
                }
                SettingRow(localized("稍后提醒", "Snooze for"), last: true) {
                    SettingStepper(value: minutesBinding(\.snoozeSeconds), range: 1...30, unit: localized("分钟", "min"))
                }
            }

            SettingGroup(localized("提醒方式", "How to remind me")) {
                switchRow(localized("提前提醒", "Advance notice"),
                          sub: localized("在眼休开始前留出收尾时间", "Get a heads-up before each eye break"),
                          isOn: boolBinding(\.preReminderEnabled))
                SettingRow(localized("提前时间", "Notify me before a break")) {
                    SettingStepper(value: secondsBinding(\.preReminderLeadSeconds), range: 10...30, unit: localized("秒", "sec"))
                }
                switchRow(localized("全屏遮罩", "Full-screen overlay"),
                          sub: localized("眼休时显示倒计时和操作按钮", "Show a countdown and controls during breaks"),
                          isOn: boolBinding(\.eyeBreakOverlayEnabled))
                switchRow(localized("系统通知", "System notifications"),
                          sub: localized("同时通过 macOS 通知提醒", "Also send a macOS notification"),
                          isOn: notificationsBinding, last: true)
            }

            SettingGroup(localized("屏幕滤镜", "Screen filter")) {
                switchRow(localized("暖色滤镜", "Warm tint"),
                          sub: localized("为屏幕叠加暖色，不影响鼠标操作", "Add a warm tint without blocking clicks"),
                          isOn: eyeCareFilterEnabledBinding)
                SettingRow(localized("滤镜强度", "Filter strength"), last: true) {
                    OpacityControl(value: eyeCareFilterStrengthBinding, range: 0.05...0.50)
                }
            }

            SettingGroup(localized("低打扰策略", "Quiet rules")) {
                switchRow(localized("跟随系统专注", "Follow system Focus"),
                          sub: localized("通过 macOS 通知播放提示音，遵守系统专注与静音设置", "Play sounds through macOS notifications to respect Focus and mute settings"),
                          isOn: boolBinding(\.respectSystemFocus))
                switchRow(localized("全屏时先延后", "Snooze in full screen"),
                          sub: localized("检测到全屏空间时，不立刻打断，先自动延后眼休", "In full-screen spaces, XG Focus snoozes first instead of interrupting immediately"),
                          isOn: boolBinding(\.reduceFullscreenInterruptions))
                SettingRow(localized("延后上限", "Snooze limit"), sub: localized("全屏自动延后和手动“稍后”共用这个上限", "Full-screen auto-snooze and manual Snooze share this per-cycle limit")) {
                    SettingStepper(value: intBinding(\.maxSnoozesPerEyeBreak), range: 0...5, unit: localized("次", "times"))
                }
                SettingRow(localized("会议模式时长", "Meeting mode duration"), sub: localized("从菜单栏开启，暂时停止眼休提醒和提示音，到时自动恢复", "Turn it on from the menu bar to pause reminders and sounds"), last: true) {
                    SettingStepper(value: minutesBinding(\.presentationModeDurationSeconds), range: 15...180, unit: localized("分钟", "min"))
                }
            }

            Text(localized("试试 20-20-20 法则。每工作 20 分钟，看向至少 6 米外，持续 20 秒。", "Try the 20-20-20 rule. Every 20 minutes, look at something at least 20 feet away for 20 seconds."))
                .font(AppFont.font(11))
                .lineSpacing(3)
                .foregroundStyle(SettingsStyle.tertiaryText)
                .padding(.leading, 4)
        }
    }

    private var audioTab: some View {
        VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
            SettingGroup(localized("播放控制", "Playback")) {
                switchRow(localized("播放提示音", "Play sounds"),
                          sub: soundExplanation,
                          isOn: boolBinding(\.soundEnabled))
                SettingRow(localized("音量", "Volume"), last: true) {
                    OpacityControl(value: doubleBinding(\.soundVolume), range: 0.1...1.0)
                }
            }

            SettingGroup(localized("提示音", "Sound cues")) {
                SettingRow(localized("眼休开始", "Eye break start"), sub: localized("到点看远方时播放", "Played when it is time to look away")) {
                    soundPicker(
                        keyPath: \.eyeBreakStartSoundName,
                        names: AppSoundCatalog.breakStartNames,
                        normalize: AppSoundCatalog.normalizedBreakStartName
                    )
                }
                SettingRow(localized("专注开始", "Focus start"), sub: localized("点击开始专注后播放", "Played after starting a focus session")) {
                    soundPicker(
                        keyPath: \.focusStartSoundName,
                        names: AppSoundCatalog.focusStartNames,
                        normalize: AppSoundCatalog.normalizedFocusStartName
                    )
                }
                SettingRow(localized("专注完成", "Focus complete"), sub: localized("专注结束并进入休息时播放", "Played when focus ends and a break begins")) {
                    soundPicker(
                        keyPath: \.focusCompleteSoundName,
                        names: AppSoundCatalog.focusCompleteNames,
                        normalize: AppSoundCatalog.normalizedFocusCompleteName
                    )
                }
                SettingRow(localized("休息完成", "Break complete"), sub: localized("短休或长休结束时播放", "Played when a short or long break ends"), last: true) {
                    soundPicker(
                        keyPath: \.breakCompleteSoundName,
                        names: AppSoundCatalog.breakCompleteNames,
                        normalize: AppSoundCatalog.normalizedBreakCompleteName
                    )
                }
            }

            Text(localized("会议模式、全屏延后、非工作时段或系统专注可能会静音。", "Meetings, full-screen apps, off-hours and Focus can mute sounds."))
                .font(AppFont.font(11))
                .lineSpacing(3)
                .foregroundStyle(SettingsStyle.tertiaryText)
                .padding(.leading, 4)
        }
    }

    private var soundExplanation: String {
        let preferences = coordinator.state.preferences
        if preferences.soundEnabled && preferences.respectSystemFocus && !preferences.notificationsEnabled {
            return localized("已开启「跟随系统专注」。请在「护眼」中开启系统通知，提示音才能播放。",
                             "To hear sounds with Follow system Focus on, enable System notifications in Eye Breaks.")
        }
        return localized("在眼休、专注和休息时播放短提示音", "Short cues for eye breaks, focus sessions and rests")
    }

    private var pomodoroTab: some View {
        VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
            if let cycle = PomodoroCyclePreview(preferences: coordinator.state.preferences) {
                cyclePreview(cycle)
            }
            SettingGroup(localized("时长", "Durations")) {
                SettingRow(localized("专注时长", "Focus duration")) {
                    SettingStepper(value: minutesBinding(\.focusDurationSeconds), range: AppState.focusMinuteRange, unit: localized("分钟", "min"))
                }
                SettingRow(localized("短休息", "Short break")) {
                    SettingStepper(value: minutesBinding(\.shortBreakDurationSeconds), range: 1...30, unit: localized("分钟", "min"))
                }
                SettingRow(localized("长休息", "Long break"), last: true) {
                    SettingStepper(value: minutesBinding(\.longBreakDurationSeconds), range: 5...45, unit: localized("分钟", "min"))
                }
            }

            SettingGroup(localized("节奏", "Rhythm")) {
                SettingRow(localized("长休息间隔", "Long break interval"), sub: localized("完成多少个番茄后进入长休息", "Focus sessions before each long break")) {
                    SettingStepper(value: intBinding(\.longBreakEvery), range: 2...8, unit: localized("个", ""))
                }
                SettingRow(localized("每日目标", "Daily goal"), sub: localized("每天计划完成的番茄数", "Focus sessions to complete each day"), last: true) {
                    SettingStepper(value: intBinding(\.dailyPomodoroGoal), range: 1...24, unit: localized("个", ""))
                }
            }
        }
    }

    private func cyclePreview(_ cycle: PomodoroCyclePreview) -> some View {
        let english = coordinator.appSettings.language == .english
        let hours = cycle.totalSeconds / 3600
        let minutes = cycle.totalSeconds / 60 % 60
        let total = [
            hours > 0 ? localized("\(hours) 小时", "\(hours) h") : nil,
            minutes > 0 ? localized("\(minutes) 分钟", "\(minutes) min") : nil
        ].compactMap { $0 }.joined(separator: " ")
        let gap: CGFloat = 3
        let shape = RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(localized("一组番茄，含最后一次长休", "One cycle including the long break"))
                    .font(AppFont.font(13, weight: .medium))
                Spacer()
                Text(total)
                    .font(AppFont.font(16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                let available = max(0, proxy.size.width - gap * CGFloat(cycle.focusCount * 2 - 1))
                let unit = available / CGFloat(cycle.totalSeconds)
                HStack(spacing: gap) {
                    ForEach(0..<cycle.focusCount, id: \.self) { index in
                        let last = index == cycle.focusCount - 1
                        RoundedRectangle(cornerRadius: 3)
                            .fill(XGFocusTheme.tomato)
                            .frame(width: unit * CGFloat(cycle.focusSeconds))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(last ? XGFocusTheme.tealInk : XGFocusTheme.teal)
                            .frame(width: unit * CGFloat(last ? cycle.longBreakSeconds : cycle.shortBreakSeconds))
                    }
                }
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: cycle)
            HStack(spacing: 14) {
                Label(english ? "Focus \(cycle.focusSeconds / 60)m × \(cycle.focusCount)" : "专注 \(cycle.focusSeconds / 60) 分钟 × \(cycle.focusCount)", systemImage: "timer")
                    .foregroundStyle(XGFocusTheme.tomatoInk)
                Label(english ? "Short \(cycle.shortBreakSeconds / 60)m × \(cycle.shortBreakCount)" : "短休 \(cycle.shortBreakSeconds / 60) 分钟 × \(cycle.shortBreakCount)", systemImage: "cup.and.saucer")
                    .foregroundStyle(XGFocusTheme.tealInk)
                Label(english ? "Long \(cycle.longBreakSeconds / 60)m" : "长休 \(cycle.longBreakSeconds / 60) 分钟", systemImage: "cup.and.saucer.fill")
                    .foregroundStyle(XGFocusTheme.tealInk)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .font(AppFont.font(12, weight: .medium))
        }
        .padding(16)
        .background(XGFocusTheme.cardBackground, in: shape)
        .overlay(shape.strokeBorder(SettingsStyle.hairline, lineWidth: 0.75))
        .accessibilityElement(children: .combine)
    }

    private var timeTab: some View {
        VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
            SettingGroup(localized("系统集成", "System integration")) {
                switchRow(localized("登录时启动", "Launch at login"),
                          sub: localized("登录 macOS 后自动打开 XG Focus", "Start XG Focus automatically after macOS login"),
                          isOn: launchAtLoginBinding)
                switchRow(localized("系统通知", "System notifications"),
                          sub: localized("允许休息提醒出现在通知中心", "Allow rest reminders in Notification Center"),
                          isOn: notificationsBinding, last: true)
            }

            SettingGroup(localized("工作时段", "Work hours")) {
                switchRow(localized("启用工作时段限制", "Limit to work hours"),
                          sub: localized("非工作时段不自动触发眼休提醒", "Do not trigger eye-break reminders outside work hours"),
                          isOn: boolBinding(\.workHoursEnabled))
                SettingRow(localized("开始时间", "Start time")) {
                    SettingStepper(value: hourBinding(\.workStartMinuteOfDay), range: 0...23, unit: localized("点", ":00"))
                }
                SettingRow(localized("结束时间", "End time")) {
                    SettingStepper(value: hourBinding(\.workEndMinuteOfDay), range: 1...24, unit: localized("点", ":00"))
                }
                SettingRow(localized("空闲推测休息", "Infer idle rests"), sub: localized("超过阈值后重置眼休倒计时", "Reset the eye-break countdown after the idle threshold"), last: true) {
                    SettingStepper(value: minutesBinding(\.idleThresholdSeconds), range: 1...20, unit: localized("分钟", "min"))
                }
            }
        }
    }

    private var dataTab: some View {
        VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
            statusBanner
            dataScopeToolbar
            countCardsRow
            durationCardsRow
            breakChartPanel
            trendPanel
            if dataScope == .year {
                yearHeatmapPanel
            }
            dataManagementGroup
            if let error = coordinator.dataError {
                Label(localized("无法更新本地记录。", "Could not update local records. ") + error, systemImage: "exclamationmark.triangle")
                    .font(AppFont.font(12))
                    .foregroundStyle(SettingsStyle.warningRed)
            }
            footerRow
        }
        .task(id: source) { [source] in
            let days = await coordinator.loadRecentSummaries(dayCount: 7)
            if !Task.isCancelled { trend = (source, days) }
        }
        .task(id: period) { [period] in
            let summaries: [String: DailySummary]
            switch period.scope {
            case .today: return
            case .month:
                summaries = await coordinator.loadSummaries(forMonth: period.month, ofYear: period.year)
            case .year:
                summaries = await coordinator.loadSummaries(forYear: period.year)
            }
            if !Task.isCancelled { loadedPeriod = (period, summaries) }
        }
    }

    private var interfaceTab: some View {
        VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
            let preferences = coordinator.state.preferences
            HStack(spacing: 12) {
                timerPreview(localized("专注预览", "Focus preview"), symbol: "timer",
                             seconds: preferences.focusDurationSeconds, focus: true)
                timerPreview(localized("眼休预览", "Break preview"), symbol: "eye",
                             seconds: preferences.eyeBreakDurationSeconds, focus: false)
            }
            interfaceGroup
        }
    }

    private func timerPreview(_ title: String, symbol: String, seconds: Int, focus: Bool) -> some View {
        let accent = focus ? XGFocusTheme.tomato : XGFocusTheme.teal
        let shape = RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: symbol)
                    .font(AppFont.font(12, weight: .semibold))
                    .foregroundStyle(focus ? XGFocusTheme.tomatoInk : XGFocusTheme.tealInk)
                Text(AppState.format(seconds: seconds))
                    .monospacedDigit()
                    .font(AppFont.font(27, weight: .semibold, design: .rounded))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            Spacer(minLength: 0)
            TimerDial(progress: 0.64, marker: focus ? 0.86 : nil, tint: accent)
                .frame(width: 218, height: 181)
                .scaleEffect(0.43)
                .frame(width: 94, height: 78)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 18)
        .background(accent.opacity(0.06), in: shape)
        .background(XGFocusTheme.cardBackground, in: shape)
        .overlay(shape.strokeBorder(accent.opacity(0.18), lineWidth: 0.75))
        .accessibilityElement(children: .combine)
        .help(localized("使用当前设置预览计时样式，不会启动计时。", "A preview of your current settings. No timer will start."))
    }

    private var dataScopeToolbar: some View {
        HStack(spacing: 10) {
            DataScopeSegmentedControl(
                selection: dataScope,
                language: coordinator.appSettings.language
            ) { newScope in
                dataScope = newScope
            }

            Spacer(minLength: 0)

            scopeSelector
        }
    }

    @ViewBuilder
    private var scopeSelector: some View {
        switch dataScope {
        case .today:
            DataActionButton(title: localized("7 天回顾", "7-day review"), color: XGFocusTheme.tealInk) {
                coordinator.showWeeklyReview()
            }
        case .month:
            MonthPicker(year: $selectedYear, month: $selectedMonth)
        case .year:
            YearStepper(year: $selectedYear, language: coordinator.appSettings.language)
        }
    }

    private var yearHeatmapPanel: some View {
        ChartPanel(
            title: localized("\(selectedYear) 年热力图", "\(selectedYear) Heatmap"),
            legend: [(localized("番茄数", "Pomodoros"), XGFocusTheme.teal)]
        ) {
            if scopeSummaries.isEmpty {
                emptyChartPlaceholder
            } else {
                YearHeatmapView(
                    year: selectedYear,
                    summaries: scopeSummaries,
                    reduceTransparency: reduceTransparency,
                    locale: coordinator.appSettings.language == .english
                        ? Locale(identifier: "en_US_POSIX")
                        : Locale(identifier: "zh_CN")
                )
            }
        }
    }

    private var statusBanner: some View {
        let snapshot = coordinator.displaySnapshot
        let accentColor = bannerColor(for: snapshot.accent)
        let isActive = snapshot.accent != .neutral
        return HStack(spacing: 14) {
            StatusDot(accent: accentColor, isActive: isActive, reduceMotion: reduceMotion)

            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.label(in: coordinator.appSettings.language))
                    .font(AppFont.font(13, weight: .medium))
                    .foregroundStyle(SettingsStyle.primaryText)
                if !snapshot.countdown.isEmpty {
                    Text(snapshot.countdown)
                        .font(AppFont.font(11, design: .monospaced))
                        .foregroundStyle(SettingsStyle.mutedText)
                        .monospacedDigit()
                }
            }

            Spacer(minLength: 0)

            StatusBar(value: snapshot.progress, accent: accentColor, reduceMotion: reduceMotion)
                .frame(width: 140)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(XGFocusTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous)
                .stroke(accentColor.opacity(0.18), lineWidth: 1)
        )
    }

    private var footerRow: some View {
        HStack(spacing: 12) {
            Text(localized("XG Focus \(coordinator.appVersionString) · 数据仅保存在本机，不会上传到任何服务器", "XG Focus \(coordinator.appVersionString) · Data stays on this Mac and is never uploaded to a server"))
                .font(AppFont.font(11))
                .foregroundStyle(SettingsStyle.tertiaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)

            Button {
                coordinator.showAbout()
            } label: {
                Label(localized("关于", "About"), systemImage: "info.circle")
                    .font(AppFont.font(11, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(XGFocusTheme.tealInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, -4)
    }

    private func bannerColor(for accent: DisplayAccent) -> Color {
        switch accent {
        case .teal:
            return XGFocusTheme.teal
        case .tomato:
            return XGFocusTheme.tomato
        case .neutral:
            return SettingsStyle.mutedText
        }
    }

    private var countCardsRow: some View {
        let summary = displayedSummary
        return HStack(spacing: 8) {
            SummaryCard(
                label: cardLabel(localized("番茄", "Pomodoros")),
                value: "\(summary.focusSessionsCompleted)",
                unit: localized("个", ""),
                color: XGFocusTheme.tomatoInk
            )
            SummaryCard(
                label: cardLabel(localized("眼休完成", "Eye Breaks")),
                value: "\(summary.eyeBreaksCompleted)",
                unit: localized("次", ""),
                color: XGFocusTheme.tealInk
            )
            SummaryCard(
                label: cardLabel(localized("跳过眼休", "Skipped")),
                value: "\(summary.eyeBreaksSkipped)",
                unit: localized("次", ""),
                color: SettingsStyle.warningRed
            )
        }
    }

    private var durationCardsRow: some View {
        let summary = displayedSummary
        return HStack(spacing: 8) {
            SummaryCard(
                label: cardLabel(localized("专注时长", "Focus Time")),
                value: durationText(summary.focusMinutes * 60, preferMinutes: false),
                unit: durationUnitText(summary.focusMinutes),
                color: SettingsStyle.primaryText
            )
            SummaryCard(
                label: cardLabel(localized("推断休息", "Inferred Rests")),
                value: "\(summary.inferredRests)",
                unit: localized("次", ""),
                color: XGFocusTheme.tealInk
            )
            SummaryCard(
                label: cardLabel(localized("最长连续使用", "Longest Stretch")),
                value: durationText(summary.longestContinuousUsageMinutes * 60, preferMinutes: true),
                unit: localized("分钟", "min"),
                color: XGFocusTheme.tealInk
            )
        }
    }

    /// Prefixes a card title with the current scope label, e.g. "今日 番茄"
    /// in Chinese or "Today · Pomodoros" in English. Reuses `localized` so
    /// both languages stay readable.
    private func cardLabel(_ base: String) -> String {
        let isEnglish = coordinator.appSettings.language == .english
        let prefix: String
        switch dataScope {
        case .today:
            prefix = isEnglish ? "Today" : "今日"
        case .month:
            prefix = isEnglish ? "Month" : "\(selectedMonth)月"
        case .year:
            prefix = isEnglish ? "\(selectedYear)" : "\(selectedYear)年"
        }
        return isEnglish ? "\(prefix) · \(base)" : "\(prefix) \(base)"
    }

    /// The summary currently shown in the cards. Today reads from the live
    /// `coordinator.todaySummary`; year and month aggregate the selected
    /// range from `scopeSummaries`.
    private var displayedSummary: DailySummary {
        switch dataScope {
        case .today:
            return coordinator.todaySummary
        case .month:
            return aggregateSummaries(
                in: scopeSummaries,
                dayKey: String(format: "%04d-%02d", selectedYear, selectedMonth)
            )
        case .year:
            return aggregateSummaries(
                in: scopeSummaries,
                dayKey: String(format: "%04d", selectedYear)
            )
        }
    }

    private func aggregateSummaries(in summaries: [String: DailySummary], dayKey: String) -> DailySummary {
        var combined = DailySummary(dayKey: dayKey)
        for summary in summaries.values {
            combined.focusSessionsCompleted += summary.focusSessionsCompleted
            combined.focusMinutes += summary.focusMinutes
            combined.eyeBreaksCompleted += summary.eyeBreaksCompleted
            combined.eyeBreaksSkipped += summary.eyeBreaksSkipped
            combined.inferredRests += summary.inferredRests
            // Across a multi-day range, "longest continuous usage" is the worst day.
            combined.longestContinuousUsageMinutes = max(
                combined.longestContinuousUsageMinutes,
                summary.longestContinuousUsageMinutes
            )
        }
        return combined
    }

    private var breakChartPanel: some View {
        let summary = displayedSummary
        let hasAnyCount = summary.focusSessionsCompleted > 0
            || summary.eyeBreaksCompleted > 0
            || summary.eyeBreaksSkipped > 0

        return ChartPanel(
            title: scopeCountsTitle,
            legend: [
                (localized("番茄", "Pomodoros"), XGFocusTheme.tomato),
                (localized("完成", "Done"), XGFocusTheme.teal),
                (localized("跳过", "Skipped"), SettingsStyle.warningRed)
            ]
        ) {
            if hasAnyCount {
                MiniBarChart(
                    bars: [
                        MiniBar(label: localized("番茄", "Pomodoros"), value: Double(summary.focusSessionsCompleted), color: XGFocusTheme.tomato),
                        MiniBar(label: localized("完成", "Done"), value: Double(summary.eyeBreaksCompleted), color: XGFocusTheme.teal),
                        MiniBar(label: localized("跳过", "Skipped"), value: Double(summary.eyeBreaksSkipped), color: SettingsStyle.warningRed)
                    ],
                    kind: .integer
                )
            } else {
                emptyChartPlaceholder
            }
        }
    }

    private var scopeCountsTitle: String {
        let scopeText: String
        switch dataScope {
        case .today:
            scopeText = todayDateString
        case .month:
            scopeText = String(format: "%04d-%02d", selectedYear, selectedMonth)
        case .year:
            scopeText = "\(selectedYear)"
        }
        return localized("计数（\(scopeText)）", "Counts (\(scopeText))")
    }

    private var emptyChartPlaceholder: some View {
        HStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .font(AppFont.font(18))
                .foregroundStyle(SettingsStyle.tertiaryText)
            Text(localized("暂无事件数据，完成一次番茄或眼休后这里会显示统计", "No event data yet. Stats appear after your first Pomodoro or eye break."))
                .font(AppFont.font(11))
                .foregroundStyle(SettingsStyle.tertiaryText)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 80)
    }

    private var trendPanel: some View {
        ChartPanel(
            title: localized("近 7 天番茄完成数", "Pomodoros — Last 7 Days"),
            legend: [(localized("完成", "Done"), XGFocusTheme.tomato)]
        ) {
            if trendSummaries.isEmpty {
                emptyChartPlaceholder
            } else {
                TrendBarChart(summaries: trendSummaries, color: XGFocusTheme.tomato, reduceMotion: reduceMotion)
            }
        }
    }

    private var todayDateString: String {
        let formatter = DateFormatter()
        formatter.locale = coordinator.appSettings.language == .english
            ? Locale(identifier: "en_US_POSIX")
            : Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM/dd"
        return formatter.string(from: Date())
    }

    private var dataManagementGroup: some View {
        SettingGroup(localized("数据管理", "Data management")) {
            SettingRow(localized("数据存储位置", "Data storage location"), sub: coordinator.dataDirectoryPath) {
                HStack(spacing: 8) {
                    DataActionButton(title: localized("选择", "Choose"), color: XGFocusTheme.tealInk) {
                        coordinator.chooseDataDirectory()
                    }
                    DataActionButton(title: localized("打开", "Open"), color: XGFocusTheme.tealInk) {
                        coordinator.openDataDirectory()
                    }
                }
            }
            SettingRow(localized("日志目录", "Log folder"), sub: coordinator.logsDirectoryPath) {
                DataActionButton(title: localized("打开", "Open"), color: XGFocusTheme.tealInk) {
                    coordinator.openLogsDirectory()
                }
            }
            SettingRow(localized("统计缓存目录", "Summary cache folder"), sub: coordinator.summariesDirectoryPath) {
                DataActionButton(title: localized("打开", "Open"), color: XGFocusTheme.tealInk) {
                    coordinator.openSummariesDirectory()
                }
            }
            SettingRow(
                localized("月度 Markdown 摘要", "Monthly Markdown summary"),
                sub: journalSubText,
                last: true
            ) {
                if isRefreshingJournal {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.7)
                        Text(localized("生成中", "Generating"))
                            .font(AppFont.font(11))
                            .foregroundStyle(SettingsStyle.mutedText)
                    }
                    .frame(width: 96)
                } else {
                    HStack(spacing: 8) {
                        let exists = coordinator.currentMonthJournalExists
                        DataActionButton(
                            title: exists ? localized("重新生成", "Rebuild") : localized("生成", "Generate"),
                            color: XGFocusTheme.tealInk
                        ) {
                            triggerJournalRefresh()
                        }
                        if exists {
                            DataActionButton(title: localized("打开", "Open"), color: XGFocusTheme.tealInk) {
                                coordinator.openJournalFile(at: coordinator.currentMonthJournalPath)
                            }
                        }
                    }
                }
            }
        }
    }

    private var journalSubText: String {
        if isRefreshingJournal {
            return localized("正在从事件日志重建摘要…", "Rebuilding summary from event logs…")
        }
        if coordinator.currentMonthJournalExists {
            return coordinator.currentMonthJournalPath
        }
        return localized("本月尚未生成摘要，完成任意一次眼休或番茄后自动生成", "No summary yet for this month — it appears after the first eye break or Pomodoro")
    }

    private func triggerJournalRefresh() {
        guard !isRefreshingJournal else { return }
        isRefreshingJournal = true
        Task { @MainActor in
            await coordinator.regenerateCurrentMonthJournal()
            isRefreshingJournal = false
        }
    }

    private var interfaceGroup: some View {
        SettingGroup(localized("外观与语言", "Appearance and language")) {
            SettingRow(localized("主题", "Theme"), sub: localized("选择浅色、深色或跟随系统", "Choose light, dark, or match the system")) {
                GenericSegmentedControl(
                    options: AppearanceMode.allCases,
                    selection: coordinator.appSettings.appearance,
                    labelWidth: nil,
                    title: { title(for: $0) },
                    onChange: { coordinator.setAppearance($0) }
                )
            }
            SettingRow(localized("字号", "Font size"), sub: localized("紧凑 / 标准 / 宽松", "Compact / Standard / Comfortable")) {
                GenericSegmentedControl(
                    options: FontScale.allCases,
                    selection: coordinator.appSettings.fontScale,
                    labelWidth: nil,
                    title: { title(for: $0) },
                    onChange: { coordinator.setFontScale($0) }
                )
            }
            SettingRow(localized("强调色", "Accent color"), sub: localized("左侧用于专注，右侧用于眼休", "Focus on the left, eye breaks on the right")) {
                AccentPalettePicker(
                    selection: coordinator.appSettings.accentPalette,
                    title: { palette in
                        switch palette {
                        case .eyeCare: localized("护眼青", "Teal")
                        case .ocean: localized("海洋蓝", "Ocean")
                        case .forest: localized("森林绿", "Forest")
                        case .violet: localized("紫罗兰", "Violet")
                        }
                    },
                    onChange: { coordinator.setAccentPalette($0) }
                )
            }
            SettingRow(localized("界面密度", "Density"), sub: localized("调整卡片圆角与区块间距", "Card corners and spacing")) {
                GenericSegmentedControl(
                    options: AppDensity.allCases,
                    selection: coordinator.appSettings.density,
                    labelWidth: nil,
                    title: { title(for: $0) },
                    onChange: { coordinator.setDensity($0) }
                )
            }
            SettingRow(localized("显示语言", "Display language"), sub: localized("用于菜单栏、眼休提醒和设置窗口", "Applies to the menu bar, reminders and settings"), last: true) {
                LanguageSegmentedControl(selection: languageBinding)
            }
        }
    }

    private func title(for mode: AppearanceMode) -> String {
        let isEnglish = coordinator.appSettings.language == .english
        switch mode {
        case .system: return isEnglish ? "Auto" : "跟随系统"
        case .light: return isEnglish ? "Light" : "浅色"
        case .dark: return isEnglish ? "Dark" : "深色"
        }
    }

    private func title(for scale: FontScale) -> String {
        let isEnglish = coordinator.appSettings.language == .english
        switch scale {
        case .compact: return isEnglish ? "Compact" : "紧凑"
        case .standard: return isEnglish ? "Standard" : "标准"
        case .comfortable: return isEnglish ? "Comfortable" : "宽松"
        }
    }

    private func title(for density: AppDensity) -> String {
        let isEnglish = coordinator.appSettings.language == .english
        switch density {
        case .compact: return isEnglish ? "Compact" : "紧凑"
        case .standard: return isEnglish ? "Standard" : "标准"
        case .comfortable: return isEnglish ? "Comfortable" : "宽松"
        }
    }

    private func durationText(_ totalSeconds: Int, preferMinutes: Bool) -> String {
        let minutes = totalSeconds / 60
        if preferMinutes || minutes < 60 {
            return String(format: "%d", minutes)
        }
        let hours = Double(minutes) / 60
        return String(format: "%.1f", hours)
    }

    private func durationUnitText(_ totalMinutes: Int) -> String {
        totalMinutes < 60 ? localized("分钟", "min") : localized("小时", "h")
    }

    private func minutesBinding(_ keyPath: WritableKeyPath<AppPreferences, Int>) -> Binding<Int> {
        Binding(
            get: { coordinator.state.preferences[keyPath: keyPath] / 60 },
            set: { newValue in
                var preferences = coordinator.state.preferences
                preferences[keyPath: keyPath] = newValue * 60
                coordinator.updatePreferences(preferences)
            }
        )
    }

    private func secondsBinding(_ keyPath: WritableKeyPath<AppPreferences, Int>) -> Binding<Int> {
        Binding(
            get: { coordinator.state.preferences[keyPath: keyPath] },
            set: { newValue in
                var preferences = coordinator.state.preferences
                preferences[keyPath: keyPath] = newValue
                coordinator.updatePreferences(preferences)
            }
        )
    }

    private func intBinding(_ keyPath: WritableKeyPath<AppPreferences, Int>) -> Binding<Int> {
        Binding(
            get: { coordinator.state.preferences[keyPath: keyPath] },
            set: { newValue in
                var preferences = coordinator.state.preferences
                preferences[keyPath: keyPath] = newValue
                coordinator.updatePreferences(preferences)
            }
        )
    }

    private func hourBinding(_ keyPath: WritableKeyPath<AppPreferences, Int>) -> Binding<Int> {
        Binding(
            get: { coordinator.state.preferences[keyPath: keyPath] / 60 },
            set: { newValue in
                var preferences = coordinator.state.preferences
                preferences[keyPath: keyPath] = newValue * 60
                coordinator.updatePreferences(preferences)
            }
        )
    }

    private func boolBinding(_ keyPath: WritableKeyPath<AppPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { coordinator.state.preferences[keyPath: keyPath] },
            set: { newValue in
                var preferences = coordinator.state.preferences
                preferences[keyPath: keyPath] = newValue
                coordinator.updatePreferences(preferences)
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { coordinator.state.preferences.launchAtLogin },
            set: { coordinator.setLaunchAtLogin($0) }
        )
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { coordinator.state.preferences.notificationsEnabled },
            set: { coordinator.setNotificationsEnabled($0) }
        )
    }

    private func doubleBinding(_ keyPath: WritableKeyPath<AppPreferences, Double>) -> Binding<Double> {
        Binding(
            get: { coordinator.state.preferences[keyPath: keyPath] },
            set: { newValue in
                var preferences = coordinator.state.preferences
                preferences[keyPath: keyPath] = newValue
                coordinator.updatePreferences(preferences)
            }
        )
    }

    private func soundPicker(
        keyPath: WritableKeyPath<AppPreferences, String>,
        names: [String],
        normalize: @escaping (String) -> String
    ) -> some View {
        let selectedName = normalize(coordinator.state.preferences[keyPath: keyPath])

        return HStack(spacing: 8) {
            Menu {
                ForEach(names, id: \.self) { name in
                    Button {
                        var preferences = coordinator.state.preferences
                        preferences[keyPath: keyPath] = name
                        coordinator.updatePreferences(preferences)
                        coordinator.previewSound(named: name)
                    } label: {
                        Text(AppSoundCatalog.localizedOptionTitle(
                            for: name,
                            english: coordinator.appSettings.language == .english
                        ))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(AppSoundCatalog.localizedOptionTitle(
                        for: selectedName,
                        english: coordinator.appSettings.language == .english
                    ))
                }
                .font(AppFont.font(12, weight: .medium))
                .foregroundStyle(SettingsStyle.primaryText)
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .background(SettingsStyle.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(SettingsStyle.hairlineStrong, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                coordinator.previewSound(named: selectedName)
            } label: {
                Image(systemName: "play.fill")
                    .font(AppFont.font(11, weight: .semibold))
                    .foregroundStyle(XGFocusTheme.tealInk)
                    .frame(width: 28, height: 28)
                    .background(SettingsStyle.subtleFill)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(SettingsStyle.hairlineStrong, lineWidth: 1))
                    .contentShape(.focusEffect, Circle())
            }
            .buttonStyle(.plain)
            .help(localized("试听提示音", "Preview sound"))
            .accessibilityLabel(localized("试听提示音", "Preview sound"))
        }
        .fixedSize()
    }

    private var eyeCareFilterEnabledBinding: Binding<Bool> {
        Binding(
            get: { coordinator.state.preferences.eyeCareFilterEnabled },
            set: { coordinator.setEyeCareFilterEnabled($0) }
        )
    }

    private var eyeCareFilterStrengthBinding: Binding<Double> {
        Binding(
            get: { coordinator.state.preferences.eyeCareFilterStrength },
            set: { coordinator.setEyeCareFilterStrength($0) }
        )
    }

    private var languageBinding: Binding<SettingsLanguage> {
        Binding(
            get: { coordinator.appSettings.language },
            set: { coordinator.setSettingsLanguage($0) }
        )
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        coordinator.appSettings.language == .english ? english : chinese
    }

    private func switchRow(_ label: String, sub: String, isOn: Binding<Bool>, last: Bool = false) -> some View {
        SettingRow(label, sub: sub, last: last) {
            Toggle(label, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(XGFocusTheme.teal)
                .accessibilityHint(sub)
        }
    }
}

private enum SettingsTab: Int, CaseIterable, Identifiable {
    case eye = 1
    case pomodoro
    case time
    case audio
    case data
    case interface

    var id: Self { self }

    var symbol: String {
        switch self {
        case .eye: "eye"
        case .pomodoro: "timer"
        case .time: "clock"
        case .audio: "speaker.wave.2"
        case .data: "chart.bar"
        case .interface: "paintpalette"
        }
    }

    func title(language: SettingsLanguage) -> String {
        switch self {
        case .eye: language == .english ? "Eye Breaks" : "护眼"
        case .pomodoro: language == .english ? "Pomodoro" : "番茄钟"
        case .time: language == .english ? "Schedule" : "时间与提醒"
        case .audio: language == .english ? "Audio" : "声音"
        case .data: language == .english ? "Data" : "数据"
        case .interface: language == .english ? "Interface" : "界面"
        }
    }
}

@MainActor
enum SettingsStyle {
    static let primaryText = XGFocusTheme.primaryText
    static let secondaryText = XGFocusTheme.secondaryText
    static let mutedText = Color.dynamic(
        light: Color(red: 0.28, green: 0.34, blue: 0.32),
        dark: Color(red: 0.79, green: 0.83, blue: 0.81)
    )
    static let tertiaryText = secondaryText
    static var warningRed: Color { XGFocusTheme.tomatoInk }
    static var selectionFill: Color { XGFocusTheme.teal.opacity(0.15) }
    static let rowDivider = Color.dynamic(light: Color.black.opacity(0.08), dark: Color.white.opacity(0.09))
    static let segmentedTrack = Color.dynamic(light: Color.black.opacity(0.04), dark: Color.white.opacity(0.06))
    static let hairline = XGFocusTheme.border
    static let hairlineStrong = Color.dynamic(light: Color.black.opacity(0.13), dark: Color.white.opacity(0.18))
    static let subtleFill = Color.dynamic(light: Color.black.opacity(0.035), dark: Color.white.opacity(0.07))
}

private struct SettingGroup<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(AppFont.font(13, weight: .semibold))
                    .foregroundStyle(SettingsStyle.primaryText)
                    .padding(.leading, 3)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                content
            }
            .background(XGFocusTheme.cardBackground, in: shape)
            .overlay(shape.strokeBorder(SettingsStyle.hairline, lineWidth: 0.75))
        }
    }
}

private struct SettingRow<Trailing: View>: View {
    let label: String
    let sub: String?
    let last: Bool
    let trailing: Trailing

    init(_ label: String, sub: String? = nil, last: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.label = label
        self.sub = sub
        self.last = last
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(AppFont.font(13, weight: .medium))
                if let sub {
                    Text(sub)
                        .font(AppFont.font(11.5))
                        .lineSpacing(1.5)
                        .foregroundStyle(SettingsStyle.secondaryText)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing.fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle()
                    .fill(SettingsStyle.rowDivider)
                    .frame(height: 0.75)
                    .padding(.horizontal, 16)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct LanguageSegmentedControl: View {
    @Binding var selection: SettingsLanguage

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SettingsLanguage.allCases) { language in
                Button {
                    selection = language
                } label: {
                    Text(title(for: language))
                        .font(AppFont.font(12, weight: selection == language ? .medium : .regular))
                        .foregroundStyle(selection == language ? SettingsStyle.primaryText : SettingsStyle.mutedText)
                        .frame(width: 72, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selection == language ? SettingsStyle.selectionFill : .clear)
                        )
                        .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == language ? .isSelected : [])
            }
        }
        .padding(3)
        .background(SettingsStyle.segmentedTrack)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(SettingsStyle.hairline, lineWidth: 1)
        )
    }

    private func title(for language: SettingsLanguage) -> String {
        switch language {
        case .chinese:
            return "中文"
        case .english:
            return "English"
        }
    }
}

/// 通用分段控件，用于主题/字号/密度等多档位选择。
private struct GenericSegmentedControl<Option: Hashable & Identifiable>: View {
    let options: [Option]
    let selection: Option
    let labelWidth: CGFloat?
    let title: (Option) -> String
    let onChange: (Option) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.id) { option in
                Button {
                    onChange(option)
                } label: {
                    Text(title(option))
                        .font(AppFont.font(12, weight: selection == option ? .medium : .regular))
                        .foregroundStyle(selection == option ? SettingsStyle.primaryText : SettingsStyle.mutedText)
                        .frame(width: labelWidth, height: 24)
                        .padding(.horizontal, labelWidth == nil ? 12 : 0)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selection == option ? SettingsStyle.selectionFill : .clear)
                        )
                        .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .padding(3)
        .background(SettingsStyle.segmentedTrack)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(SettingsStyle.hairline, lineWidth: 1)
        )
    }
}

/// 强调色预设选择器，用色块直观展示每套 teal/tomato。
private struct AccentPalettePicker: View {
    let selection: AccentPalette
    let title: (AccentPalette) -> String
    let onChange: (AccentPalette) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AccentPalette.allCases) { palette in
                Button {
                    onChange(palette)
                } label: {
                    ZStack {
                        HStack(spacing: 0) {
                            AppPalette.tomato(for: palette)
                            AppPalette.teal(for: palette)
                        }
                        .frame(width: 21, height: 21)
                        .clipShape(Circle())
                        if palette == selection {
                            Circle()
                                .stroke(SettingsStyle.primaryText, lineWidth: 2)
                                .frame(width: 27, height: 27)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
                    .contentShape(.focusEffect, Circle())
                }
                .buttonStyle(.plain)
                .help(title(palette))
                .accessibilityLabel(title(palette))
                .accessibilityAddTraits(selection == palette ? .isSelected : [])
            }
        }
    }
}

private struct SettingStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let unit: String

    private var displayValue: String {
        if unit.isEmpty { return String(value) }
        return unit == ":00" ? String(format: "%02d:00", value) : "\(value) \(unit)"
    }

    var body: some View {
        HStack(spacing: 4) {
            stepperButton(symbol: "minus", disabled: value <= range.lowerBound) {
                value = max(range.lowerBound, value - 1)
            }
            Text(displayValue)
                .font(AppFont.font(13, weight: .medium))
                .monospacedDigit()
                .frame(minWidth: 68)
            stepperButton(symbol: "plus", disabled: value >= range.upperBound) {
                value = min(range.upperBound, value + 1)
            }
        }
        .accessibilityRepresentation {
            Stepper(displayValue, value: $value, in: range)
        }
    }

    private func stepperButton(symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return Button(action: action) {
            Image(systemName: symbol)
                .font(AppFont.font(11, weight: .semibold))
                .foregroundStyle(SettingsStyle.primaryText)
                .frame(width: 28, height: 26)
                .background(SettingsStyle.subtleFill, in: shape)
                .overlay(shape.strokeBorder(SettingsStyle.hairlineStrong, lineWidth: 0.75))
                .contentShape(Rectangle())
                .contentShape(.focusEffect, shape)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1)
    }
}

private struct OpacityControl: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0.55...0.92

    var body: some View {
        HStack(spacing: 8) {
            Slider(value: $value, in: range)
                .tint(XGFocusTheme.teal)
                .frame(width: 120)
            Text("\(Int((value * 100).rounded()))%")
                .font(AppFont.font(11, weight: .regular, design: .monospaced))
                .foregroundStyle(SettingsStyle.secondaryText)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
    }
}

private struct SummaryCard: View {
    let label: String
    let value: String
    let unit: String
    let color: Color

    var body: some View {
        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(AppFont.font(24, weight: .medium, design: .monospaced))
                    .foregroundStyle(color)
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit)
                        .font(AppFont.font(11))
                        .foregroundStyle(SettingsStyle.secondaryText)
                }
            }
            .lineLimit(1)

            Text(label)
                .font(AppFont.font(11.5))
                .foregroundStyle(SettingsStyle.tertiaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(XGFocusTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous))
    }
}

private struct ChartPanel<Content: View>: View {
    let title: String
    let legend: [(String, Color)]
    let content: Content

    init(title: String, legend: [(String, Color)], @ViewBuilder content: () -> Content) {
        self.title = title
        self.legend = legend
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(AppFont.font(12, weight: .semibold))
                    .foregroundStyle(SettingsStyle.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                HStack(spacing: 12) {
                    ForEach(legend, id: \.0) { item in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(item.1.opacity(0.85))
                                .frame(width: 8, height: 8)
                            Text(item.0)
                                .font(AppFont.font(10.5))
                                .foregroundStyle(SettingsStyle.secondaryText)
                        }
                    }
                }
            }

            content
        }
        .padding(.top, 14)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .background(XGFocusTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous))
    }
}

private struct MiniBar: Identifiable {
    let id = UUID()
    let label: String
    let value: Double
    let color: Color
}

private struct MiniBarChart: View {
    enum Kind {
        case integer
    }

    let bars: [MiniBar]
    let kind: Kind

    init(bars: [MiniBar], kind: Kind = .integer) {
        self.bars = bars
        self.kind = kind
    }

    private var maxValue: Double {
        max(bars.map(\.value).max() ?? 0, 1)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 24) {
            ForEach(bars) { bar in
                VStack(spacing: 7) {
                    Text(valueCaption(bar.value))
                        .font(AppFont.font(11, weight: .medium, design: .monospaced))
                        .foregroundStyle(bar.value > 0 ? bar.color : SettingsStyle.tertiaryText)
                        .monospacedDigit()

                    GeometryReader { proxy in
                        VStack {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(bar.value > 0 ? bar.color.opacity(0.78) : SettingsStyle.rowDivider)
                                .frame(height: bar.value > 0
                                    ? max(6, proxy.size.height * (bar.value / maxValue))
                                    : 2
                                )
                        }
                    }
                    .frame(width: 28, height: 100)

                    Text(bar.label)
                        .font(AppFont.font(10.5))
                        .foregroundStyle(SettingsStyle.secondaryText)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 132)
    }

    private func valueCaption(_ value: Double) -> String {
        switch kind {
        case .integer:
            return Int(value).description
        }
    }
}

/// 7-day trend chart: one bar per day, single dimension (Pomodoro counts).
/// All bars share the same scale so visual comparison is meaningful.
private struct TrendBarChart: View {
    let summaries: [DailySummary]
    let color: Color
    let reduceMotion: Bool

    private static let isoFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let shortDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM/dd"
        return formatter
    }()

    private var weekdayFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = "EEE"
        return formatter
    }

    private var maxValue: Double {
        let raw = summaries.map(\.focusSessionsCompleted).max() ?? 0
        return max(Double(raw), 1)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(summaries, id: \.dayKey) { summary in
                trendBar(for: summary)
            }
        }
        .frame(height: 132)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: summaries)
    }

    private func trendBar(for summary: DailySummary) -> some View {
        let count = summary.focusSessionsCompleted
        let fraction = Double(count) / maxValue
        let date = Self.isoFormatter.date(from: summary.dayKey) ?? Date()
        let isToday = summary.dayKey == summaries.last?.dayKey

        return VStack(spacing: 6) {
            Text(count > 0 ? "\(count)" : "—")
                .font(AppFont.font(11, weight: .medium, design: .monospaced))
                .foregroundStyle(count > 0 ? color : SettingsStyle.tertiaryText)
                .monospacedDigit()

            GeometryReader { proxy in
                VStack {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(count > 0 ? color.opacity(isToday ? 0.92 : 0.62) : SettingsStyle.rowDivider)
                        .frame(height: count > 0
                            ? max(4, proxy.size.height * fraction)
                            : 2
                        )
                }
            }
            .frame(height: 84)

            VStack(spacing: 1) {
                Text(weekdayFormatter.string(from: date))
                    .font(AppFont.font(9.5, weight: isToday ? .medium : .regular))
                    .foregroundStyle(isToday ? SettingsStyle.primaryText : SettingsStyle.secondaryText)
                    .textCase(.uppercase)
                Text(Self.shortDayFormatter.string(from: date))
                    .font(AppFont.font(9, design: .monospaced))
                    .foregroundStyle(SettingsStyle.tertiaryText)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct DataActionButton: View {
    let title: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AppFont.font(12))
                .foregroundStyle(color)
                .padding(.vertical, 4)
                .padding(.horizontal, 14)
                .background(color.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(color.opacity(0.20), lineWidth: 1)
                )
                .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct StatusBar: View {
    let value: Double
    let accent: Color
    var reduceMotion: Bool = false

    private var clamped: Double {
        max(0, min(1, value))
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(SettingsStyle.subtleFill)
                Capsule()
                    .fill(accent.opacity(0.85))
                    .frame(width: max(2, proxy.size.width * clamped))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: clamped)
            }
        }
        .frame(height: 4)
    }
}

private struct StatusDot: View {
    let accent: Color
    let isActive: Bool
    let reduceMotion: Bool

    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(accent)
            .frame(width: 8, height: 8)
            .overlay(
                Circle()
                    .fill(accent.opacity(0.4))
                    .frame(width: 8, height: 8)
                    .scaleEffect(isActive && !reduceMotion && pulse ? 1.4 : 1)
                    .opacity(isActive && !reduceMotion ? 1 : 0)
            )
            .onAppear {
                guard isActive, !reduceMotion else { return }
                pulse = true
            }
            .onChange(of: isActive) { newValue in
                guard newValue, !reduceMotion else {
                    pulse = false
                    return
                }
                pulse = true
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
    }
}

// MARK: - Data scope controls

enum DataScope: Hashable {
    case today
    case month
    case year
}

private struct DataScopeSegmentedControl: View {
    let selection: DataScope
    let language: SettingsLanguage
    let onChange: (DataScope) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach([DataScope.today, .month, .year], id: \.self) { scope in
                Button {
                    onChange(scope)
                } label: {
                    Text(title(for: scope))
                        .font(AppFont.font(12, weight: selection == scope ? .medium : .regular))
                        .foregroundStyle(selection == scope ? SettingsStyle.primaryText : SettingsStyle.mutedText)
                        .frame(width: 56, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selection == scope ? SettingsStyle.selectionFill : .clear)
                        )
                        .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == scope ? .isSelected : [])
            }
        }
        .padding(3)
        .background(SettingsStyle.segmentedTrack)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(SettingsStyle.hairline, lineWidth: 1)
        )
    }

    private func title(for scope: DataScope) -> String {
        let isEnglish = language == .english
        switch scope {
        case .today: return isEnglish ? "Today" : "今日"
        case .month: return isEnglish ? "Month" : "月"
        case .year: return isEnglish ? "Year" : "年"
        }
    }
}

private struct YearStepper: View {
    @Binding var year: Int
    let language: SettingsLanguage
    private let currentYear = Calendar.current.component(.year, from: Date())

    var body: some View {
        HStack(spacing: 4) {
            scopeButton(systemImage: "chevron.left") {
                if year > 2000 {
                    year -= 1
                }
            }
            Text("\(year)")
                .font(AppFont.font(12, weight: .medium, design: .monospaced))
                .foregroundStyle(SettingsStyle.primaryText)
                .monospacedDigit()
                .frame(minWidth: 48)
            scopeButton(systemImage: "chevron.right") {
                if year < currentYear + 1 {
                    year += 1
                }
            }
        }
    }

    private func scopeButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(AppFont.font(10, weight: .semibold))
                .foregroundStyle(SettingsStyle.mutedText)
                .frame(width: 22, height: 22)
                .background(SettingsStyle.segmentedTrack)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct MonthPicker: View {
    @Binding var year: Int
    @Binding var month: Int
    private let currentYear = Calendar.current.component(.year, from: Date())
    private let currentMonth = Calendar.current.component(.month, from: Date())

    var body: some View {
        HStack(spacing: 4) {
            yearStepperCompact
            Text(String(format: "%04d", year))
                .font(AppFont.font(12, weight: .medium, design: .monospaced))
                .foregroundStyle(SettingsStyle.secondaryText)
                .monospacedDigit()
            monthSegmented
        }
    }

    private var yearStepperCompact: some View {
        HStack(spacing: 2) {
            Button {
                if year > 2000 { year -= 1 }
            } label: {
                Image(systemName: "chevron.left")
                    .font(AppFont.font(9, weight: .semibold))
                    .foregroundStyle(SettingsStyle.mutedText)
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            Button {
                if year < currentYear + 1 { year += 1 }
            } label: {
                Image(systemName: "chevron.right")
                    .font(AppFont.font(9, weight: .semibold))
                    .foregroundStyle(SettingsStyle.mutedText)
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
        }
    }

    private var monthSegmented: some View {
        HStack(spacing: 2) {
            ForEach(1...12, id: \.self) { m in
                Button {
                    month = m
                } label: {
                    Text("\(m)")
                        .font(AppFont.font(10, weight: month == m ? .semibold : .regular))
                        .foregroundStyle(month == m ? SettingsStyle.primaryText : SettingsStyle.mutedText)
                        .frame(width: 18, height: 18)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(month == m ? SettingsStyle.selectionFill : .clear)
                        )
                        .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(month == m ? .isSelected : [])
                .disabled(m > currentMonth && year >= currentYear)
                .opacity(m > currentMonth && year >= currentYear ? 0.3 : 1)
            }
        }
    }
}
