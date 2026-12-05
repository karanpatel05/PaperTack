#if canImport(FoundationModels)
import Foundation
import FoundationModels
import PaperTackCore

/// Apple's on-device model (Foundation Models), iOS 26 and macOS 26.
///
/// A fresh session for every request: a session keeps its conversation and
/// takes one request at a time, and these requests are independent. The
/// words are `Prompts`'; the shapes of the answers (guided generation) are
/// `GeneratedTypes`'.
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

    /// A cautious count where the system cannot give one (before iOS 26.4 and
    /// macOS 26.4): two tokens for every three characters. Measured with the
    /// system's own count (`PromptTests`), prose runs 3.4 to 3.7 characters a
    /// token, but receipts, invoices and cards only 2.0 to 2.3: figures,
    /// capitals, emails and phone numbers. A token every three characters ran
    /// short on all of those; this stays above every one, at the cost of
    /// sending prose in more parts on those systems.
    static func estimatedTokens(_ text: String) -> Int {
        (text.count * 2 + 2) / 3
    }

    /// The room each task's answer may take, in tokens.
    static func responseTokens(for task: AITask) -> Int {
        switch task {
        case .summary: 600
        case .answer: 300
        case .naming: 120
        case .details: 400
        }
    }

    /// Tokens a request takes besides its passages: its instructions, the
    /// shape of its answer (guided generation puts it in the prompt), the
    /// answer's room, and a margin for the prompt's own words and a folder
    /// list. Measured where the system can count (iOS 26.4, macOS 26.4);
    /// estimated before.
    func reservedTokens(for task: AITask) async -> Int {
        let margin = task == .naming ? 200 : 80
        let response = Self.responseTokens(for: task)
        if #available(iOS 26.4, macOS 26.4, *) {
            let instructions = Self.sampleInstructions(for: task)
            if let counted = try? await model.tokenCount(for: Instructions(instructions)),
               let schema = try? await model.tokenCount(for: Self.schema(for: task)) {
                return counted + schema + response + margin
            }
        }
        return Self.estimatedReserve(for: task) + response + margin
    }

    /// Instructions and schema, estimated, where nothing can be counted.
    static func estimatedReserve(for task: AITask) -> Int {
        switch task {
        case .summary: 300
        case .answer: 250
        case .naming: 250
        case .details: 600
        }
    }

    static func sampleInstructions(for task: AITask) -> String {
        let english = Locale(identifier: "en_US")
        switch task {
        case .summary: return Prompts.summaryInstructions(SummaryRequest(source: .document, passages: [], language: english, maximumPoints: 7))
        case .answer: return Prompts.answerInstructions(AnswerRequest(question: "", passages: [], language: english))
        case .naming: return Prompts.nameInstructions(NameRequest(passages: [], currentName: "", folders: [], labels: ItemColor.allCases.map(\.rawValue), language: english))
        case .details: return Prompts.detailInstructions(DetailRequest(passages: [], language: english))
        }
    }

    static func schema(for task: AITask) -> GenerationSchema {
        switch task {
        case .summary: GeneratedSummary.generationSchema
        case .answer: GeneratedAnswer.generationSchema
        case .naming: GeneratedName.generationSchema
        case .details: GeneratedDetails.generationSchema
        }
    }

    func supports(_ language: Locale) -> Bool {
        model.supportsLocale(language)
    }

    func summarize(_ request: SummaryRequest) async throws -> [ModelSummaryPoint] {
        let summary = try await generate(GeneratedSummary.self, instructions: Prompts.summaryInstructions(request),
                                         prompt: Prompts.summaryPrompt(request), task: .summary)
        return Prompts.points(texts: summary.points.map(\.text), sources: summary.points.map(\.parts), maximum: request.maximumPoints)
    }

    func answer(_ request: AnswerRequest) async throws -> ModelAnswer {
        let answer = try await generate(GeneratedAnswer.self, instructions: Prompts.answerInstructions(request),
                                        prompt: Prompts.answerPrompt(request), task: .answer)
        return ModelAnswer(found: answer.answered, text: answer.answer, labels: answer.pages)
    }

    func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion {
        let name = try await generate(GeneratedName.self, instructions: Prompts.nameInstructions(request),
                                      prompt: Prompts.namePrompt(request), task: .naming)
        return ModelNameSuggestion(title: name.title, folder: Prompts.optional(name.folder), label: Prompts.optional(name.label))
    }

    func readDetails(_ request: DetailRequest) async throws -> ModelDetails {
        let details = try await generate(GeneratedDetails.self, instructions: Prompts.detailInstructions(request),
                                         prompt: Prompts.detailPrompt(request), task: .details)
        guard let kind = Prompts.kind(details.kind) else { return ModelDetails(kind: nil) }
        return ModelDetails(kind: kind, values: Prompts.values(details.fields))
    }

    /// One request in a fresh session, the most likely answer each time
    /// (greedy), so the same text gives the same answer.
    private func generate<T: Generable>(_ type: T.Type, instructions: String, prompt: String, task: AITask) async throws -> T {
        let session = LanguageModelSession(model: model, instructions: instructions)
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: Self.responseTokens(for: task))
        do {
            return try await session.respond(to: prompt, generating: T.self, options: options).content
        } catch {
            throw Self.aiError(error)
        }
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
