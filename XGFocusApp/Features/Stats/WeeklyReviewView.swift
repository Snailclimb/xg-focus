import AppKit
import XGFocusCore
import SwiftUI
import UniformTypeIdentifiers

struct WeeklyReviewView: View {
    @ObservedObject var coordinator: AppCoordinator
    @State private var loaded: (Source, WeeklyRhythm)?

    /// The menu clock publishes every second. Only a change to the underlying
    /// statistics, data location or time zone should cause a new log read.
    private struct Source: Equatable {
        let directory: String
        let zone: TimeZone
        let today: DailySummary
    }

    var body: some View {
        let source = Source(directory: coordinator.dataDirectoryPath, zone: .current, today: coordinator.todaySummary)
        let settings = coordinator.appSettings
        let state = coordinator.state
        Group {
            if let loaded, loaded.0.directory == source.directory, loaded.0.zone == source.zone,
               loaded.0.today.dayKey == source.today.dayKey {
                WeeklyReviewContent(
                    rhythm: loaded.1, language: settings.language,
                    trialMinutes: state.canStartShortFocus ? state.shortFocusDurationSeconds / 60 : nil,
                    snapshot: coordinator.displaySnapshot
                ) { minutes in
                    coordinator.send(.startFocusOnce(minutes: minutes))
                }
                .id(settings.language)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(XGFocusTheme.panelBackground)
        .preferredColorScheme(Appearance.resolvedColorScheme(settings.appearance))
        .task(id: source) {
            let week = await coordinator.loadWeeklyRhythm()
            if !Task.isCancelled { loaded = (source, week) }
        }
    }
}

struct WeeklyReviewContent: View {
    let rhythm: WeeklyRhythm
    let language: SettingsLanguage
    let trialMinutes: Int?
    let snapshot: DisplaySnapshot
    let start: (Int) -> Void

    @State private var showAssistant = false
    @State private var note: ReviewNote?
    @State private var hourly = false
    @State private var selectedHour: Int?
    @State private var exportError = false

    private var english: Bool { language == .english }
    private func t(_ zh: String, _ en: String) -> String { english ? en : zh }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AppDensityProfile.metrics.sectionSpacing) {
                    if rhythm.hasData {
                        header
                        RhythmChart(rhythm: rhythm, english: english, hourly: $hourly, selectedHour: $selectedHour)
                        insight
                    } else {
                        emptyState
                    }
                }
                .padding(AppDensityProfile.metrics.contentPadding)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            Divider()
            focusBar
        }
        .foregroundStyle(XGFocusTheme.primaryText)
        .background(XGFocusTheme.panelBackground)
        .sheet(isPresented: $showAssistant) {
            ReviewAssistantSheet(rhythm: rhythm, language: language, note: $note)
        }
        .onChange(of: rhythm) { updated in
            if let note, !note.matches(updated, language: language) { self.note = nil }
        }
        .alert(t("无法导出回顾", "Couldn’t save review"), isPresented: $exportError) {
            Button(t("好", "OK")) {}
        } message: {
            Text(t("请确认所选文件夹可以写入。", "Check that you can write to the selected folder."))
        }
    }

    private var header: some View {
        let start = ReviewDay(rhythm.days[0].dayKey, english: english).date
        let end = ReviewDay(rhythm.totals.dayKey, english: english).date
        let total = rhythm.totals.focusMinutes
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(t("累计专注", "Focus time") + "   ·   " + start + " – " + end)
                    .font(AppFont.font(12, weight: .medium))
                    .foregroundStyle(XGFocusTheme.secondaryText)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if total >= 60 {
                        duration(total / 60, unit: t("小时", "h"))
                    }
                    duration(total % 60, unit: t("分钟", "min"))
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            Button(action: exportReview) {
                Label(t("导出 Markdown", "Export Markdown"), systemImage: "square.and.arrow.up")
            }
            .buttonStyle(SecondaryPanelButtonStyle())
            .help(t("包含日期、分时统计和已生成的设备端建议", "Includes dates, hourly totals and any on-device note"))
        }
    }

    @ViewBuilder
    private func duration(_ number: Int, unit: String) -> some View {
        Text(String(number))
            .font(AppFont.font(43, weight: .semibold, design: .rounded))
            .monospacedDigit()
        Text(unit)
            .font(AppFont.font(16, weight: .medium))
            .foregroundStyle(XGFocusTheme.secondaryText)
            .padding(.trailing, 3)
    }

    private var insight: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: note == nil ? "chart.line.uptrend.xyaxis" : "sparkles")
                        .foregroundStyle(XGFocusTheme.tealInk)
                    Text(note == nil
                         ? t("近 7 天有 \(rhythm.activeDays) 天记录", "Active days · \(rhythm.activeDays) of 7")
                         : t("设备端 AI 建议", "On-device AI note"))
                        .font(AppFont.font(13, weight: .semibold))
                    if note != nil {
                        Button(t("移除", "Remove")) { note = nil }
                            .buttonStyle(.link)
                    } else if let peak = highlightedHour, !hourly || (selectedHour != nil && selectedHour != peak) {
                        Button {
                            selectedHour = peak
                            hourly = true
                        } label: {
                            HStack(spacing: 3) {
                                Text(t("查看该时段", "Show hour"))
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .medium))
                            }
                            .foregroundStyle(XGFocusTheme.tealInk)
                        }
                        .buttonStyle(.link)
                        .font(AppFont.font(12))
                        .padding(.leading, 6)
                    }
                }
                Text(verbatim: note?.text ?? observation)
                    .font(AppFont.font(13))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
            Button {
                showAssistant = true
            } label: {
                Label(t("AI 复盘", "AI review"), systemImage: "sparkles")
                    .foregroundStyle(XGFocusTheme.tealInk)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(SecondaryPanelButtonStyle())
            .fixedSize()
        }
    }

    private var highlightedHour: Int? {
        switch rhythm.observation {
        case .skipped(let hour, _), .focused(let hour, _): hour
        default: nil
        }
    }

    private var observation: String {
        switch rhythm.observation {
        case .empty: return ""
        case .firstDay:
            return t("只记录了 1 天。多积累几天，再比较不同时段。", "Only one day recorded. Give it a few days before comparing hours.")
        case let .skipped(hour, count):
            let time = String(format: "%02d:00–%02d:59", hour, hour)
            return t("你在 \(time) 跳过了 \(count) 次眼休，比其他时段都多。明天试试把这段时间的第一次眼休留出来。",
                     "You skipped \(count) eye breaks at \(time), more than in any other hour. Try leaving room for one break then.")
        case let .focused(hour, count):
            let time = String(format: "%02d:00–%02d:59", hour, hour)
            return t("你在 \(time) 完成了 \(count) 个番茄，比其他时段都多。明天可以试试在这段时间开始前，先选好一件要做的事。",
                     "You finished \(count) sessions at \(time), more than in any other hour. Try starting a session just before then.")
        case let .eyeBreaks(completed, skipped):
            return t("这 7 天完成了 \(completed) 次眼休，跳过 \(skipped) 次。切到「按小时」看看一天里的分布。",
                     "You took \(completed) eye breaks and skipped \(skipped). Switch to Hour to see when they happened.")
        case .recordedDays:
            return t("番茄完成时间还没有明显的高峰。切到「按小时」看看它们落在哪些时段。",
                     "There’s no clear peak yet. Switch to Hour to see when you finished sessions.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { index in
                    let today = index == 6
                    VStack(spacing: 10) {
                        Circle()
                            .fill(today ? XGFocusTheme.tealInk : XGFocusTheme.secondaryText.opacity(0.38))
                            .frame(width: 5, height: 5)
                        Text(today ? t("今天", "Today") : ReviewDay(rhythm.days[index].dayKey, english: english).weekday)
                            .font(AppFont.font(11, weight: today ? .semibold : .regular))
                            .foregroundStyle(today ? XGFocusTheme.tealInk : XGFocusTheme.secondaryText)
                    }
                    .frame(width: 50, height: 60)
                    .background(today ? XGFocusTheme.teal.opacity(0.10) : XGFocusTheme.cardBackground,
                                in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .accessibilityHidden(true)
            .padding(.bottom, 8)
            Text(t("最近 7 天还没有记录", "No activity in the last 7 days"))
                .font(AppFont.font(22, weight: .semibold))
            Text(t("完成第一轮专注，或记录一次眼休，就能在这里看到你的节奏。",
                   "Finish a focus session or log an eye break to see your rhythm here."))
                .foregroundStyle(XGFocusTheme.secondaryText)
                .font(AppFont.font(14))
                .lineSpacing(4)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 355)
        }
        .frame(maxWidth: .infinity, minHeight: 435)
    }

    private var focusBar: some View {
        HStack(spacing: 12) {
            if let pattern = rhythm.firstFocus {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(XGFocusTheme.tomatoInk)
                        Text(t("首轮开始时段", "First session"))
                        Text(pattern.windowLabel).monospacedDigit().fixedSize()
                    }
                    .font(AppFont.font(13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    Text(t("\(pattern.sampleDays) 天中有 \(pattern.matchedDays) 天在此时段开始，时长中位数 \(pattern.durationMinutes) 分钟。",
                           "\(pattern.matchedDays) of \(pattern.sampleDays) days · Median \(pattern.durationMinutes) min"))
                        .foregroundStyle(XGFocusTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .help(pattern.summary(english: english))
                .accessibilityElement(children: .combine)
            } else if trialMinutes != nil {
                Text(t("仅本轮生效，完成后计入今日目标。", "One session only. Counts toward today’s goal."))
                    .foregroundStyle(XGFocusTheme.secondaryText)
            } else {
                Text(t("可在菜单栏控制计时", "Control the timer from the menu bar"))
                    .foregroundStyle(XGFocusTheme.secondaryText)
            }
            Spacer(minLength: 0)
            if let trialMinutes {
                if let usual = rhythm.firstFocus?.durationMinutes, usual != trialMinutes {
                    startButton(trialMinutes)
                        .buttonStyle(SecondaryPanelButtonStyle())
                    startButton(usual, primary: true)
                        .buttonStyle(PrimaryPanelButtonStyle(accent: XGFocusTheme.tomatoInk))
                } else {
                    startButton(trialMinutes, primary: true)
                        .buttonStyle(PrimaryPanelButtonStyle(accent: XGFocusTheme.tomatoInk))
                }
            } else {
                Label(snapshot.label(in: language), systemImage: "timer")
                Text(snapshot.countdown).monospacedDigit().bold()
            }
        }
        .font(AppFont.font(12))
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        .background(XGFocusTheme.cardBackground)
    }

    private func startButton(_ minutes: Int, primary: Bool = false) -> some View {
        Button {
            start(minutes)
        } label: {
            HStack(spacing: 6) {
                if primary { Image(systemName: "play.fill").font(AppFont.font(10)) }
                Text(t("专注 \(minutes) 分钟", "Focus \(minutes) min"))
            }
            .padding(.horizontal, primary ? 13 : 0)
        }
        .fixedSize()
        .help(t("立即开始一轮，完成后计入今日目标，常规时长不变。", "Start now. Counts toward today’s goal without changing the default."))
    }

    private func exportReview() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "xg-focus-\(rhythm.totals.dayKey).md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        let markdown = rhythm.markdown(english: english, note: note?.text)
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try markdown.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                exportError = true
            }
        }
    }
}
