import Foundation
import PaperTackCore
import Testing
@testable import PaperTackUI

/// Translate Page's text and languages (owner, 2026-12-04: on the device).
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

    @Test func theTextIsTranslatedParagraphByParagraph() {
        #expect(PageTranslation.paragraphs("One.\n\n  Two  \n\n\n\nThree.") == ["One.", "Two", "Three."])
        #expect(PageTranslation.paragraphs("") == [])
    }

    @Test(arguments: [("Good morning. The meeting is at ten, in the large room upstairs.", "en"),
                      ("Bonjour. La réunion a lieu à dix heures, dans la grande salle à l’étage.", "fr"),
                      ("Buenos días. La reunión es a las diez, en la sala grande de arriba.", "es")])
    func thePagesLanguageIsDetectedOnTheDevice(_ text: String, _ code: String) {
        #expect(PageTranslation.detectedLanguage(of: text)?.languageCode?.identifier == code)
    }

    @Test func noLanguageIsDetectedInDigits() {
        #expect(PageTranslation.detectedLanguage(of: "1234 5678") == nil)
    }

    @Test func theTargetIsTheAppsLanguageUnlessThePageIsInIt() {
        let en = Locale.Language(identifier: "en"), fr = Locale.Language(identifier: "fr")
        #expect(PageTranslation.defaultTarget(source: fr, interface: en).languageCode?.identifier == "en")
        #expect(PageTranslation.defaultTarget(source: en, interface: en).languageCode?.identifier == "fr")
        #expect(PageTranslation.defaultTarget(source: nil, interface: fr).languageCode?.identifier == "fr")
        #expect(PageTranslation.defaultTarget(source: Locale.Language(identifier: "en-GB"),
                                              interface: Locale.Language(identifier: "en-US")).languageCode?.identifier == "fr")
    }

    @Test func englishFrenchAndSpanishComeFirstEachOnce() {
        let languages = ["de", "es-ES", "en-US", "ja", "fr", "en-GB", "it"].map(Locale.Language.init(identifier:))
        let ordered = PageTranslation.ordered(languages) { $0.languageCode?.identifier ?? "" }
        #expect(ordered.map { $0.languageCode?.identifier ?? "" } == ["en", "fr", "es", "de", "it", "ja"])
    }

    /// The Mac these tests run on is newer than macOS 15.
    @Test func itIsOfferedWhereTheSystemTranslatesOnTheDevice() {
        #expect(PageTranslation.isAvailable)
    }
}
