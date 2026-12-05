import Foundation
import PaperTackCore
@testable import PaperTackAI

/// A language model for tests: it records every request, counts tokens by a
/// fixed rule, and answers with whatever a test scripts, including the wrong
/// things a real model can say (a page it was not given, a folder that does
/// not exist, a value that is not in the text), so the engines' checks are
/// what the tests exercise.
final class FakeLanguageModel: DocumentLanguageModel, @unchecked Sendable {
    private let lock = NSLock()

    var context = 4_096
    var reserved: [AITask: Int] = [.summary: 1_100, .answer: 800, .naming: 450, .details: 800]
    var languages: Set<String> = ["en", "fr", "es"]

    var onSummarize: (SummaryRequest) throws -> [ModelSummaryPoint] = { _ in [] }
    var onAnswer: (AnswerRequest) throws -> ModelAnswer = { _ in ModelAnswer(found: false, text: "", labels: []) }
    var onName: (NameRequest) throws -> ModelNameSuggestion = { ModelNameSuggestion(title: $0.currentName) }
    var onDetails: (DetailRequest) throws -> ModelDetails = { _ in ModelDetails(kind: nil) }

    private var _summaries: [SummaryRequest] = []
    private var _answers: [AnswerRequest] = []
    private var _names: [NameRequest] = []
    private var _details: [DetailRequest] = []
    var summaries: [SummaryRequest] { lock.withLock { _summaries } }
    var answers: [AnswerRequest] { lock.withLock { _answers } }
    var names: [NameRequest] { lock.withLock { _names } }
    var details: [DetailRequest] { lock.withLock { _details } }

    /// A token for every word, so budgets in tests are easy to reason about.
    static func tokens(_ text: String) -> Int {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" }).count
    }

    func contextSize() async -> Int { context }
    func tokenCount(_ text: String) async -> Int { Self.tokens(text) }
    func reservedTokens(for task: AITask) async -> Int { reserved[task] ?? 0 }
    func supports(_ language: Locale) -> Bool { languages.contains(language.language.languageCode?.identifier ?? "") }

    func summarize(_ request: SummaryRequest) async throws -> [ModelSummaryPoint] {
        lock.withLock { _summaries.append(request) }
        return try onSummarize(request)
    }

    func answer(_ request: AnswerRequest) async throws -> ModelAnswer {
        lock.withLock { _answers.append(request) }
        return try onAnswer(request)
    }

    func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion {
        lock.withLock { _names.append(request) }
        return try onName(request)
    }

    func readDetails(_ request: DetailRequest) async throws -> ModelDetails {
        lock.withLock { _details.append(request) }
        return try onDetails(request)
    }
}
