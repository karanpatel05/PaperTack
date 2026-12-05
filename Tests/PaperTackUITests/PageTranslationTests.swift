import PaperTackCore
import Testing
@testable import PaperTackUI

/// Translate Page's text: the page's blocks as the reading view has them.
@Suite struct PageTranslationTests {
    @Test func headingsAndParagraphsBecomeOneTextWithBlankLinesBetween() {
        let blocks: [ReflowBlock] = [.heading("Quarterly statement"), .paragraph(" For testing only. "),
                                     .paragraph(""), .paragraph("Total: $1,234.56")]
        #expect(PageTranslation.text(from: blocks) == "Quarterly statement\n\nFor testing only.\n\nTotal: $1,234.56")
    }

    @Test func aPageWithNoWordsGivesNoText() {
        #expect(PageTranslation.text(from: []) == "")
        #expect(PageTranslation.text(from: [.paragraph("   "), .heading("\n")]) == "")
    }

    /// The Mac these tests run on is newer than macOS 14.4.
    @Test func itIsOfferedWhereTheSystemHasTheSheet() {
        #expect(PageTranslation.isAvailable)
    }
}
