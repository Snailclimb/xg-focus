import Foundation

public enum ReviewQuestion: CaseIterable, Sendable {
    case tomorrow, focus, eyeBreaks
}

/// The only input for an AI review. It deliberately has no access to raw events,
/// file paths, device settings, session IDs or calendar dates.
public struct ReviewBrief: Sendable, Equatable {
    public let text: String

    public init?(rhythm: WeeklyRhythm, question: ReviewQuestion, english: Bool) {
        let focus = question != .eyeBreaks
        let eyes = question != .focus
        let total = rhythm.totals
        guard (focus && total.focusSessionsCompleted > 0) ||
                (eyes && total.eyeBreaksCompleted + total.eyeBreaksSkipped > 0) else { return nil }

        func t(_ zh: String, _ en: String) -> String { english ? en : zh }
        let questionText: String = switch question {
        case .tomorrow:
            t("明天的第一轮专注和眼休，可以怎样安排？", "How could I plan my first focus session and eye break tomorrow?")
        case .focus:
            t("我在哪些时段完成的番茄较多？下一轮可以怎么试？", "When did I finish more focus sessions? What could I try next?")
        case .eyeBreaks:
            t("哪些时段跳过眼休的次数较多？怎样让下一次眼休更容易做到？", "When did I skip more eye breaks? How could I make the next break easier to take?")
        }
        var lines = [
            questionText,
            t("请用中文给出一条有数字依据的观察和一个小建议。数据不足时直说，避免推测原因、健康状况或效率。",
              "Give one observation backed by a number and one small suggestion. Acknowledge limited data. Avoid assumptions about causes, health or productivity."),
            "",
            t("最近 7 天，按日期先后排列，最后一列是尚未结束的今天。0 表示该项没有记录。",
              "Last 7 days, oldest first. Today is still in progress. Zero means no recorded events.")
        ]

        func row(_ label: String, _ values: [Int]) -> String {
            label + "  " + values.map(String.init).joined(separator: " · ")
        }

        if focus {
            lines.append(row(t("完成番茄", "Completed sessions"), rhythm.days.map(\.focusSessionsCompleted)))
            lines.append(row(t("专注分钟", "Focus minutes"), rhythm.days.map(\.focusMinutes)))
            if let pattern = rhythm.firstFocus { lines.append(pattern.summary(english: english)) }
        }
        if eyes {
            lines.append(row(t("完成眼休", "Completed eye breaks"), rhythm.days.map(\.eyeBreaksCompleted)))
            lines.append(row(t("跳过眼休", "Skipped eye breaks"), rhythm.days.map(\.eyeBreaksSkipped)))
        }

        lines.append("")
        lines.append(t("各小时合计，按完成或跳过的本地时间统计，省略无记录的时段。",
                       "Hourly totals by local completion or skip time. Empty hours omitted."))
        func hourly(_ label: String, _ field: KeyPath<WeeklyRhythm.Hour, Int>) {
            let values = rhythm.hours.filter { $0[keyPath: field] > 0 }.map {
                String(format: "%02d", $0.hour) + (english ? "h × " : "时 × ") + String($0[keyPath: field])
            }
            if !values.isEmpty { lines.append(label + "  " + values.joined(separator: " · ")) }
        }
        if focus { hourly(t("完成番茄", "Completed sessions"), \.focusSessions) }
        if eyes {
            hourly(t("完成眼休", "Completed eye breaks"), \.eyeBreaksCompleted)
            hourly(t("跳过眼休", "Skipped eye breaks"), \.eyeBreaksSkipped)
        }
        self.text = lines.joined(separator: "\n")
    }
}

public extension FirstFocusPattern {
    var windowLabel: String {
        let start = windowStartMinute
        let end = start + 60
        return String(format: "%02d:%02d–%02d:%02d", start / 60, start % 60, end / 60, end % 60)
    }

    func summary(english: Bool) -> String {
        english
            ? "On \(matchedDays) of \(sampleDays) days with matched sessions, the first completed session started at \(windowLabel). Median duration in that window was \(durationMinutes) min."
            : "在能匹配开始和完成记录的 \(sampleDays) 天中，\(matchedDays) 天的首个完整番茄在 \(windowLabel) 开始，这些番茄的时长中位数为 \(durationMinutes) 分钟。"
    }
}

public extension WeeklyRhythm {
    /// A factual offline observation. A single active day cannot establish a weekly pattern.
    enum Observation: Equatable, Sendable {
        case empty
        case firstDay
        case skipped(hour: Int, count: Int)
        case focused(hour: Int, count: Int)
        case eyeBreaks(completed: Int, skipped: Int)
        case recordedDays(Int)
    }

    var observation: Observation {
        guard hasData else { return .empty }
        guard activeDays > 1 else { return .firstDay }
        if let hour = peakSkipHour {
            return .skipped(hour: hour, count: hours[hour].eyeBreaksSkipped)
        }
        if let hour = peakFocusHour {
            return .focused(hour: hour, count: hours[hour].focusSessions)
        }
        if totals.eyeBreaksCompleted + totals.eyeBreaksSkipped > 0 {
            return .eyeBreaks(completed: totals.eyeBreaksCompleted, skipped: totals.eyeBreaksSkipped)
        }
        return .recordedDays(activeDays)
    }

    func markdown(english: Bool, note: String? = nil) -> String {
        let total = totals
        var lines = [
            english ? "# XG Focus · Seven-day review" : "# XG Focus · 7 天回顾",
            "",
            english
                ? "\(total.focusMinutes) focus minutes · \(total.focusSessionsCompleted) sessions · \(total.eyeBreaksCompleted) eye breaks · \(total.eyeBreaksSkipped) skipped"
                : "专注 \(total.focusMinutes) 分钟，完成 \(total.focusSessionsCompleted) 个番茄，完成 \(total.eyeBreaksCompleted) 次眼休，跳过 \(total.eyeBreaksSkipped) 次。",
            "",
            english ? "| Date | Sessions | Focus minutes | Eye breaks | Skipped |" : "| 日期 | 番茄 | 专注分钟 | 眼休 | 跳过 |",
            "| --- | ---: | ---: | ---: | ---: |"
        ]
        for day in days {
            lines.append("| \(day.dayKey) | \(day.focusSessionsCompleted) | \(day.focusMinutes) | \(day.eyeBreaksCompleted) | \(day.eyeBreaksSkipped) |")
        }
        if let firstFocus {
            lines += ["", english ? "## First session" : "## 首轮专注", "", firstFocus.summary(english: english)]
        }
        if let note, !note.isEmpty {
            lines += ["", english ? "## On-device AI note" : "## 设备端 AI 建议", ""]
            lines += note.split(separator: "\n").map { "> " + $0 }
        }
        lines += ["", english ? "## By local hour" : "## 分时统计", "",
                  english ? "| Hour | Sessions | Eye breaks | Skipped |" : "| 时段 | 番茄 | 眼休 | 跳过 |",
                  "| --- | ---: | ---: | ---: |"]
        for h in hours where h.focusSessions + h.eyeBreaksCompleted + h.eyeBreaksSkipped > 0 {
            lines.append("| \(String(format: "%02d", h.hour)):00 | \(h.focusSessions) | \(h.eyeBreaksCompleted) | \(h.eyeBreaksSkipped) |")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
