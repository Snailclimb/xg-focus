import XGFocusCore
import SwiftUI

struct TodayStatsView: View {
    let summary: DailySummary
    let dailyGoal: Int
    let language: SettingsLanguage
    let showReview: () -> Void

    private var isEnglish: Bool { language == .english }
    private var reachedGoal: Bool { summary.focusSessionsCompleted >= max(1, dailyGoal) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(isEnglish ? "Today" : "今日")
                    .font(AppFont.font(13, weight: .semibold))
                if reachedGoal {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(XGFocusTheme.tealInk)
                        .accessibilityLabel(isEnglish ? "Daily goal reached" : "已达成每日目标")
                }
                Text((isEnglish ? "Goal " : "目标 ") + "\(summary.focusSessionsCompleted)/\(dailyGoal)")
                    .font(AppFont.font(11, weight: .medium))
                    .foregroundStyle(XGFocusTheme.secondaryText)
                    .monospacedDigit()
                Spacer(minLength: 2)
                Button(action: showReview) {
                    HStack(spacing: 4) {
                        Text(isEnglish ? "7-day review" : "7 天回顾")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .font(AppFont.font(12, weight: .medium))
                    .foregroundStyle(XGFocusTheme.tealInk)
                    .frame(minHeight: 25)
                    .padding(.horizontal, 5)
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.trailing, -5)
            }
            HStack(spacing: dailyGoal > 14 ? 2 : 4) {
                let accent = reachedGoal ? XGFocusTheme.teal : XGFocusTheme.tomato
                ForEach(0..<max(1, min(24, dailyGoal)), id: \.self) { index in
                    Capsule().fill(index < summary.focusSessionsCompleted ? accent : XGFocusTheme.border)
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
            HStack(spacing: 0) {
                stat(isEnglish ? "Sessions" : "番茄", summary.focusSessionsCompleted)
                separator
                stat(isEnglish ? "Minutes" : "分钟", summary.focusMinutes)
                separator
                stat(isEnglish ? "Breaks" : "眼休", summary.eyeBreaksCompleted)
                separator
                stat(isEnglish ? "Skipped" : "跳过", summary.eyeBreaksSkipped)
            }
            .padding(.top, 2)
        }
        .padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(XGFocusTheme.border).frame(height: 0.75) }
    }

    private var separator: some View {
        Rectangle().fill(XGFocusTheme.border).frame(width: 0.75, height: 24)
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(AppFont.font(20, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(title)
                .font(AppFont.font(11, weight: .medium))
                .foregroundStyle(XGFocusTheme.secondaryText)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(String(value))
    }
}
