import XGFocusCore
import SwiftUI

/// Day keys are local calendar dates. Keep them in that calendar when formatting.
struct ReviewDay {
    let date: String
    let weekday: String

    init(_ key: String, english: Bool) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        let calendar = Calendar(identifier: .gregorian)
        guard parts.count == 3,
              let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else {
            date = key
            weekday = key
            return
        }
        let style = Date.FormatStyle(locale: Locale(identifier: english ? "en_US" : "zh_CN"), calendar: calendar)
        date = day.formatted(style.month(.abbreviated).day())
        weekday = day.formatted(style.weekday(.abbreviated))
    }
}

/// Counts extend from a common baseline. One unit has the same height on both sides.
struct RhythmChart: View {
    let rhythm: WeeklyRhythm
    let english: Bool
    @Binding var hourly: Bool
    @State private var selectedDay = 6
    @Binding var selectedHour: Int?
    @State private var hover: Int?

    private struct Column: Identifiable {
        let id: Int
        let label: String
        let title: String
        let sessions: Int
        let completed: Int
        let skipped: Int
        let minutes: Int?
    }

    private var columns: [Column] {
        if hourly {
            return rhythm.hours.map {
                let hour = String(format: "%02d", $0.hour)
                return Column(id: $0.hour, label: hour, title: "\(hour):00–\(hour):59",
                              sessions: $0.focusSessions, completed: $0.eyeBreaksCompleted,
                              skipped: $0.eyeBreaksSkipped, minutes: nil)
            }
        }
        return rhythm.days.enumerated().map { index, day in
            let stamp = ReviewDay(day.dayKey, english: english)
            let label = index == 6 ? (english ? "Today" : "今天") : stamp.weekday
            return Column(id: index, label: label, title: "\(label) · \(stamp.date)",
                          sessions: day.focusSessionsCompleted, completed: day.eyeBreaksCompleted,
                          skipped: day.eyeBreaksSkipped, minutes: day.focusMinutes)
        }
    }

    private var skippedColor: Color {
        Color.dynamic(light: Color(white: 0.62), dark: Color(white: 0.57))
    }

    var body: some View {
        let bars = columns
        let maximum = bars.reduce(1) { max($0, $1.sessions, $1.completed + $1.skipped) }
        let hour = selectedHour ?? rhythm.peakSkipHour ?? rhythm.peakFocusHour
            ?? bars.first(where: { $0.sessions + $0.completed + $0.skipped > 0 })?.id ?? 0
        let selected = hourly ? hour : selectedDay
        let preview = hover ?? selected
        let shape = RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius + 4, style: .continuous)
        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    totals.fixedSize()
                    Spacer(minLength: 0)
                    grouping
                }
                VStack(alignment: .leading, spacing: 10) {
                    grouping
                    totals
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // One keyboard stop for all 24 hours. Hover previews never change
            // the saved selection, including the current VoiceOver value.
            HStack(spacing: 0) {
                ForEach(bars) { bar in
                    column(bar, maximum: maximum, selected: selected == bar.id, preview: preview == bar.id)
                }
            }
            .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 9))
            .focusable()
            .onMoveCommand { direction in
                if direction == .left { select(max(0, selected - 1)) }
                if direction == .right { select(min(bars.count - 1, selected + 1)) }
            }
            .help(english ? "Hover to preview. Click or use ← → to select." : "悬停预览，点击或用左右方向键选中。")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(english ? "Activity by \(hourly ? "hour" : "day")" : (hourly ? "分时统计" : "每日统计"))
            .accessibilityValue(bars.first(where: { $0.id == selected }).map { $0.title + " · " + detail($0) } ?? "")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: select(min(bars.count - 1, selected + 1))
                case .decrement: select(max(0, selected - 1))
                @unknown default: break
                }
            }
            Divider()
            if let bar = bars.first(where: { $0.id == preview }) {
                details(bar, preview: preview != selected)
            }
        }
        .padding(16)
        .background(XGFocusTheme.cardBackground, in: shape)
        .overlay(shape.stroke(XGFocusTheme.border, lineWidth: 0.75))
        .onChange(of: hourly) { _ in hover = nil }
    }

    private var grouping: some View {
        Picker(english ? "Group by" : "统计方式", selection: $hourly) {
            Text(english ? "Day" : "按天").tag(false)
            Text(english ? "Hour" : "按小时").tag(true)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: english ? 116 : 132)
    }

    private var totals: some View {
        HStack(spacing: 16) {
            legend(english ? "Sessions" : "番茄", rhythm.totals.focusSessionsCompleted, XGFocusTheme.tomato)
            legend(english ? "Breaks" : "眼休", rhythm.totals.eyeBreaksCompleted, XGFocusTheme.teal)
            legend(english ? "Skipped" : "跳过", rhythm.totals.eyeBreaksSkipped, skippedColor)
        }
    }

    private func legend(_ text: String, _ count: Int, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(text).font(AppFont.font(12)).foregroundStyle(XGFocusTheme.secondaryText)
            Text(String(count)).font(AppFont.font(16, weight: .semibold, design: .rounded))
        }
        .accessibilityElement(children: .combine)
    }

    private func select(_ id: Int) {
        hover = nil
        if hourly { selectedHour = id } else { selectedDay = id }
    }

    private func column(_ bar: Column, maximum: Int, selected: Bool, preview: Bool) -> some View {
        let unit = 64 / CGFloat(maximum)
        let shape = RoundedRectangle(cornerRadius: hourly ? 5 : 9, style: .continuous)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                stem(bar.sessions, unit: unit, color: XGFocusTheme.tomato)
            }
            .frame(height: 71, alignment: .bottom)
            Rectangle().fill(XGFocusTheme.border).frame(height: 1).padding(.vertical, 4)
                .overlay {
                    if bar.sessions + bar.completed + bar.skipped == 0 {
                        Circle().fill(skippedColor).frame(width: 4, height: 4)
                    }
                }
            VStack(spacing: 0) {
                stem(bar.completed, unit: unit, color: XGFocusTheme.teal)
                stem(bar.skipped, unit: unit, color: skippedColor)
            }
            .frame(height: 71, alignment: .top)
            Text(hourly && !preview && !selected && !bar.id.isMultiple(of: 3) ? " " : bar.label)
                .font(AppFont.font(hourly ? 11 : 12, weight: selected || preview ? .semibold : .regular))
                .foregroundStyle(selected || preview ? XGFocusTheme.tealInk : XGFocusTheme.secondaryText)
                .monospacedDigit()
                .padding(.vertical, 6)
        }
        .frame(maxWidth: .infinity)
        .background {
            shape.fill(selected ? XGFocusTheme.teal.opacity(0.10) : XGFocusTheme.primaryText.opacity(preview ? 0.06 : 0))
                .overlay(shape.strokeBorder(XGFocusTheme.tealInk.opacity(selected ? 0.52 : 0), lineWidth: 1))
                .padding(.horizontal, hourly ? 1 : 4)
        }
        .contentShape(Rectangle())
        .onTapGesture { select(bar.id) }
        .onHover { inside in
            if inside { hover = bar.id } else if hover == bar.id { hover = nil }
        }
    }

    @ViewBuilder
    private func stem(_ count: Int, unit: CGFloat, color: Color) -> some View {
        if count > 0 {
            let height = max(2, CGFloat(count) * unit)
            let segments = unit >= 7 ? count : 1
            let gap: CGFloat = 1.5
            VStack(spacing: gap) {
                ForEach(0..<segments, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: min(5, unit / 4), style: .continuous)
                        .fill(color)
                        .frame(height: max(1, height / CGFloat(segments) - gap))
                }
            }
            .frame(maxWidth: hourly ? 12 : 34)
            .frame(height: height)
        }
    }

    private func details(_ bar: Column, preview: Bool) -> some View {
        let heading = HStack(spacing: 6) {
            Image(systemName: preview ? "cursorarrow" : (hourly ? "clock" : "calendar"))
                .foregroundStyle(XGFocusTheme.tealInk)
            Text(bar.title).fontWeight(.semibold)
        }
        let values = Text(detail(bar)).foregroundStyle(XGFocusTheme.secondaryText)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                heading.fixedSize()
                Spacer(minLength: 0)
                values.fixedSize()
            }
            VStack(alignment: .leading, spacing: 5) {
                heading
                values.fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(AppFont.font(12))
        .monospacedDigit()
        .accessibilityHidden(true)
    }

    private func detail(_ bar: Column) -> String {
        let minutes = bar.minutes.map { english ? "\($0) min   ·   " : "专注 \($0) 分钟   ·   " } ?? ""
        return minutes + (english
            ? "Sessions \(bar.sessions)   ·   Breaks \(bar.completed)   ·   Skipped \(bar.skipped)"
            : "番茄 \(bar.sessions)   ·   眼休 \(bar.completed)   ·   跳过 \(bar.skipped)")
    }
}
