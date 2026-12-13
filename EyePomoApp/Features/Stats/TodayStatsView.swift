import EyePomoCore
import SwiftUI

struct TodayStatsView: View {
    let summary: DailySummary
    let dailyGoal: Int
    let language: SettingsLanguage

    private var isEnglish: Bool { language == .english }
    private var reachedGoal: Bool { summary.focusSessionsCompleted >= max(1, dailyGoal) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isEnglish ? "Today" : "今日统计")
                    .font(AppFont.font(13, weight: .semibold))
                    .foregroundStyle(EyePomoTheme.primaryText)
                Spacer()
                if reachedGoal {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(EyePomoTheme.teal)
                        .accessibilityLabel(isEnglish ? "Daily goal reached" : "已达成每日目标")
                }
                Text((isEnglish ? "Goal " : "目标 ") + "\(summary.focusSessionsCompleted)/\(dailyGoal)")
                    .font(AppFont.font(11, weight: .medium))
                    .foregroundStyle(EyePomoTheme.secondaryText)
                    .monospacedDigit()
            }

            HStack(spacing: 3) {
                let accent = reachedGoal ? EyePomoTheme.teal : EyePomoTheme.tomato
                ForEach(0..<max(1, min(24, dailyGoal)), id: \.self) { index in
                    Capsule().fill(index < summary.focusSessionsCompleted ? accent : EyePomoTheme.border)
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)

            HStack(spacing: 8) {
                stat(isEnglish ? "Sessions" : "番茄", value: "\(summary.focusSessionsCompleted)")
                stat(isEnglish ? "Minutes" : "分钟", value: "\(summary.focusMinutes)")
                stat(isEnglish ? "Breaks" : "眼休", value: "\(summary.eyeBreaksCompleted)")
                stat(isEnglish ? "Skipped" : "跳过", value: "\(summary.eyeBreaksSkipped)")
            }
        }
        .padding(12)
        .background(EyePomoTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(EyePomoTheme.border, lineWidth: 1)
        )
    }

    private func stat(_ title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(AppFont.font(18, weight: .semibold, design: .rounded))
                .foregroundStyle(EyePomoTheme.primaryText)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .font(AppFont.font(11, weight: .medium))
                .foregroundStyle(EyePomoTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
