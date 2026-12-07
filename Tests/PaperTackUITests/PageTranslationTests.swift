import Foundation
import PaperTackCore
import Testing
import Translation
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

    /// The Mac lists English as "en-GB" before "en" (2026-12-07): a US reader
    /// gets the plain language, a UK reader their own, not whichever comes first.
    @Test func eachLanguageIsTheReadersOwnVariantNotTheFirstListed() {
        let listed = ["en-GB", "fr", "es", "en"].map(Locale.Language.init(identifier:))
        let name: (Locale.Language) -> String = { $0.minimalIdentifier }
        let us = PageTranslation.ordered(listed, region: Locale.Region("US"), names: name)
        #expect(us.map(\.minimalIdentifier) == ["en", "fr", "es"])
        let uk = PageTranslation.ordered(listed, region: Locale.Region("GB"), names: name)
        #expect(uk.map(\.minimalIdentifier) == ["en-GB", "fr", "es"])
        let mexico = PageTranslation.ordered(["es-ES", "es-MX", "en"].map(Locale.Language.init(identifier:)),
                                             region: Locale.Region("MX"), names: name)
        #expect(mexico.map(\.minimalIdentifier) == ["en", "es-MX"])
    }

    /// The Mac these tests run on is newer than macOS 15.
    @Test func itIsOfferedWhereTheSystemTranslatesOnTheDevice() {
        #expect(PageTranslation.isAvailable)
    }

    /// Since 26.4 a session may use Apple Intelligence unless told otherwise:
    /// Translate Page asks for the languages downloaded to the device, and
    /// checks the languages with the same strategy. Before 26.4 nothing is set.
    @available(iOS 18, macOS 15, *)
    @Test func itAsksForTheTranslationModelsOnTheDevice() {
        let config = PageTranslation.configuration(source: Locale.Language(identifier: "fr"),
                                                   target: Locale.Language(identifier: "en"))
        #expect(config.source?.languageCode?.identifier == "fr")
        #expect(config.target?.languageCode?.identifier == "en")
        #if canImport(Translation, _version: 356)
        if #available(iOS 26.4, macOS 26.4, *) {
            #expect(config.preferredStrategy == .lowLatency)
            #expect(PageTranslation.availability().preferredStrategy == .lowLatency)
        }
        #endif
    }

    /// The Mac these tests run on is macOS 26.4 or later, so the strategy is
    /// really set, not skipped by the check above.
    @Test func theMacRunningTheseTestsHasTheStrategy() {
        #if canImport(Translation, _version: 356)
        if #available(macOS 26.4, *) {} else { Issue.record("macOS older than 26.4: the strategy isn't tested") }
        #endif
    }
}
