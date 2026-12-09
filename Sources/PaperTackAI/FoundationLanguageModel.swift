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
    /// cannot say (before iOS 26.4 and macOS 26.4) and for a size reported
    /// too small to be true.
    static let documentedContextSize = 4_096
    /// Below this a reported size is no size. The iOS 27.0 simulator reports
    /// 0 at times on the first read in a process, while its model answers
    /// (2026-12-07: twice, once with a request answered in 3 s right after;
    /// 4,096 in other processes). A budget built on 0 refuses every request
    /// as too long before anything is sent, so the model is never asked and
    /// Summarize "couldn't finish" every time: one bad reading must not do
    /// that.
    static let smallestBelievableContext = 1_024

    func contextSize() async -> Int {
        if #available(iOS 26.4, macOS 26.4, *) {
            let reported = model.contextSize
            if reported < Self.smallestBelievableContext {
                EngineSupport.log.notice("The system reported a context of \(reported, privacy: .public) tokens; using \(Self.documentedContextSize, privacy: .public)")
            }
            return Self.believable(reported)
        }
        return Self.documentedContextSize
    }

    /// `reported`, or the documented size when it is too small to be true. A
    /// size too large for the model costs nothing worse than its own "too
    /// long", which the engines answer by sending the text in halves.
    static func believable(_ reported: Int) -> Int {
        reported >= smallestBelievableContext ? reported : documentedContextSize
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
        try await EngineSupport.withWatchdog(idle: Self.requestIdleLimit, total: Self.requestDeadline) { alive in
            let partial = Latest<GeneratedSummary.PartiallyGenerated>()
            do {
                let summary = try await generate(GeneratedSummary.self, instructions: Prompts.summaryInstructions(request),
                                                 prompt: Prompts.summaryPrompt(request), retry: Prompts.summaryPrompt(request, namingLanguage: true),
                                                 task: .summary, language: request.language,
                                                 alive: alive, partial: { partial.set($0) })
                return Prompts.points(texts: summary.points.map(\.text), sources: summary.points.map(\.parts), maximum: request.maximumPoints)
            } catch AIError.failed(let reason) {
                // An answer cut or unreadable at its end still has its first
                // points whole (the 26.x model on a 20-page Spanish diary,
                // 2026-12-07): those are kept, never thrown away with it.
                let kept = Self.wholePoints(partial.get(), maximum: request.maximumPoints)
                guard !kept.isEmpty else { throw AIError.failed(reason) }
                EngineSupport.log.notice("A summary's answer was cut; \(kept.count, privacy: .public) whole points kept")
                return kept
            }
        }
    }

    /// The points of a partly written summary that have their text and at
    /// least one part number.
    static func wholePoints(_ partial: GeneratedSummary.PartiallyGenerated?, maximum: Int) -> [ModelSummaryPoint] {
        let points = (partial?.points ?? []).compactMap { point -> (String, [Int])? in
            guard let text = point.text, let parts = point.parts, !parts.isEmpty else { return nil }
            return (text, parts)
        }
        return Prompts.points(texts: points.map(\.0), sources: points.map(\.1), maximum: maximum)
    }

    func answer(_ request: AnswerRequest) async throws -> ModelAnswer {
        try await EngineSupport.withWatchdog(idle: Self.requestIdleLimit, total: Self.requestDeadline) { alive in
            let answer = try await generate(GeneratedAnswer.self, instructions: Prompts.answerInstructions(request),
                                            prompt: Prompts.answerPrompt(request), retry: Prompts.answerPrompt(request, namingLanguage: true), task: .answer, language: request.language, alive: alive)
            return ModelAnswer(found: answer.answered, text: answer.answer, labels: answer.pages)
        }
    }

    func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion {
        try await EngineSupport.withWatchdog(idle: Self.requestIdleLimit, total: Self.requestDeadline) { alive in
            let name = try await generate(GeneratedName.self, instructions: Prompts.nameInstructions(request),
                                          prompt: Prompts.namePrompt(request), retry: Prompts.namePrompt(request, namingLanguage: true), task: .naming, language: request.language, alive: alive)
            return ModelNameSuggestion(title: name.title)
        }
    }

    func readDetails(_ request: DetailRequest) async throws -> ModelDetails {
        try await EngineSupport.withWatchdog(idle: Self.requestIdleLimit, total: Self.requestDeadline) { alive in
            let details = try await generate(GeneratedDetails.self, instructions: Prompts.detailInstructions(request),
                                             prompt: Prompts.detailPrompt(request), retry: Prompts.detailPrompt(request, namingLanguage: true), task: .details, language: request.language, alive: alive)
            guard let kind = Prompts.kind(details.kind) else { return ModelDetails(kind: nil) }
            return ModelDetails(kind: kind, values: Prompts.values(details.fields))
        }
    }

    /// A request is given up when the model has written nothing new for
    /// this long, or has taken `requestDeadline` in all, so a model that
    /// stops answering cannot leave a screen waiting for ever. One still
    /// writing is not cut off: a fixed 120 s cut off a Spanish summary on the
    /// iOS 27.0 simulator under load (2026-12-07; the same summary took 18 to
    /// 48 s from run to run). A request can also wait its turn behind
    /// another app's before its first word: 60 s gave one up that answered
    /// at once when asked again.
    static let requestIdleLimit: Duration = .seconds(120)
    static let requestDeadline: Duration = .seconds(300)

    /// One request in a fresh session, the most likely answer each time
    /// (greedy), so the same text gives the same answer.
    /// The answer is streamed so the watchdog sees it being written: each
    /// part of it that arrives counts as progress, and the last is the whole.
    ///
    /// When the system refuses the request as "unsupported language" though
    /// it lists the language, it is asked once more with `retry`, the same
    /// prompt with the text's language named. Requests that are answered
    /// keep the prompt they were measured with.
    private func generate<T: Generable>(_ type: T.Type, instructions: String, prompt: String, retry: String? = nil, task: AITask,
                                        language: Locale, alive: @escaping @Sendable () -> Void,
                                        partial: ((T.PartiallyGenerated) -> Void)? = nil) async throws -> T {
        let session = LanguageModelSession(model: model, instructions: instructions)
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: Self.responseTokens(for: task))
        do {
            var last: GeneratedContent?
            for try await snapshot in session.streamResponse(to: prompt, generating: T.self, options: options) {
                last = snapshot.rawContent
                partial?(snapshot.content)
                alive()
            }
            guard let last else { throw AIError.failed("the model gave nothing") }
            return try T(last)
        } catch let error as AIError {
            throw error
        } catch {
            EngineSupport.log.error("A \(String(describing: task), privacy: .public) request failed: \(Self.chain(error), privacy: .public): \(String(describing: error), privacy: .private)")
            let failure = Self.aiError(error)
            if let retry, Self.triesAgainNamingTheLanguage(after: failure, prompt: prompt, retry: retry,
                                                           languageListed: model.supportsLocale(language)) {
                EngineSupport.log.notice("Asking again with the text's language named.")
                return try await generate(type, instructions: instructions, prompt: retry, task: task, language: language, alive: alive,
                                          partial: partial)
            }
            throw Self.refined(failure, languageListed: model.supportsLocale(language))
        }
    }

    /// An error's domain and code, then its underlying errors', for the log:
    /// "…GenerationError -1 < com.apple.SensitiveContentAnalysisML 15 <
    /// ModelManagerServices.ModelManagerError 1026". Codes only, no text.
    static func chain(_ error: any Error) -> String {
        var parts: [String] = []
        var queue: [NSError] = [error as NSError]
        while !queue.isEmpty, parts.count < 8 {
            let next = queue.removeFirst()
            parts.append("\(next.domain) \(next.code)")
            queue += next.userInfo[NSMultipleUnderlyingErrorsKey] as? [NSError] ?? []
            if let underlying = next.userInfo[NSUnderlyingErrorKey] as? NSError { queue.append(underlying) }
        }
        return parts.joined(separator: " < ")
    }

    /// "Unsupported language" for a language the system lists as supported
    /// is the system declining this text, not the person's language: its
    /// language check refused short, name-heavy pages (an English receipt,
    /// an English invoice; 2026-12-07) and the iOS 26.5 simulator with its
    /// model's assets missing. "The on-device model declined to read this
    /// document" is what the screens then say: trying again won't help, and
    /// "this language isn't supported" or "not ready" would be untrue.
    static func refined(_ error: any Error, languageListed: Bool) -> any Error {
        if languageListed, error as? AIError == .unsupportedLanguage { return AIError.refused }
        return error
    }

    /// Whether a request the system refused as "unsupported language" is
    /// asked once more with its text's language named: only for a language
    /// the system lists, and only when naming it changes the prompt (an
    /// English page names it from the start).
    static func triesAgainNamingTheLanguage(after error: any Error, prompt: String, retry: String, languageListed: Bool) -> Bool {
        languageListed && retry != prompt && error as? AIError == .unsupportedLanguage
    }

    /// Apple's errors as `AIError`; cancelling stays cancelling.
    static func aiError(_ error: any Error) -> any Error {
        if error is CancellationError || error is AIError { return error }
        if #available(iOS 27, macOS 27, *) {
            if let failure = error as? LanguageModelError {
                switch failure {
                case .contextSizeExceeded: return AIError.contextExceeded
                case .guardrailViolation, .refusal: return AIError.refused
                case .unsupportedLanguageOrLocale: return AIError.unsupportedLanguage
                // Rate limits, time-outs, unsupported guides or capabilities:
                // "couldn't finish", with the system's words for the logs.
                default: return AIError.failed(String(describing: failure))
                }
            }
            if let failure = error as? SystemLanguageModel.Error, case .assetsUnavailable = failure {
                return AIError.unavailable(.modelNotReady)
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
/// The latest value handed in, kept across the stream for when it fails.
final class Latest<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value?
    func set(_ new: Value) { lock.withLock { value = new } }
    func get() -> Value? { lock.withLock { value } }
}
#endif
