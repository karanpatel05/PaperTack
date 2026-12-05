import Foundation
import PaperTackCore

/// What the four engines share: the checks every request goes through.
enum EngineSupport {
    /// Refused before anything is asked when the model cannot answer in
    /// `language`.
    static func checkLanguage(_ language: Locale, for model: any DocumentLanguageModel) throws {
        guard model.supports(language) else { throw AIError.unsupportedLanguage }
    }

    /// The pages `labels` cite, keeping only labels that were given (a page
    /// the model was not shown is no citation), each page once, in page
    /// order.
    static func citations(_ labels: [Int], given: Set<Int>, in document: DocumentText) -> [PageCitation] {
        let valid = Set(labels).intersection(given)
        return document.pages.filter { valid.contains($0.number) }.map(\.citation)
    }

    /// Runs `request` on `passages`; when the model says they were too long
    /// after all (its own count can exceed ours), on halves of them, each
    /// half's results in order. A single passage is cut in two at its lines or
    /// spaces. Too long even at one line, it is refused.
    static func splitting<T>(_ passages: [Passage], planner: PassagePlanner,
                             _ request: ([Passage]) async throws -> [T]) async throws -> [T] {
        do {
            return try await request(passages)
        } catch AIError.contextExceeded {
            try Task.checkCancellation()
            if passages.count > 1 {
                let middle = passages.count / 2
                return try await splitting(Array(passages[..<middle]), planner: planner, request)
                    + splitting(Array(passages[middle...]), planner: planner, request)
            }
            guard let only = passages.first else { throw AIError.contextExceeded }
            let half = max(PassagePlanner.smallestUsefulBudget / 2, await planner.cost(of: only) / 2)
            let pieces = await planner.pieces(of: only, budget: half)
            guard pieces.count > 1 else { throw AIError.contextExceeded }
            var results: [T] = []
            for piece in pieces { results += try await splitting([piece], planner: planner, request) }
            return results
        }
    }

    /// Text with no more than one space between words and none at the ends.
    static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Words as the engines compare them: accents and case folded, letters
    /// and digits only.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }
}
