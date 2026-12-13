import EyePomoCore
import SwiftUI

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
        let sessions: Int
        let completed: Int
        let skipped: Int
        let minutes: Int?
    }

    private var columns: [Column] {
        if hourly {
            return rhythm.hours.map {
                Column(id: $0.hour, label: String(format: "%02d", $0.hour),
                       sessions: $0.focusSessions, completed: $0.eyeBreaksCompleted,
                       skipped: $0.eyeBreaksSkipped, minutes: nil)
            }
        }
        return rhythm.days.enumerated().map { index, day in
            Column(id: index, label: String(day.dayKey.suffix(5)).replacingOccurrences(of: "-", with: "/"),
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
        let active = hover ?? (hourly ? hour : selectedDay)
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                legend(english ? "Sessions" : "番茄", rhythm.totals.focusSessionsCompleted, EyePomoTheme.tomato)
                legend(english ? "Breaks" : "眼休", rhythm.totals.eyeBreaksCompleted, EyePomoTheme.teal)
                legend(english ? "Skipped" : "跳过", rhythm.totals.eyeBreaksSkipped, skippedColor)
                Spacer(minLength: 0)
                Picker(english ? "Group by" : "统计方式", selection: $hourly) {
                    Text(english ? "Day" : "按天").tag(false)
                    Text(english ? "Hour" : "按小时").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: english ? 110 : 132)
                .onChange(of: hourly) { _ in hover = nil }
            }
            HStack(spacing: 0) {
                ForEach(bars) { bar in
                    column(bar, maximum: maximum, active: active == bar.id)
                }
            }
            Divider()
            if let bar = bars.first(where: { $0.id == active }) {
                HStack(spacing: 8) {
                    Image(systemName: hourly ? "clock" : "calendar")
                        .foregroundStyle(EyePomoTheme.secondaryText)
                    Text(title(bar)).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text(detail(bar))
                }
                .font(AppFont.font(12))
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
        .padding(18)
        .background(EyePomoTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(EyePomoTheme.border, lineWidth: 0.75))
    }

    private func legend(_ text: String, _ count: Int, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(text).foregroundStyle(EyePomoTheme.secondaryText)
            Text(String(count)).fontWeight(.semibold)
        }
        .font(AppFont.font(13))
        .accessibilityElement(children: .combine)
    }

    private func column(_ bar: Column, maximum: Int, active: Bool) -> some View {
        Button {
            if hourly { selectedHour = bar.id } else { selectedDay = bar.id }
        } label: {
            VStack(spacing: 0) {
                let unit = 72 / CGFloat(maximum)
                // Keep the baseline fixed even when the upper stem is empty.
                VStack(spacing: 0) {
                    stem(bar.sessions, unit: unit, color: EyePomoTheme.tomato)
                }
                .frame(height: 78, alignment: .bottom)
                Rectangle().fill(EyePomoTheme.border).frame(height: 1).padding(.vertical, 4)
                    .overlay {
                        if bar.sessions + bar.completed + bar.skipped == 0 {
                            Circle().fill(skippedColor).frame(width: 4, height: 4)
                        }
                    }
                VStack(spacing: 0) {
                    stem(bar.completed, unit: unit, color: EyePomoTheme.teal)
                    stem(bar.skipped, unit: unit, color: skippedColor)
                }
                .frame(height: 78, alignment: .top)
                Text(hourly && !active && !bar.id.isMultiple(of: 3) ? " " : bar.label)
                    .font(AppFont.font(11, weight: active ? .bold : .medium, design: .rounded))
                    .foregroundStyle(active ? EyePomoTheme.primaryText : EyePomoTheme.secondaryText)
                    .monospacedDigit()
                    .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: hourly ? 5 : 10)
                        .fill(EyePomoTheme.primaryText.opacity(0.055))
                        .padding(.horizontal, hourly ? 1 : 5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hover = bar.id } else if hover == bar.id { hover = nil }
        }
        .accessibilityLabel(title(bar))
        .accessibilityValue(detail(bar))
        .accessibilityAddTraits(active ? .isSelected : [])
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

    private func title(_ bar: Column) -> String {
        if hourly { return "\(bar.label):00 – \(bar.label):59" }
        if bar.id == 6 { return (english ? "Today · " : "今天 · ") + bar.label }
        return bar.label
    }

    private func detail(_ bar: Column) -> String {
        let minutes = bar.minutes.map { english ? "\($0) min   ·   " : "专注 \($0) 分钟   ·   " } ?? ""
        return minutes + (english
            ? "Sessions \(bar.sessions)   ·   Eye breaks \(bar.completed)   ·   Skipped \(bar.skipped)"
            : "番茄 \(bar.sessions)   ·   眼休 \(bar.completed)   ·   跳过 \(bar.skipped)")
    }
}
