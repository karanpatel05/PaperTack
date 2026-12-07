import XCTest
import PaperTackCore
import PaperTackStore

/// Find & Redact's People, Places and Organizations (core's slice 2,
/// `bf01ff1`), on the screen at the largest text size, in English, French and
/// Spanish (PM, 2026-12-04): the option says what it is in the sheet's
/// language, its words are not cut off, its switch can be reached and turned
/// on, and a search finds the people on a page written in that language.
///
/// The first run found "Organizations" broken in the middle in all three
/// languages, which Xcode's clipped-text audit does not report: at
/// accessibility sizes the sheet's switches now sit under their words. The
/// screenshots in `/tmp/pn-findredact-names` are how that is checked.
///
/// The names come from Apple's language tagger, on the device. On iOS 26.5 it
/// reads names in English only, and its English reading finds them in French
/// and Spanish text too (TEST_MATRIX "names in Find & Redact"); the sentences
/// are core's measured ones.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class FindRedactEntitiesUITests: XCTestCase {
    private struct Case {
        let language: String
        let locale: String
        let option: String
        let page: String
        let people: [String]
    }

    private static let cases = [
        Case(language: "en", locale: "en_US", option: "People, Places and Organizations",
             page: "Maya Okafor met Daniel Brooks\nin Portsmouth to discuss the\nnew library.",
             people: ["Maya Okafor", "Daniel Brooks"]),
        Case(language: "fr", locale: "fr_FR", option: "Personnes, lieux et organisations",
             page: "Camille Durand a rencontré\nJulien Moreau à Lyon pour\nparler du projet.",
             people: ["Camille Durand", "Julien Moreau"]),
        Case(language: "es", locale: "es_ES", option: "Personas, lugares y organizaciones",
             page: "Lucía Fernández se reunió con\nJavier Núñez en Sevilla para\nhablar del proyecto.",
             people: ["Lucía Fernández", "Javier Núñez"]),
    ]

    private static let optionID = "find-redact-pattern-peoplePlacesOrganizations"

    /// The sheet's form, as it opened: where `reach` drags.
    private var formFrame: CGRect?

    private func seed(_ page: String) async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-findredact-names-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let data = SyntheticDocuments.textPDF(pages: [page])
        let asset = try store.assets.store(data, kind: .pdf, originalFilename: "Minutes.pdf")
        _ = try await store.createItem(kind: .document, name: "Minutes", pages: [
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: 0)),
        ], assets: [asset])
        return directory
    }

    private func launch(_ directory: URL, _ test: Case) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Minutes", "-AppleLanguages", "(\(test.language))",
                               "-AppleLocale", test.locale,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        return app
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
        let folder = URL(fileURLWithPath: "/tmp/pn-findredact-names")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    /// An element of the sheet's form, scrolled until all of it is in the
    /// form's sight: a Form's rows exist only on screen, and a row half under
    /// an edge still counts as hittable (the switch was off the screen on the
    /// iPhone; on the iPad it was under the bottom of the centred sheet,
    /// 2026-12-04). Short drags inside the form, since a row is tall at this
    /// size.
    private func reach(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        var visible = formFrame ?? app.frame
        func whole() -> Bool {
            guard element.exists, element.isHittable else { return false }
            let form = app.collectionViews.containing(.any, identifier: element.identifier).firstMatch
            if form.exists { visible = form.frame.intersection(app.frame) }
            let frame = element.frame
            // Clear of the sheet's title bar, which the form runs under.
            return frame.minY >= visible.minY + 70 && frame.maxY <= visible.maxY - 20
        }
        var moves = 0
        while moves < 14, !whole() {
            moves += 1
            // Down the form, unless the row is above what shows (the iPad's
            // results open with the first page's row under the title).
            let above = element.exists && element.frame.minY < visible.minY + 70
            let (from, to) = above ? (0.4, 0.75) : (0.75, 0.4)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: visible.midX, dy: visible.minY + visible.height * from))
            start.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: visible.midX, dy: visible.minY + visible.height * to)))
        }
        return element
    }

    /// iOS 26 reads names; iOS 27.0, not yet released, finds none (QA).
    private static var taggerFindsNames: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 27 }

    /// The search's results: both people found on page 1. What was found, or
    /// nil when there is no page row.
    private func findPeople(_ test: Case, in app: XCUIApplication) -> String? {
        let summary = app.descendants(matching: .any)["find-redact-summary"].firstMatch
        let none = app.descendants(matching: .any)["find-redact-none"].firstMatch
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, !summary.exists, !none.exists { usleep(250_000) }
        XCTAssertFalse(none.exists, "\(test.language): nothing found on the page")
        XCTAssertTrue(summary.exists, "\(test.language): no results")
        let row = reach(app.switches["find-redact-page-1"], in: app)
        guard row.exists else {
            XCTFail("\(test.language): no row for page 1")
            return nil
        }
        let label = row.label
        for person in test.people {
            XCTAssertTrue(contains(label, person), "\(test.language): \(person) not found in “\(label)”")
        }
        return "\(test.language): \(summary.label) | \(label)"
    }

    private func contains(_ text: String, _ word: String) -> Bool {
        text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    func testAtTheLargestSizeTheNamesOptionIsWholeAndFindsPeopleInEachLanguage() async throws {
        var found: [String] = []
        for test in Self.cases {
            let app = launch(try await seed(test.page), test)
            defer { app.terminate() }
            XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 30), "\(test.language): no document")
            let tool = app.buttons["utilities-find-redact"]
            app.revealInDocumentTools(tool)
            XCTAssertTrue(tool.exists, "\(test.language): no Find & Redact in Document Tools")
            tool.tap()
            XCTAssertTrue(app.textFields["find-redact-query"].waitForExistence(timeout: 10), "\(test.language): no sheet")
            let form = app.collectionViews.containing(.textField, identifier: "find-redact-query").firstMatch
            formFrame = form.exists ? form.frame.intersection(app.frame) : nil

            let option = reach(app.switches[Self.optionID], in: app)
            XCTAssertTrue(option.exists && option.isHittable, "\(test.language): the option can't be reached")
            XCTAssertEqual(option.label, test.option, test.language)
            let frame = option.frame
            XCTAssertGreaterThanOrEqual(frame.height, 44, "\(test.language): the row is under 44 points")
            XCTAssertGreaterThanOrEqual(frame.minX, app.frame.minX, "\(test.language): the row starts off the screen")
            XCTAssertLessThanOrEqual(frame.maxX, app.frame.maxX, "\(test.language): the row runs off the screen")
            var clipped: [String] = []
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                if let element = issue.element, element.identifier == Self.optionID || element.label == test.option {
                    clipped.append(issue.compactDescription)
                }
                return true // other rows are not this check's
            }
            XCTAssertEqual(clipped, [], "\(test.language): the option's words are cut off")
            // The audit can scroll the form away from the row (French, 2026-12-04).
            _ = reach(option, in: app)
            snap(app, "names-option-\(test.language)")

            XCTAssertEqual(option.value as? String, "0", "\(test.language): on before it was turned on")
            option.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            XCTAssertEqual(option.value as? String, "1", "\(test.language): the switch did not turn on")
            reach(app.buttons["find-redact-search"], in: app).tap()

            // Either the people are found, or the sheet says names couldn't be
            // checked on this system: never "nothing found" alone. iOS 27.0's
            // tagger reads no names (QA, 2026-12-04); iOS 26 reads them.
            let summary = app.descendants(matching: .any)["find-redact-summary"].firstMatch
            let none = app.descendants(matching: .any)["find-redact-none"].firstMatch
            let deadline = Date().addingTimeInterval(30)
            while Date() < deadline, !summary.exists, !none.exists { usleep(250_000) }
            // The note is the results' first row, which the sheet scrolls to.
            let unchecked = app.descendants(matching: .any)["find-redact-names-unchecked"].firstMatch
            _ = unchecked.waitForExistence(timeout: 2)
            var record: String?
            if unchecked.exists {
                XCTAssertFalse(Self.taggerFindsNames, "\(test.language): names said unchecked where the tagger reads them")
                found.append("\(test.language): names unchecked | \(unchecked.label)")
            } else {
                XCTAssertTrue(summary.exists, "\(test.language): nothing found, and no word that names couldn't be checked")
                record = findPeople(test, in: app)
            }
            snap(app, "names-found-\(test.language)")
            // Remove Marks is shown only with results.
            guard let record else { continue }
            found.append(record)

            // The other switches stack the same way at this size; a tap on
            // the words turns one off.
            let marks = reach(app.switches["find-redact-marks"], in: app)
            XCTAssertTrue(marks.exists && marks.isHittable, "\(test.language): Remove Marks can't be reached")
            let before = marks.value as? String
            marks.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
            XCTAssertNotEqual(marks.value as? String, before, "\(test.language): a tap on Remove Marks' words did nothing")
            snap(app, "names-marks-\(test.language)")
        }
        try? found.joined(separator: "\n").write(toFile: "/tmp/pn-findredact-names/found.txt", atomically: true, encoding: .utf8)
    }
}
