import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// A fresh, tool-free session keeps each review independent of earlier weeks.
actor OnDeviceReview {
    enum Availability: Equatable, Sendable {
        case available, unsupported, disabled, preparing, unsupportedLanguage
    }

    enum ReviewError: Error, Equatable {
        case unavailable(Availability)
        case invalidPrompt
        case invalidResponse
    }

    func availability(language: SettingsLanguage) -> Availability {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            let model = SystemLanguageModel.default
            switch model.availability {
            case .available:
                let locale = Locale(identifier: language == .chinese ? "zh-Hans" : "en")
                return model.supportsLocale(locale) ? .available : .unsupportedLanguage
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return .unsupported
                case .appleIntelligenceNotEnabled: return .disabled
                case .modelNotReady: return .preparing
                @unknown default: return .unsupported
                }
            }
        }
        #endif
        return .unsupported
    }

    func generate(prompt: String, language: SettingsLanguage) async throws -> String {
        try Task.checkCancellation()
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReviewError.invalidPrompt
        }
        let status = availability(language: language)
        guard status == .available else { throw ReviewError.unavailable(status) }

        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            let session = LanguageModelSession(
                model: SystemLanguageModel.default,
                instructions: Self.instructions(language: language)
            )
            let response = try await session.respond(
                to: prompt,
                generating: WeeklyNote.self,
                options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 256)
            )
            try Task.checkCancellation()
            return try Self.validatedText(
                observation: response.content.observation,
                action: response.content.action,
                language: language
            )
        }
        #endif
        throw ReviewError.unavailable(.unsupported)
    }

    private static func instructions(language: SettingsLanguage) -> String {
        switch language {
        case .chinese:
            """
            用简体中文写一条温和的专注与眼休回顾。只依据给出的汇总数据，写一句具体观察，再写一句明天可以试的小行动。
            数据不足时说明局限。不要猜测原因、情绪、身体状况或给出医疗建议。不要要求改变设置或声称已经操作。
            每句不超过 60 字，直接写正文，不加标题、链接或排版标记。
            """
        case .english:
            """
            Write a gentle review of focus and eye breaks in English. Use only the supplied summary.
            Give one concrete observation and one optional, practical step to try tomorrow. Acknowledge limited evidence.
            Avoid speculation, health claims, medical advice, changes to settings and claims of actions taken.
            Use one sentence per field, at most 25 words each. Plain text only, without headings, links or formatting.
            """
        }
    }

    static func validatedText(observation: String, action: String, language: SettingsLanguage) throws -> String {
        let lines = [observation, action].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let limit = language == .chinese ? 90 : 200
        let forbidden = CharacterSet.controlCharacters.union(.newlines)
            .union(CharacterSet(charactersIn: "`*#<>[]"))
        for line in lines {
            guard !line.isEmpty, line.count <= limit,
                  line.rangeOfCharacter(from: forbidden) == nil,
                  !line.contains("://"), !line.localizedCaseInsensitiveContains("www.") else {
                throw ReviewError.invalidResponse
            }
        }
        return lines.joined(separator: "\n")
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
private struct WeeklyNote {
    @Guide(description: "One specific observation grounded in the provided totals.")
    var observation: String

    @Guide(description: "One small, optional action to try tomorrow.")
    var action: String
}
#endif
