#if canImport(FoundationModels)
import Foundation
import FoundationModels

/// Apple's on-device model (Foundation Models), iOS 26 and macOS 26.
///
/// A fresh session for every request: a session keeps its conversation and
/// takes one request at a time, and these requests are independent. The
/// prompts and the shapes of the answers (guided generation) live here, one
/// task per slice of the work; a task not built yet says so rather than
/// answering anything.
@available(iOS 26, macOS 26, *)
struct FoundationLanguageModel: DocumentLanguageModel {
    private var model: SystemLanguageModel { .default }

    /// The documented size of the on-device model's context, for systems that
    /// cannot say (before iOS 26.4 and macOS 26.4).
    static let documentedContextSize = 4_096

    func contextSize() async -> Int {
        if #available(iOS 26.4, macOS 26.4, *) { return model.contextSize }
        return Self.documentedContextSize
    }

    func tokenCount(_ text: String) async -> Int {
        if #available(iOS 26.4, macOS 26.4, *), let counted = try? await model.tokenCount(for: text) { return counted }
        return Self.estimatedTokens(text)
    }

    /// A cautious count where the system cannot give one: a token for every
    /// three characters. English runs nearer four; French and Spanish, with
    /// their accents, nearer three.
    static func estimatedTokens(_ text: String) -> Int {
        (text.count + 2) / 3
    }

    /// Until each task's prompt is built and measured (`tokenCount` of its
    /// instructions and schema), a share that leaves the answer room.
    func reservedTokens(for task: AITask) async -> Int {
        switch task {
        case .summary: 1_100
        case .answer: 800
        case .naming: 450
        case .details: 800
        }
    }

    func supports(_ language: Locale) -> Bool {
        model.supportsLocale(language)
    }

    func summarize(_ request: SummaryRequest) async throws -> [ModelSummaryPoint] {
        throw AIError.failed("summarize is not built yet")
    }

    func answer(_ request: AnswerRequest) async throws -> ModelAnswer {
        throw AIError.failed("answer is not built yet")
    }

    func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion {
        throw AIError.failed("suggestName is not built yet")
    }

    func readDetails(_ request: DetailRequest) async throws -> ModelDetails {
        throw AIError.failed("readDetails is not built yet")
    }

    /// Apple's errors as `AIError`; cancelling stays cancelling.
    static func aiError(_ error: any Error) -> any Error {
        if error is CancellationError || error is AIError { return error }
        if #available(iOS 27, macOS 27, *), let failure = error as? LanguageModelError {
            switch failure {
            case .contextSizeExceeded: return AIError.contextExceeded
            case .guardrailViolation: return AIError.refused
            case .unsupportedLanguageOrLocale: return AIError.unsupportedLanguage
            default: return AIError.failed(String(describing: failure))
            }
        }
        if let failure = error as? LanguageModelSession.GenerationError {
            switch failure {
            case .exceededContextWindowSize: return AIError.contextExceeded
            case .guardrailViolation, .refusal: return AIError.refused
            case .unsupportedLanguageOrLocale: return AIError.unsupportedLanguage
            case .assetsUnavailable: return AIError.unavailable(.modelNotReady)
            default: return AIError.failed(String(describing: failure))
            }
        }
        return AIError.failed(String(describing: error))
    }
}
#endif
