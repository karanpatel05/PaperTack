import Foundation
import Testing
import PaperTackTestSupport
@testable import PaperTackAI

/// Where a sentence's words are among the pages a model was shown: the
/// lease's three pages, and a few made-up ones.
@Suite struct PageGroundingTests {
    let lease = PageGrounding.pages(of: SyntheticLease.pages.enumerated().map {
        Passage(label: $0.offset + 1, text: $0.element.joined(separator: "\n"))
    })

    func pages(_ texts: [String]) -> [PageGrounding.Page] {
        PageGrounding.pages(of: texts.enumerated().map { Passage(label: $0.offset + 1, text: $0.element) })
    }

    @Test func aSentenceCitesThePageItsWordsAreOn() {
        #expect(PageGrounding.numbers(for: "The lease begins on 1 February 2027 and ends on 31 January 2028.", among: lease) == [1])
        #expect(PageGrounding.numbers(for: "One cat is allowed with a $300 pet deposit.", among: lease) == [2])
        #expect(PageGrounding.numbers(for: "Signed by Mara Quill and Owen Pryce on 12 January 2027.", among: lease) == [3])
    }

    /// Mara Quill and Harbourview Lettings are on pages 1 and 3; "between"
    /// is on page 1 only, so page 1 holds the most, rarer words counting
    /// more, and page 3 adds nothing new.
    @Test func rarerWordsCountMore() {
        #expect(PageGrounding.numbers(for: "A lease between Harbourview Lettings Ltd and Mara Quill.", among: lease) == [1])
    }

    /// Another page is cited only for at least two of the sentence's words
    /// that no page chosen has.
    @Test func aSecondPageNeedsTwoWordsOfItsOwn() {
        #expect(PageGrounding.numbers(for: "The Tenant pays for electricity and gas, and may not sublet the flat or assign the lease.",
                                      among: lease) == [2, 3])
        #expect(PageGrounding.numbers(for: "The Tenant pays for electricity and gas and may not sublet.", among: lease) == [2])
    }

    /// Words found on no page, or only one of several, cite nothing rather
    /// than a wrong page; a sentence of one word needs only it.
    @Test func withTooFewWordsFoundNoPageIsCited() {
        #expect(PageGrounding.numbers(for: "The flat comes with a parking space.", among: lease) == [])
        #expect(PageGrounding.numbers(for: "Les animaux sont interdits.", among: lease) == [])
        #expect(PageGrounding.numbers(for: "No.", among: lease) == [])
        #expect(PageGrounding.numbers(for: "Subletting.", among: lease) == [3])
    }

    /// Shown one page, the sentence is from it, whatever its words.
    @Test func onePageShownIsThePage() {
        #expect(PageGrounding.numbers(for: "Nothing here is on the page.", among: pages(["Day 4 on site."])) == [1])
        #expect(PageGrounding.numbers(for: "Anything.", among: []) == [])
    }

    /// A word is compared by its first five letters ("monthly" finds
    /// "month"), and a word with a digit whole ("1" is not "10").
    @Test func formsOfAWordAreTheWordAndNumbersAreWhole() {
        let shown = pages(["The fee is due each month.", "Rent rises after the first year."])
        #expect(PageGrounding.numbers(for: "A monthly fee.", among: shown) == [1])
        #expect(PageGrounding.numbers(for: "Day 1 on site.", among: pages(["Day 10 on site.", "Day 1 on site."])) == [2])
    }

    /// Pages that hold the words equally: the model's own page, then the
    /// earlier page.
    @Test func aTieGoesToTheModelsPageThenTheEarlierPage() {
        let shown = pages(["Day 1 on site.", "Day 2 on site.", "Day 3 on site."])
        #expect(PageGrounding.numbers(for: "A day on site.", among: shown) == [1])
        #expect(PageGrounding.numbers(for: "A day on site.", among: shown, hint: [3]) == [3])
        #expect(PageGrounding.numbers(for: "A day on site.", among: shown, hint: [9]) == [1])
    }

    /// Common words say nothing about where a sentence is; accents and
    /// case are folded.
    @Test func commonWordsDoNotCountAndAccentsAreFolded() {
        #expect(PageGrounding.terms("This is what they will have for the tenant.") == ["tenan"])
        #expect(PageGrounding.terms("Le Loyer est payé à la Fin du MOIS") == ["loyer", "paye", "fin", "mois"])
    }

    /// A page cut into pieces keeps its number and all its words.
    @Test func thePiecesOfAPageAreOnePage() {
        let shown = PageGrounding.pages(of: [Passage(label: 1, text: "Harbour wall repairs."), Passage(label: 1, text: "Lighthouse keeper."),
                                             Passage(label: 2, text: "Garden party.")])
        #expect(shown.map(\.number) == [1, 2])
        #expect(PageGrounding.numbers(for: "The lighthouse keeper repairs the harbour wall.", among: shown) == [1])
    }
}
