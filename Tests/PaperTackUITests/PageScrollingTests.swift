import Testing
@testable import PaperTackUI

/// When the editor lays a document's pages one below the other (owner,
/// 2026-12-11).
@Suite struct PageScrollingTests {
    @Test func aDocumentOfTwoOrMorePagesScrolls() {
        #expect(PageScrolling.isContinuous(isNotebook: false, pageCount: 2, wanted: true, twoPages: false))
        #expect(PageScrolling.isContinuous(isNotebook: false, pageCount: 300, wanted: true, twoPages: false))
    }

    @Test func onePageHasNothingToScrollTo() {
        #expect(!PageScrolling.isContinuous(isNotebook: false, pageCount: 1, wanted: true, twoPages: false))
        #expect(!PageScrolling.isContinuous(isNotebook: false, pageCount: 0, wanted: true, twoPages: false))
    }

    @Test func theSwitchUnderDisplayGivesOnePageAtATime() {
        #expect(!PageScrolling.isContinuous(isNotebook: false, pageCount: 5, wanted: false, twoPages: false))
    }

    @Test func twoPagesKeepsItsSpreads() {
        #expect(!PageScrolling.isContinuous(isNotebook: false, pageCount: 5, wanted: true, twoPages: true))
    }

    @Test func aNotebookAlwaysScrolls() {
        for wanted in [true, false] {
            for twoPages in [true, false] {
                #expect(PageScrolling.isContinuous(isNotebook: true, pageCount: 1, wanted: wanted, twoPages: twoPages))
            }
        }
    }
}
