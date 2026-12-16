import Foundation
import PaperTackCore

/// The pages a sentence's words are on: where a summary point or an answer
/// is cited when the model was shown several pages, found in the pages' own
/// text instead of taken from the model.
///
/// Apple's model is asked for the numbers of the pages each point comes
/// from. On a three-page lease it numbered its points 1, 2, 3 instead:
/// every point was from page 1, and the dates and the rent were shown as
/// pages 2 and 3 (Video Engine, 2026-12-16). Key Details was never open to
/// this: it already looks each value up on the page.
///
/// A sentence's terms are its words of three letters or more, leaving out
/// common short words, and any word with a digit. A word longer than five
/// letters is compared by its first five, so "monthly" finds "month" and
/// "begins" finds "beginning"; a word with a digit is compared whole. The
/// page holding the most of the terms, rarer ones counting more, is the
/// sentence's page; the model's own pages settle a tie, then the earlier
/// page. Another page is added only when it holds at least two terms no
/// page chosen has. A page must hold at least two of the terms (or the only
/// one) to be cited at all: with less, no page is cited rather than a wrong
/// one (PM, 2026-12-16). Shown one page, the model's sentence is from it and
/// nothing needs finding.
///
/// Nothing is ever left out because of this: a point or an answer with no
/// page found is still shown. A check that left points out on this kind of
/// evidence was tried and taken out (`SummaryCheck`, PM, 2026-12-09).
enum PageGrounding {
    /// A page's number and its terms.
    struct Page: Sendable {
        let number: Int
        let terms: Set<String>
    }

    /// The pages of `passages`, each with its terms: a page cut into pieces
    /// has the terms of all of them.
    static func pages(of passages: [Passage]) -> [Page] {
        var numbers: [Int] = []
        var terms: [Int: Set<String>] = [:]
        for passage in passages {
            if terms[passage.label] == nil { numbers.append(passage.label) }
            terms[passage.label, default: []].formUnion(Self.terms(passage.text))
        }
        return numbers.map { Page(number: $0, terms: terms[$0] ?? []) }
    }

    /// The numbers of the pages among `pages` that `text`'s words are on, in
    /// page order; empty when they are on none. `hint` is the model's own
    /// pages, which settle a tie.
    static func numbers(for text: String, among pages: [Page], hint: [Int] = []) -> [Int] {
        guard pages.count > 1 else { return pages.map(\.number) }
        let wanted = terms(text)
        guard !wanted.isEmpty else { return [] }
        let holding = Dictionary(uniqueKeysWithValues: wanted.map { term in (term, pages.filter { $0.terms.contains(term) }.count) })
        func weight(_ term: String) -> Double {
            let count = holding[term] ?? 0
            return count == 0 ? 0 : log(1 + Double(pages.count) / Double(count))
        }
        let preferred = Set(hint)
        var chosen: [Int] = []
        var covered: Set<String> = []
        while true {
            let needed = chosen.isEmpty ? min(2, wanted.count) : 2
            let candidates = pages.compactMap { page -> (number: Int, found: Set<String>, score: Double)? in
                guard !chosen.contains(page.number) else { return nil }
                let found = wanted.intersection(page.terms).subtracting(covered)
                guard found.count >= needed else { return nil }
                // Summed in a fixed order: a tie is a tie in every run.
                return (page.number, found, found.sorted().reduce(0) { $0 + weight($1) })
            }
            guard let top = candidates.map(\.score).max() else { break }
            let tied = candidates.filter { top - $0.score < 1e-9 }
            guard let best = tied.min(by: { a, b in
                (preferred.contains(a.number) ? 0 : 1, a.number) < (preferred.contains(b.number) ? 0 : 1, b.number)
            }) else { break }
            chosen.append(best.number)
            covered.formUnion(best.found)
        }
        return chosen.sorted()
    }

    /// The terms of a text, as the pages are compared by.
    static func terms(_ text: String) -> Set<String> {
        Set(EngineSupport.words(text).compactMap { word -> String? in
            if word.contains(where: \.isNumber) { return word }
            guard word.count >= 3, !commonWords.contains(word) else { return nil }
            return String(word.prefix(5))
        })
    }

    /// Words too common to say where a sentence is: the question words Ask
    /// leaves out, and more of the short words of English, French and
    /// Spanish, accents folded.
    static let commonWords: Set<String> = DocumentQuestions.stopWords.union([
        "not", "all", "any", "can", "may", "its", "but", "per", "also", "been", "were", "into", "than", "then", "them",
        "these", "those", "such", "only", "more", "most", "some", "must", "shall", "other", "she", "her", "his",
        "him", "our", "out", "very", "aux", "ces", "cet", "cette", "mais", "tout", "tous", "toute", "toutes", "sont",
        "ont", "etre", "avoir", "sera", "seront", "doit", "peut", "plus", "sans", "ete", "sin", "pero", "todo", "todos",
        "toda", "todas", "debe", "puede", "mas", "ser", "estar", "sobre", "entre", "muy", "tambien",
    ] as [String])
}
