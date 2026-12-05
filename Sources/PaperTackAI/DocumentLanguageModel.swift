import Foundation
import PaperTackCore

/// What the AI engines ask of a language model, task by task.
///
/// The engines above this split documents to fit, number the passages, check
/// what comes back (citations, folders, values against the text) and drop
/// what does not hold. A model behind it only answers. Apple's on-device
/// model is `FoundationLanguageModel`, with its prompts and guided generation
/// inside it. Tests use a fake, and debug builds can run a scripted one
/// (`DebugAI`): no fabricated output ever reaches a release build.
///
/// Every request is independent: no conversation is kept between them.
public protocol DocumentLanguageModel: Sendable {
    /// Tokens one request can hold: its instructions, its text and its answer
    /// together.
    func contextSize() async -> Int
    /// Tokens `text` takes in a request: counted where the system can, a
    /// cautious estimate where it cannot.
    func tokenCount(_ text: String) async -> Int
    /// Tokens a task takes besides its passages: its instructions, the shape
    /// of its answer, and room for the answer itself.
    func reservedTokens(for task: AITask) async -> Int
    /// Whether answers can be given in `language`.
    func supports(_ language: Locale) -> Bool

    func summarize(_ request: SummaryRequest) async throws -> [ModelSummaryPoint]
    func answer(_ request: AnswerRequest) async throws -> ModelAnswer
    func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion
    func readDetails(_ request: DetailRequest) async throws -> ModelDetails
}

/// The kinds of request, for budgeting.
public enum AITask: Sendable, CaseIterable {
    case summary, answer, naming, details
}

/// A numbered piece of text in a request. For a document the number is its
/// page's; for a recording's transcript, its stretch of time's. A model cites
/// passages by these numbers, and only numbers it was given count.
public struct Passage: Hashable, Sendable {
    public var label: Int
    public var text: String

    public init(label: Int, text: String) {
        self.label = label
        self.text = text
    }
}

public struct SummaryRequest: Sendable {
    public enum Source: Sendable { case document, transcript }
    public var source: Source
    public var passages: [Passage]
    public var language: Locale
    /// At most this many points.
    public var maximumPoints: Int

    public init(source: Source, passages: [Passage], language: Locale, maximumPoints: Int) {
        self.source = source
        self.passages = passages
        self.language = language
        self.maximumPoints = maximumPoints
    }
}

public struct ModelSummaryPoint: Hashable, Sendable {
    public var text: String
    /// The passages it comes from.
    public var labels: [Int]

    public init(text: String, labels: [Int]) {
        self.text = text
        self.labels = labels
    }
}

public struct AnswerRequest: Sendable {
    public var question: String
    public var passages: [Passage]
    public var language: Locale

    public init(question: String, passages: [Passage], language: Locale) {
        self.question = question
        self.passages = passages
        self.language = language
    }
}

public struct ModelAnswer: Hashable, Sendable {
    /// Whether the passages answer the question.
    public var found: Bool
    public var text: String
    /// The passages the answer comes from.
    public var labels: [Int]

    public init(found: Bool, text: String, labels: [Int]) {
        self.found = found
        self.text = text
        self.labels = labels
    }
}

public struct NameRequest: Sendable {
    public var passages: [Passage]
    public var currentName: String
    /// The folders it may suggest, by name. A suggestion naming another is
    /// not used.
    public var folders: [String]
    /// The colour labels it may suggest (`ItemColor` raw values).
    public var labels: [String]
    public var language: Locale

    public init(passages: [Passage], currentName: String, folders: [String], labels: [String], language: Locale) {
        self.passages = passages
        self.currentName = currentName
        self.folders = folders
        self.labels = labels
        self.language = language
    }
}

public struct ModelNameSuggestion: Hashable, Sendable {
    public var title: String
    public var folder: String?
    public var label: String?

    public init(title: String, folder: String? = nil, label: String? = nil) {
        self.title = title
        self.folder = folder
        self.label = label
    }
}

public struct DetailRequest: Sendable {
    public var passages: [Passage]
    public var language: Locale

    public init(passages: [Passage], language: Locale) {
        self.passages = passages
        self.language = language
    }
}

public struct ModelDetails: Hashable, Sendable {
    /// What the document is, if it is one of the kinds read.
    public var kind: DetailKind?
    /// Each value as the model says it is written. Each is looked for in the
    /// text before it is shown.
    public var values: [DetailField: String]

    public init(kind: DetailKind?, values: [DetailField: String] = [:]) {
        self.kind = kind
        self.values = values
    }
}
