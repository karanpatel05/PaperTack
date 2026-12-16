import Foundation
import PaperTackCore

/// What "Ask this document" found.
public enum DocumentAnswer: Hashable, Sendable {
    /// An answer from the document's own words, with the pages they are on
    /// among those the model was shown. None when its words, and the
    /// question's, are on none of them: no page is shown rather than a
    /// wrong one (PM, 2026-12-16). The model must still have cited a page
    /// it was shown, or there is no answer.
    case answer(text: String, citations: [PageCitation])
    /// The document does not say: the model found no answer in the pages it
    /// was shown, or gave one citing none of them.
    case notInDocument
}

/// Answers a question from the document's own words only, never from what
/// the model knows besides.
///
/// A document that fits one request is asked about whole. A longer one is
/// asked about on its pages that share the most words with the question, as
/// many as fit; an answer can come only from those pages. An answer must cite
/// a page it was shown, or it is reported as not in the document. The pages
/// shown with it are where its words are (`PageGrounding`), not the model's
/// numbers, which settle only a tie.
public struct DocumentQuestions: Sendable {
    public let model: any DocumentLanguageModel

    public init(model: any DocumentLanguageModel) {
        self.model = model
    }

    public func answer(_ question: String, in document: DocumentText, language: Locale) async throws -> DocumentAnswer {
        try EngineSupport.checkLanguage(language, for: model)
        let question = EngineSupport.tidy(question)
        guard !question.isEmpty else { return .notInDocument }
        let passages = PassagePlanner.passages(document)
        guard !passages.isEmpty else { throw AIError.noText }
        let planner = PassagePlanner(model: model)
        let budget = try await planner.budget(for: .answer) - (await model.tokenCount(question))
        guard budget >= PassagePlanner.smallestUsefulBudget else { throw AIError.contextExceeded }
        let chosen = await Self.relevant(passages, to: question, planner: planner, budget: budget)
        let answers = try await EngineSupport.splitting(chosen, planner: planner) { part in
            [try await model.answer(AnswerRequest(question: question, passages: part, language: language))].map { ($0, part) }
        }
        // The first part that answers, citing a page it was shown; shown
        // with the pages its words are on, or the question's ("No.").
        for (answer, part) in answers where answer.found {
            let text = EngineSupport.tidy(answer.text)
            guard !text.isEmpty, !EngineSupport.citations(answer.labels, given: Set(part.map(\.label)), in: document).isEmpty
            else { continue }
            let shown = PageGrounding.pages(of: part)
            var found = PageGrounding.numbers(for: text, among: shown, hint: answer.labels)
            if found.isEmpty { found = PageGrounding.numbers(for: question + " " + text, among: shown, hint: answer.labels) }
            return .answer(text: text, citations: document.pages.filter { found.contains($0.number) }.map(\.citation))
        }
        return .notInDocument
    }

    /// All of `passages` when they fit `budget`; otherwise the ones sharing the
    /// most words with the question (rarer words counting more), as many as
    /// fit, back in page order. Ties go to the earlier page.
    static func relevant(_ passages: [Passage], to question: String, planner: PassagePlanner,
                         budget: Int) async -> [Passage] {
        var pieces: [Passage] = []
        for passage in passages { pieces += await planner.pieces(of: passage, budget: budget) }
        var costs: [Int] = []
        for piece in pieces { costs.append(await planner.cost(of: piece)) }
        if costs.reduce(0, +) <= budget { return pieces }

        let terms = Set(EngineSupport.words(question).filter { $0.count >= 3 && !stopWords.contains($0) })
        let pieceWords = pieces.map { EngineSupport.words($0.text) }
        let documentFrequency = Dictionary(uniqueKeysWithValues: terms.map { term in
            (term, pieceWords.filter { $0.contains(term) }.count)
        })
        func score(_ index: Int) -> Double {
            let words = pieceWords[index]
            return terms.reduce(0) { total, term in
                let count = words.filter { $0 == term }.count
                guard count > 0, let df = documentFrequency[term], df > 0 else { return total }
                return total + Double(count) / Double(count + 1) * log(1 + Double(pieces.count) / Double(df))
            }
        }
        let ranked = pieces.indices.sorted { (score($0), -$0) > (score($1), -$1) }
        var chosen: [Int] = []
        var used = 0
        for index in ranked where used + costs[index] <= budget {
            chosen.append(index)
            used += costs[index]
        }
        return chosen.sorted().map { pieces[$0] }
    }

    /// Words too common to say which page a question is about, in English,
    /// French and Spanish (accents folded).
    static let stopWords: Set<String> = [
        "the", "and", "for", "are", "was", "who", "what", "when", "where", "which", "why", "how", "does", "did", "this",
        "that", "with", "from", "have", "has", "will", "you", "your", "they", "their", "there", "about", "many", "much",
        "les", "des", "une", "est", "qui", "que", "quoi", "quand", "comment", "pourquoi", "dans", "pour", "avec", "sur",
        "par", "pas", "elle", "ils", "nous", "vous", "son", "ses", "leur", "combien", "quel", "quelle", "quels", "quelles",
        "los", "las", "del", "una", "uno", "que", "quien", "cual", "cuando", "donde", "como", "por", "para", "con", "sus",
        "esta", "este", "eso", "hay", "son", "cuanto", "cuantos", "cuantas",
    ]
}
