import AppKit
import EyePomoCore
import SwiftUI

/// Keep a note only while the numbers behind its own question still match.
struct ReviewNote {
    let question: ReviewQuestion
    let brief: ReviewBrief
    let text: String

    func matches(_ rhythm: WeeklyRhythm, language: SettingsLanguage) -> Bool {
        brief == ReviewBrief(rhythm: rhythm, question: question, english: language == .english)
    }
}

struct ReviewAssistantSheet: View {
    let rhythm: WeeklyRhythm
    let language: SettingsLanguage
    @Binding var note: ReviewNote?
    @Environment(\.dismiss) private var dismiss

    @State private var question: ReviewQuestion = .tomorrow
    @State private var destinations: [ReviewDestination] = []
    @State private var engine = OnDeviceReview()
    @State private var status: OnDeviceReview.Availability?
    @State private var request: ReviewBrief?
    @State private var feedback: String?

    private var english: Bool { language == .english }
    private func t(_ zh: String, _ en: String) -> String { english ? en : zh }
    private var brief: ReviewBrief? { ReviewBrief(rhythm: rhythm, question: question, english: english) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(t("AI 复盘", "AI review"), systemImage: "sparkles")
                    .font(AppFont.font(20, weight: .semibold))
                Spacer()
                Button(t("关闭", "Close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            Picker(t("复盘主题", "Review topic"), selection: $question) {
                Text(t("安排明天", "Plan tomorrow")).tag(ReviewQuestion.tomorrow)
                Text(t("专注时段", "Focus times")).tag(ReviewQuestion.focus)
                Text(t("眼休习惯", "Eye breaks")).tag(ReviewQuestion.eyeBreaks)
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(t("完整提示词", "Full prompt")).fontWeight(.semibold)
                    Label(t("仅含汇总，已省略日期", "Totals only, dates omitted"), systemImage: "lock")
                        .foregroundStyle(EyePomoTheme.secondaryText)
                    Spacer()
                    Button {
                        if let brief { copy(brief) }
                    } label: {
                        Label(t("复制", "Copy"), systemImage: "doc.on.doc")
                    }
                    .disabled(brief == nil || request != nil)
                }
                .font(AppFont.font(12))
                ScrollView {
                    Text(verbatim: brief?.text ?? t("这个主题还没有记录，请换一个主题。", "No activity for this topic yet. Choose another topic."))
                        .font(AppFont.font(13))
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                .frame(height: 236)
                .background(EyePomoTheme.cardBackground, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(EyePomoTheme.border))
                .id(question)
            }

            HStack(spacing: 8) {
                Image(systemName: "cpu")
                Text(engineMessage).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if request != nil {
                    ProgressView().controlSize(.small)
                    Button(t("取消", "Cancel")) { request = nil }
                } else if status == .available {
                    Button(t("在本机生成", "Generate on Mac")) {
                        feedback = nil
                        request = brief
                    }
                    .disabled(brief == nil)
                    .buttonStyle(.borderedProminent)
                } else if status == .preparing || status == .disabled {
                    Button(t("重新检查", "Check again")) {
                        Task { status = await engine.availability(language: language) }
                    }
                }
            }
            .font(AppFont.font(12))
            .foregroundStyle(EyePomoTheme.secondaryText)

            if !destinations.isEmpty {
                Divider()
                Text(t("复制提示词并打开", "Copy prompt and open"))
                    .font(AppFont.font(12, weight: .semibold))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { appButtons }.fixedSize()
                    Menu(t("选择应用…", "Choose app…")) { appButtons }
                }
                .disabled(brief == nil || request != nil)
            }
            Text(feedback ?? t("由你粘贴和发送。其他 AI 工具可能联网。", "You choose when to paste and send. Other AI tools may go online."))
                .font(AppFont.font(12))
                .foregroundStyle(feedback == nil ? EyePomoTheme.secondaryText : EyePomoTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 550)
        .background(EyePomoTheme.panelBackground)
        .task {
            destinations = ReviewDestination.installed()
            status = await engine.availability(language: language)
        }
        .onChange(of: brief) { _ in
            request = nil
            feedback = nil
        }
        .task(id: request) {
            guard let request else { return }
            do {
                let answer = try await engine.generate(prompt: request.text, language: language)
                try Task.checkCancellation()
                guard request == self.request, request == brief else { return }
                note = ReviewNote(question: question, brief: request, text: answer)
                dismiss()
            } catch {
                guard !Task.isCancelled else { return }
                let latest = await engine.availability(language: language)
                guard !Task.isCancelled else { return }
                status = latest
                self.request = nil
                feedback = t("这次未能生成建议。可以重试或复制提示词。", "No note was generated. Try again or copy the prompt.")
            }
        }
    }

    private var appButtons: some View {
        ForEach(destinations, id: \.url) { app in
            Button {
                if let brief { copy(brief, opening: app) }
            } label: {
                HStack(spacing: 5) {
                    Image(nsImage: app.icon).resizable().frame(width: 21, height: 21)
                    Text(app.name)
                    Image(systemName: "arrow.up.right").font(.system(size: 9))
                        .foregroundStyle(EyePomoTheme.secondaryText)
                }
            }
            .buttonStyle(SecondaryPanelButtonStyle())
        }
    }

    private var engineMessage: String {
        switch status {
        case nil: return t("正在检查本机模型…", "Checking on-device model…")
        case .available: return t("Apple 设备端模型 · 结果仅留在本次回顾，可随 Markdown 导出。", "Apple on-device model. Notes last until the review closes and can be exported.")
        case .unsupported: return t("这台 Mac 暂时无法使用 Apple 设备端模型。", "Apple’s on-device model is unavailable on this Mac.")
        case .disabled: return t("启用 Apple Intelligence 后可在本机生成。", "Enable Apple Intelligence to generate a note on this Mac.")
        case .preparing: return t("Apple 设备端模型正在准备中，请稍后再试。", "Apple’s on-device model is getting ready. Try again later.")
        case .unsupportedLanguage: return t("设备端模型暂不支持当前语言。", "The on-device model doesn’t support this language.")
        }
    }

    private func copy(_ brief: ReviewBrief, opening app: ReviewDestination? = nil) {
        let pasteboard = NSPasteboard.general
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        guard pasteboard.setString(brief.text, forType: .string) else {
            feedback = t("复制失败，请选择上面的文字手动复制。", "Couldn’t copy. Select the prompt above to copy manually.")
            return
        }
        feedback = t("已复制。按 ⌘V 粘贴，再决定是否发送。", "Copied. Press ⌘V to paste, then decide whether to send.")
        guard let app else { return }
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: app.url, configuration: .init())
            } catch {
                if brief == self.brief {
                    feedback = t("提示词已复制，请手动打开 \(app.name)。", "Prompt copied. Please open \(app.name) manually.")
                }
            }
        }
    }
}

private struct ReviewDestination {
    let name: String
    let url: URL
    let icon: NSImage

    @MainActor
    static func installed() -> [ReviewDestination] {
        let ids = ["com.openai.chat", "com.openai.codex", "com.anthropic.claudefordesktop", "com.deepseek.dsh"]
        return ids.compactMap { id in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
            return ReviewDestination(name: url.deletingPathExtension().lastPathComponent, url: url,
                                     icon: NSWorkspace.shared.icon(forFile: url.path))
        }
    }
}
