import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// Key details (PM, 2026-12-04: Pro): the title menu's Key Details reads a
/// receipt, an invoice or a business card on the device, each value is shown
/// on its page, an invoice's day goes to Calendar and a card to Contacts
/// through the system's own editors, with no permission asked (release
/// engineer, 2026-12-04).
///
/// `-PaperTackDebugAI fake` puts core's scripted model behind the real engine
/// and screen: it reads dates, phone numbers and email addresses with the
/// system's detector, and the amount on the last "total" line.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class KeyDetailsUITests: XCTestCase {
    private static let invoice = "Invoice 2041\nNorthwind Joinery\nDate: 15 January 2027\nTotal 120.00"
    private static let card = "Maya Okafor\nFieldstone Design\nmaya@example.com\n+1 555 0100"
    /// A German receipt (core engineer 2's, 2026-12-10). The reader marks it
    /// as seeming to be in another language, from the page's own text, and
    /// the scripted model still gives a Total and a Date. No word of
    /// English, French or Spanish on it: two of the reader's marker words
    /// (date, tax, cash, merci, fecha…) would turn the mark off.
    private static let germanReceipt = [
        "BACKHAUS HOFMANN", "Marktplatz 12, 86150 Augsburg", "16.04.2026", "2x Brezel 1,80", "Roggenbrot 3,90",
        "Kaffee 2,50", "TOTAL EUR 8,20", "Bar EUR 10,00", "Wechselgeld EUR 1,80",
        "MwSt 7 % netto 7,66 Steuer 0,54", "Bon-Nr. 004512 Kasse 2", "Vielen Dank und auf Wiedersehen!",
    ].joined(separator: "\n")
    /// The same receipt with its date and total behind words the reader's
    /// row rule does not know: an answer with the mark and no rows.
    private static let germanReceiptWithNoRows = germanReceipt
        .replacingOccurrences(of: "\n16.04.2026\n", with: "\nDatum: 16.04.2026\n")
        .replacingOccurrences(of: "\nTOTAL EUR 8,20\n", with: "\nTotal inkl. MwSt EUR 8,20\n")
    private static let otherLanguages = [
        "en": "Key Details is checked for documents in English, French and Spanish. In other languages it may leave details out.",
        "fr": "Les informations clés sont vérifiées pour les documents en anglais, en français et en espagnol. Dans d’autres langues, certaines peuvent manquer.",
        "es": "Los datos clave se comprueban con documentos en inglés, francés y español. En otros idiomas pueden faltar algunos.",
    ]

    private func library(_ documents: [String: String], pages: [String: [String]] = [:]) async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-keydetails-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        for (name, texts) in documents.mapValues({ [$0] }).merging(pages, uniquingKeysWith: { $1 }) {
            let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: texts), kind: .pdf, originalFilename: "\(name).pdf")
            _ = try await store.createItem(kind: .document, name: name, pages: texts.indices.map {
                .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
            }, assets: [asset])
        }
        return directory
    }

    /// Permission prompts are the system's, drawn by SpringBoard, not the app.
    private var permissionAlert: XCUIElement {
        XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
    }

    private func open(_ name: String, in directory: URL, ai: String = "fake", language: String = "en",
                      size: String? = nil, free: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                         "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "\(language)_\(language.uppercased())",
                         "-PaperTackDebugOpenItem", name, "-PaperTackDebugAI", ai]
        if let size { arguments += ["-UIPreferredContentSizeCategoryName", size] }
        // Turns the Free/Pro boundary on; nothing is bought, so a free user.
        if free { arguments += ["-PaperTackDebugProProducts", "test.papertack.pro.monthly,test.papertack.pro.yearly"] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 30), "\(name) did not open")
        return app
    }

    /// Opens the title menu. A menu's items lose their identifiers, so they
    /// are found by their words.
    private func titleMenu(_ name: String, in app: XCUIApplication) {
        let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20), "no title menu")
        title.tap()
    }

    private func keyDetails(_ name: String, in app: XCUIApplication, item: String = "Key Details") {
        titleMenu(name, in: app)
        let button = app.buttons[item].firstMatch
        // At the largest sizes the menu is taller than the screen and scrolls.
        if !button.waitForExistence(timeout: 5) {
            // What was on screen, before a swipe moves or closes the menu.
            snap(app, "menu-without-\(item)")
            try? app.debugDescription.write(toFile: "/tmp/pn-key-details/menu-without-\(item).txt", atomically: true, encoding: .utf8)
            for _ in 0..<5 where !(button.exists && button.isHittable) { app.swipeUp() }
        }
        XCTAssertTrue(button.exists, "no \(item) in the title menu")
        if !button.isHittable { snap(app, "menu-\(item)") }
        button.tap()
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
        let folder = URL(fileURLWithPath: "/tmp/pn-key-details")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    func testAnInvoicesDetailsAreShownOnTheirPageAndItsDayGoesToCalendar() async throws {
        let app = open("Invoice", in: try await library(["Invoice": Self.invoice]))
        defer { app.terminate() }
        keyDetails("Invoice", in: app)
        let kind = element("key-details-kind", in: app)
        XCTAssertTrue(kind.waitForExistence(timeout: 20), "no details read")
        XCTAssertEqual(kind.label.lowercased(), "invoice")
        let total = element("key-detail-total", in: app)
        XCTAssertEqual(total.label, "Total, 120.00")
        XCTAssertEqual(element("key-detail-date", in: app).label, "Date, 15 January 2027")
        snap(app, "invoice-en")

        // A value on its page: the sheet closes, the words are outlined, and
        // the bar says which.
        total.tap()
        XCTAssertTrue(element("key-detail-highlight", in: app).waitForExistence(timeout: 10), "nothing outlined on the page")
        XCTAssertTrue(element("key-detail-bar-value", in: app).label.contains("120.00"))
        XCTAssertFalse(kind.exists, "the sheet stayed over the page")
        snap(app, "invoice-highlight-en")
        // Back to all the details without reading again.
        app.buttons["key-detail-bar-all"].tap()
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "All Details did not reopen the sheet")
        XCTAssertFalse(element("key-details-reading", in: app).exists, "it read the document again")

        // Calendar: the system's own editor, filled in; no permission asked.
        app.buttons["key-details-add-event"].tap()
        let cancel = app.buttons["Cancel"].firstMatch
        let editor = cancel.waitForExistence(timeout: 15)
        snap(app, "invoice-calendar-en")
        XCTAssertFalse(permissionAlert.exists, "a permission was asked for")
        XCTAssertTrue(editor, "no event editor")
        if editor {
            // Add saves it (the check mark). The editor runs outside the app;
            // its X asks whether to discard a filled-in event first.
            let add = app.buttons["Add"].firstMatch
            if add.waitForExistence(timeout: 5) {
                add.tap()
            } else {
                cancel.tap()
                let discard = app.buttons["Discard Changes"].firstMatch
                if discard.waitForExistence(timeout: 5) { discard.tap() }
            }
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 10), "the event editor stayed")
        }
        XCTAssertTrue(app.buttons["key-details-done"].waitForExistence(timeout: 10), "the sheet did not come back")
        XCTAssertEqual(app.state, .runningForeground)
        sleep(1) // the editor's sheet finishes closing; a tap during that is not taken
        app.buttons["key-details-done"].tap()
        if !kind.waitForNonExistence(timeout: 5) {
            snap(app, "invoice-done-stuck-en")
            XCTFail("Done left the sheet open")
        }
    }

    /// The release engineer's check: if a new contact needed the Contacts
    /// permission, iOS would stop the app, which has no usage string for it.
    func testABusinessCardGoesToContactsWithNoPermission() async throws {
        let app = open("Card", in: try await library(["Card": Self.card]))
        defer { app.terminate() }
        keyDetails("Card", in: app)
        let kind = element("key-details-kind", in: app)
        XCTAssertTrue(kind.waitForExistence(timeout: 20), "no details read")
        XCTAssertEqual(kind.label.lowercased(), "business card")
        XCTAssertEqual(element("key-detail-email", in: app).label, "Email, maya@example.com")
        app.buttons["key-details-add-contact"].tap()
        // The system's editor: its own bar, whose save button is "Done"
        // (a check mark). The sheet under it has a Done of its own.
        let bar = app.navigationBars["New Contact"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15), "no contact editor")
        let save = bar.buttons["Done"]
        XCTAssertTrue(save.waitForExistence(timeout: 15), "no Done in the contact editor")
        XCTAssertFalse(permissionAlert.exists, "a permission was asked for")
        sleep(2) // the editor's fields arrive from outside the app
        let labels = bar.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        try? labels.write(toFile: "/tmp/pn-key-details/contact-bar.txt", atomically: true, encoding: .utf8)
        snap(app, "card-contact-en")
        save.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 15), "the contact editor did not save and close")
        XCTAssertEqual(app.state, .runningForeground, "the app stopped when the contact was saved")
        XCTAssertFalse(permissionAlert.exists, "a permission was asked for")
        XCTAssertTrue(app.buttons["key-details-done"].exists, "the Key Details sheet did not come back")
        snap(app, "card-saved-en")
    }

    /// A value on another page than the one showing: tapping it goes there,
    /// and its words are outlined on screen.
    func testAValueOnTheSecondPageIsShownThere() async throws {
        let directory = try await library([:], pages: ["Two Pages": ["Invoice 2041\nNorthwind Joinery\nDate: 15 January 2027",
                                                                    "Thank you for your order.\nTotal 120.00"]])
        let app = open("Two Pages", in: directory)
        defer { app.terminate() }
        keyDetails("Two Pages", in: app)
        let total = element("key-detail-total", in: app)
        XCTAssertTrue(total.waitForExistence(timeout: 20), "no total read")
        XCTAssertTrue(total.label.hasPrefix("Total, 120.00"), total.label)
        total.tap()
        let highlight = element("key-detail-highlight", in: app)
        XCTAssertTrue(highlight.waitForExistence(timeout: 10), "nothing outlined")
        // On the screen, not somewhere down the document.
        let deadline = Date().addingTimeInterval(10)
        func onScreen(_ frame: CGRect) -> Bool { frame.minY >= app.frame.minY && frame.maxY <= app.frame.maxY && !frame.isEmpty }
        while Date() < deadline, !onScreen(highlight.frame) { usleep(250_000) }
        XCTAssertTrue(onScreen(highlight.frame), "the outline is off the screen: \(highlight.frame)")
        let second = app.images.matching(NSPredicate(format: "label == %@", "Page 2 of 2")).firstMatch
        XCTAssertTrue(second.exists && app.frame.intersects(second.frame), "page 2 is not on the screen")
        snap(app, "two-pages-highlight-en")
    }

    func testALetterHasNoKeyDetailsAndABlankPageNoText() async throws {
        let directory = try await library(["Letter": "Dear Sam,\nThank you for lunch last week.\nSee you soon.", "Blank": ""])
        do {
            let app = open("Letter", in: directory)
            keyDetails("Letter", in: app)
            XCTAssertTrue(element("key-details-none", in: app).waitForExistence(timeout: 20), "a letter was read as details")
            app.terminate()
        }
        let app = open("Blank", in: directory)
        defer { app.terminate() }
        keyDetails("Blank", in: app)
        XCTAssertTrue(element("key-details-no-text", in: app).waitForExistence(timeout: 20), "no word that the page has no text")
    }

    func testWithoutOnDeviceAIThereIsNoKeyDetailsAndThePaywallDoesNotSellIt() async throws {
        let directory = try await library(["Invoice": Self.invoice])
        for ai in ["aiOff", "notEligible", "notReady"] {
            let app = open("Invoice", in: directory, ai: ai)
            titleMenu("Invoice", in: app)
            XCTAssertTrue(app.buttons["Translate Page"].firstMatch.waitForExistence(timeout: 10), "\(ai): no title menu")
            XCTAssertFalse(app.buttons["Key Details"].firstMatch.exists, "\(ai): Key Details offered without on-device AI")
            app.terminate()
        }
        // A free user's paywall, opened by Redact: no line for key details.
        let app = open("Invoice", in: directory, ai: "aiOff", free: true)
        defer { app.terminate() }
        let redact = app.buttons["utilities-redact"]
        app.revealInDocumentTools(redact)
        redact.tap()
        XCTAssertTrue(element("pro-locked-feature", in: app).waitForExistence(timeout: 15), "no paywall")
        XCTAssertFalse(app.staticTexts["Key details from receipts, invoices and cards"].exists,
                       "the paywall sells key details where they can't run")
    }

    func testAFreeUserIsShownThePaywallNamingKeyDetails() async throws {
        let app = open("Invoice", in: try await library(["Invoice": Self.invoice]), free: true)
        defer { app.terminate() }
        keyDetails("Invoice", in: app)
        let locked = element("pro-locked-feature", in: app)
        XCTAssertTrue(locked.waitForExistence(timeout: 15), "Key Details opened without a subscription")
        XCTAssertEqual(locked.value as? String, "keyDetails")
        XCTAssertFalse(element("key-details-kind", in: app).exists, "the details were read behind the paywall")
        let line = app.staticTexts["Key details from receipts, invoices and cards"]
        for _ in 0..<4 where !line.exists { app.swipeUp() }
        XCTAssertTrue(line.exists, "the paywall does not list key details")
        snap(app, "paywall-en")
    }

    /// French and Spanish at the largest text size: the sheet's words whole,
    /// and a value shown on its page.
    func testInFrenchAndSpanishAtTheLargestSize() async throws {
        let words = [("fr", "Informations clés", "Facture", "Total, 120.00"),
                     ("es", "Datos clave", "Factura", "Total, 120.00")]
        let directory = try await library(["Invoice": Self.invoice])
        for (language, item, kindWord, totalLabel) in words {
            let app = open("Invoice", in: directory, language: language, size: "UICTContentSizeCategoryAccessibilityXXXL")
            keyDetails("Invoice", in: app, item: item)
            let kind = element("key-details-kind", in: app)
            XCTAssertTrue(kind.waitForExistence(timeout: 20), "\(language): no details read")
            XCTAssertEqual(kind.label.lowercased(), kindWord.lowercased(), language)
            let total = element("key-detail-total", in: app)
            XCTAssertEqual(total.label, totalLabel, language)
            var clipped: [String] = []
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                if let found = issue.element, found.identifier.hasPrefix("key-detail") {
                    clipped.append("\(found.identifier) \(found.label)")
                }
                return true // the document behind is not this check's
            }
            XCTAssertEqual(clipped, [], "\(language): the sheet's words are cut off")
            snap(app, "invoice-\(language)-axxxl")
            for _ in 0..<4 where !(total.exists && total.isHittable) { app.swipeUp() }
            XCTAssertGreaterThanOrEqual(total.frame.height, 44, "\(language): a row is under 44 points")
            total.tap()
            XCTAssertTrue(element("key-detail-highlight", in: app).waitForExistence(timeout: 10), "\(language): nothing outlined")
            XCTAssertTrue(app.buttons["key-detail-bar-done"].isHittable, "\(language): the bar's Done can't be reached")
            snap(app, "invoice-\(language)-axxxl-highlight")
            app.buttons["key-detail-bar-done"].tap()
            XCTAssertTrue(element("key-detail-highlight", in: app).waitForNonExistence(timeout: 5), "\(language): Done left the outline")
            app.terminate()
        }
    }

    // MARK: - A paper that seems to be in another language (PM, 2026-12-10)

    /// (The papers are named "Kassenbon": with the three-letter name "Bon"
    /// the helper's tap on the title, 31 points wide, opened no menu on the
    /// 13-inch iPad, 2026-12-10. Not explained; longer names open it.)
    ///
    /// The rows that were found stay, and one sentence says which languages
    /// Key Details is checked for. An ordinary English paper gets no such
    /// sentence. Rows are found by identifier: their words are the page's.
    func testAPaperInAnotherLanguageKeepsItsRowsAndSaysWhatIsChecked() async throws {
        let directory = try await library(["Kassenbon": Self.germanReceipt, "Invoice": Self.invoice])
        do {
            let app = open("Kassenbon", in: directory)
            keyDetails("Kassenbon", in: app)
            XCTAssertTrue(element("key-details-kind", in: app).waitForExistence(timeout: 20), "no details read from the German receipt")
            XCTAssertTrue(element("key-detail-total", in: app).exists, "the Total row is missing")
            XCTAssertTrue(element("key-detail-date", in: app).exists, "the Date row is missing")
            let note = element("key-details-other-languages", in: app)
            XCTAssertTrue(note.waitForExistence(timeout: 5), "nothing says which languages Key Details is checked for")
            XCTAssertEqual(note.label, Self.otherLanguages["en"])
            XCTAssertFalse(element("key-details-none", in: app).exists, "rows and \"nothing found\" together")
            snap(app, "other-language-rows")
            app.terminate()
        }
        let app = open("Invoice", in: directory)
        defer { app.terminate() }
        keyDetails("Invoice", in: app)
        XCTAssertTrue(element("key-details-kind", in: app).waitForExistence(timeout: 20), "no details read from the invoice")
        XCTAssertFalse(element("key-details-other-languages", in: app).exists, "an English invoice was told about other languages")
    }

    /// With the mark and no rows: "nothing found" and the sentence, and no
    /// empty list under a kind.
    func testAPaperInAnotherLanguageWithNothingFoundSaysWhatIsChecked() async throws {
        let directory = try await library(["Kassenbon": Self.germanReceiptWithNoRows])
        let app = open("Kassenbon", in: directory)
        defer { app.terminate() }
        keyDetails("Kassenbon", in: app)
        XCTAssertTrue(element("key-details-none", in: app).waitForExistence(timeout: 20), "no word that nothing was found")
        let note = element("key-details-other-languages", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 5), "nothing says which languages Key Details is checked for")
        XCTAssertEqual(note.label, Self.otherLanguages["en"])
        XCTAssertFalse(element("key-details-kind", in: app).exists, "an empty list of details")
        snap(app, "other-language-none")
    }

    /// The sentence is long: in French and Spanish, at the largest ordinary
    /// size and the largest accessibility size, it is all there and Xcode's
    /// audit finds none of the sheet's words cut. The pictures are kept
    /// (`/tmp/pn-key-details/other-language-*`) for a look at the line breaks.
    func testTheOtherLanguagesSentenceIsWholeInFrenchAndSpanishAtLargeSizes() async throws {
        let directory = try await library(["Kassenbon": Self.germanReceipt])
        for (language, item) in [("fr", "Informations clés"), ("es", "Datos clave")] {
            for size in ["XXXL", "AccessibilityXXXL"] {
                let app = open("Kassenbon", in: directory, language: language, size: "UICTContentSizeCategory\(size)")
                keyDetails("Kassenbon", in: app, item: item)
                XCTAssertTrue(element("key-details-kind", in: app).waitForExistence(timeout: 20), "\(language) \(size): no details read")
                let note = element("key-details-other-languages", in: app)
                for _ in 0..<6 where !(note.exists && note.isHittable) { app.swipeUp() }
                XCTAssertTrue(note.exists, "\(language) \(size): the sentence is not on the sheet")
                XCTAssertEqual(note.label, Self.otherLanguages[language], "\(language) \(size)")
                var clipped: [String] = []
                try app.performAccessibilityAudit(for: .textClipped) { issue in
                    if let found = issue.element, found.identifier.hasPrefix("key-detail") {
                        clipped.append("\(found.identifier) \(found.label)")
                    }
                    return true // the document behind is not this check's
                }
                XCTAssertEqual(clipped, [], "\(language) \(size): the sheet's words are cut off")
                snap(app, "other-language-\(language)-\(size)")
                app.terminate()
            }
        }
    }
}
