import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// The Templates gallery: it opens from Home and from the New Notebook
/// sheet, its chips filter the cards, a card previews every page, and Use
/// Template makes a notebook that opens and is still there after the app is
/// closed. What was made is read back from the library on disk.
///
/// Each test makes its own library, so none needs `ui-test-ios.sh`'s seeds.
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class TemplateGalleryUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func library(notebooks: Int = 0) async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-gallery-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        for index in 0..<notebooks {
            _ = try await store.createItem(kind: .notebook, name: "Notebook \(index + 1)", pages: [
                .init(sourceSize: LibraryStore.notebookPageSize, content: .template(.lined)),
            ], assets: [])
        }
        return directory
    }

    private func launch(_ directory: URL, size: String? = nil, language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let locale = ["en": "en_US", "fr": "fr_CA", "es": "es_US"][language] ?? "en_US"
        var arguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                         "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + extra
        if let size { arguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "\(isPad ? "ipad" : "iphone")-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
        let folder = URL(fileURLWithPath: "/tmp/pn-gallery-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(name).png"))
    }

    /// Opens the gallery from Home's Templates card.
    private func openGallery(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let card = element("home-templates", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 30), "Home has no Templates card", file: file, line: line)
        card.tap()
        XCTAssertTrue(app.scrollViews["template-gallery"].waitForExistence(timeout: 10), "the gallery did not open",
                      file: file, line: line)
    }

    /// The notebook's editor, after Use Template was tapped; and if it does
    /// not come, what the screen shows instead.
    private func expectTheEditor(_ app: XCUIApplication, after use: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        guard !app.buttons["studio-tool-lasso"].waitForExistence(timeout: 30) else { return }
        let still = use.exists
        let state = "Use Template shown: \(still), enabled: \(still && use.isEnabled), alerts: \(app.alerts.count), "
            + "paywall: \(element("pro-locked-feature", in: app).exists), gallery: \(app.scrollViews["template-gallery"].exists)"
        snap(app, "use-did-nothing")
        XCTFail("the new notebook did not open (\(state))", file: file, line: line)
    }

    private func card(_ template: DocumentTemplate, in app: XCUIApplication) -> XCUIElement {
        app.buttons["template-card-\(template.rawValue)"]
    }

    /// A card of the lazy grid, scrolled to until it is there to tap.
    private func reveal(_ template: DocumentTemplate, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let target = card(template, in: app)
        let gallery = app.scrollViews["template-gallery"]
        for _ in 0..<6 {
            if target.exists, target.isHittable, gallery.frame.contains(target.frame.insetBy(dx: 0, dy: target.frame.height * 0.3)) { return }
            gallery.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(target.exists && target.isHittable, "\(template) cannot be reached in the gallery", file: file, line: line)
    }

    /// At the largest text sizes a card can be taller than the gallery (an
    /// iPad's sheet), and a swipe goes past it. This brings the card's foot,
    /// where its name is, on screen, half a screen at a time, and returns
    /// the point to tap: the middle of the card is off screen.
    private func revealFoot(of template: DocumentTemplate, in app: XCUIApplication, file: StaticString = #filePath,
                            line: UInt = #line) -> XCUICoordinate {
        let target = card(template, in: app)
        let gallery = app.scrollViews["template-gallery"]
        func footIsInView() -> Bool {
            guard target.exists else { return false }
            let view = gallery.frame, frame = target.frame
            return frame.maxY <= view.maxY + 1 && frame.maxY - min(frame.height, 160) >= view.minY
        }
        for _ in 0..<30 where !footIsInView() {
            guard gallery.exists, !gallery.frame.isEmpty else {
                snap(app, "gallery-gone-while-revealing-\(template.rawValue)")
                break
            }
            // A flick that is held at its end, not a press and a slow drag:
            // the finger is moving from the first instant, so the touch is a
            // scroll and never a tap, and holding it stops the list where
            // the drag ended. A press of a twentieth of a second followed by
            // a slow drag was taken as a tap about one time in six and opened
            // the card beside it, from the middle of the gallery (QA,
            // 2026-12-09) and from the gap at its leading edge alike.
            let edge = CGVector(dx: 6, dy: 0)
            let from = gallery.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.75)).withOffset(edge)
            let to = gallery.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.25)).withOffset(edge)
            from.press(forDuration: 0, thenDragTo: to, withVelocity: XCUIGestureVelocity(rawValue: 900), thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(footIsInView(), "\(template)'s name cannot be brought on screen", file: file, line: line)
        // In from the card's foot, on its name.
        return target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: -40))
    }

    private func eventually<T>(_ what: String, _ read: () async throws -> T, until done: (T) -> Bool) async throws -> T {
        var latest = try await read()
        for _ in 0..<40 where !done(latest) {
            try await Task.sleep(for: .milliseconds(250))
            latest = try await read()
        }
        XCTAssertTrue(done(latest), what)
        return latest
    }

    private func notebooks(in directory: URL) async throws -> [LibraryStore.ItemSummary] {
        try await LibraryStore(directory: directory).items(in: .all).filter { $0.item.kind == .notebook }
    }

    // MARK: - Tests

    func testTheGalleryOpensFiltersAndMakesANotebookThatSurvivesRelaunch() async throws {
        let directory = try await library()
        let app = launch(directory)
        defer { app.terminate() }
        openGallery(app)
        snap(app, "gallery")

        // All is chosen and every template has a card that says what it is.
        let all = app.buttons["template-category-all"], business = app.buttons["template-category-business"]
        let personal = app.buttons["template-category-personal"]
        XCTAssertEqual(all.value as? String, "Selected")
        XCTAssertEqual(business.value as? String, "Not selected")
        let academic = app.buttons["template-category-academic"], legal = app.buttons["template-category-legal"]
        XCTAssertTrue(academic.exists && legal.exists, "a category has no chip")
        for template in DocumentTemplate.allCases {
            reveal(template, in: app)
            XCTAssertFalse(card(template, in: app).label.isEmpty, "\(template) has no VoiceOver label")
        }
        XCTAssertEqual(card(.letter, in: app).label, "Letter")
        XCTAssertEqual(card(.letter, in: app).value as? String, "Personal, 1 page")
        snap(app, "gallery-all-end")

        // Personal: the four personal templates and none of another category.
        personal.tap()
        XCTAssertEqual(personal.value as? String, "Selected")
        XCTAssertEqual(all.value as? String, "Not selected")
        XCTAssertTrue(card(.checklist, in: app).waitForExistence(timeout: 5))
        for template in DocumentTemplate.templates(in: .personal) { reveal(template, in: app) }
        for template in DocumentTemplate.allCases where template.category != .personal {
            XCTAssertFalse(card(template, in: app).exists, "\(template) is shown under Personal")
        }
        snap(app, "gallery-personal")

        // Academic: its three.
        academic.tap()
        XCTAssertTrue(card(.classNotes, in: app).waitForExistence(timeout: 5))
        for template in DocumentTemplate.templates(in: .academic) { reveal(template, in: app) }
        XCTAssertEqual(card(.studyPlanner, in: app).value as? String, "Academic, 1 page")
        XCTAssertFalse(card(.checklist, in: app).exists, "Checklist is shown under Academic")
        XCTAssertFalse(card(.agreement, in: app).exists, "Agreement is shown under Academic")
        snap(app, "gallery-academic")

        // Business: the four business templates and no personal one.
        business.tap()
        XCTAssertTrue(card(.invoice, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(card(.checklist, in: app).exists, "Checklist is shown under Business")
        XCTAssertFalse(card(.letter, in: app).exists, "Letter is shown under Business")
        XCTAssertEqual(card(.report, in: app).value as? String, "Business, 2 pages")
        snap(app, "gallery-business")

        // The invoice's preview says what it does not do, and makes the notebook.
        card(.invoice, in: app).tap()
        let use = app.buttons["template-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10), "the preview did not open")
        XCTAssertTrue(element("template-preview-page-1", in: app).exists, "the preview has no page")
        XCTAssertTrue(element("template-detail", in: app).label.contains("nothing is calculated"))
        snap(app, "preview-invoice")
        use.tap()

        // The gallery closes and the notebook is open in the editor.
        expectTheEditor(app, after: use)
        XCTAssertFalse(app.scrollViews["template-gallery"].exists, "the gallery is still open")
        snap(app, "notebook-invoice")
        let made = try await eventually("no notebook was made", { try await notebooks(in: directory) }) { $0.count == 1 }
        let invoice = try XCTUnwrap(made.first)
        XCTAssertEqual(invoice.item.name, "Invoice")
        let store = try LibraryStore(directory: directory)
        let pages = try await store.pages(of: invoice.id)
        XCTAssertEqual(pages.map(\.content), [.template(.docInvoice)])
        let words = try await store.objects(on: pages[0].id).compactMap { object -> String? in
            if case .text(let box) = object.payload { box.text } else { nil }
        }
        XCTAssertEqual(words.count, PageTemplateLayout.layout(for: .docInvoice, size: LibraryStore.notebookPageSize).headings.count)
        XCTAssertTrue(words.contains("Invoice") && words.contains("Bill To") && words.contains("Total"), "\(words)")

        // Closed and opened again: the notebook is there, with its page and words.
        app.terminate()
        let again = launch(directory, extra: ["-PaperTackDebugOpenItem", "Invoice"])
        defer { again.terminate() }
        XCTAssertTrue(again.buttons["studio-tool-lasso"].waitForExistence(timeout: 30), "the notebook did not open after relaunch")
        let kept = try await notebooks(in: directory)
        XCTAssertEqual(kept.map(\.item.name), ["Invoice"])
        let after = try LibraryStore(directory: directory)
        let keptPages = try await after.pages(of: invoice.id)
        XCTAssertEqual(keptPages.map(\.content), [.template(.docInvoice)])
        let keptWords = try await after.objects(on: keptPages[0].id).count
        XCTAssertEqual(keptWords, words.count)
    }

    /// From the New Notebook sheet: its first row opens the gallery inside
    /// the sheet, and a report is a notebook of two pages.
    func testAReportMadeFromTheNewNotebookSheetHasItsTwoPages() async throws {
        let directory = try await library()
        let app = launch(directory)
        defer { app.terminate() }
        let newNote = element("home-new-note", in: app)
        XCTAssertTrue(newNote.waitForExistence(timeout: 30), "Home has no New Note card")
        newNote.tap()
        let row = element("notebook-from-template", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the New Notebook sheet has no template row")
        snap(app, "new-notebook-sheet")
        row.tap()
        XCTAssertTrue(app.scrollViews["template-gallery"].waitForExistence(timeout: 10), "the gallery did not open in the sheet")
        reveal(.report, in: app)
        card(.report, in: app).tap()
        let use = app.buttons["template-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        XCTAssertTrue(element("template-preview-page-1", in: app).exists)
        XCTAssertEqual(element("template-preview-page-1", in: app).label, "Report Cover")
        snap(app, "preview-report")
        use.tap()

        expectTheEditor(app, after: use)
        XCTAssertFalse(element("notebook-name", in: app).exists, "the New Notebook sheet is still open")
        let made = try await eventually("no notebook was made", { try await notebooks(in: directory) }) { $0.count == 1 }
        let report = try XCTUnwrap(made.first)
        XCTAssertEqual(report.item.name, "Report")
        let store = try LibraryStore(directory: directory)
        let pages = try await store.pages(of: report.id)
        XCTAssertEqual(pages.map(\.content), [.template(.docReportCover), .template(.docReportBody)])
        for page in pages {
            let count = try await store.objects(on: page.id).count
            XCTAssertGreaterThan(count, 0, "a page has no words")
        }
    }

    /// The one legal template: its preview says it has no legal wording,
    /// and the notebook it makes has the agreement's headings and no more.
    func testTheAgreementSaysItHasNoLegalWordingAndMakesItsNotebook() async throws {
        let directory = try await library()
        let app = launch(directory)
        defer { app.terminate() }
        openGallery(app)
        app.buttons["template-category-legal"].tap()
        XCTAssertTrue(card(.agreement, in: app).waitForExistence(timeout: 5), "Legal has no Agreement")
        XCTAssertEqual(card(.agreement, in: app).value as? String, "Legal, 1 page")
        XCTAssertFalse(card(.invoice, in: app).exists, "Invoice is shown under Legal")
        snap(app, "gallery-legal")
        card(.agreement, in: app).tap()
        let use = app.buttons["template-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10), "the preview did not open")
        XCTAssertTrue(element("template-detail", in: app).label.contains("no legal wording"))
        snap(app, "preview-agreement")
        use.tap()
        expectTheEditor(app, after: use)
        let made = try await eventually("no notebook was made", { try await notebooks(in: directory) }) { $0.count == 1 }
        let agreement = try XCTUnwrap(made.first)
        XCTAssertEqual(agreement.item.name, "Agreement")
        let store = try LibraryStore(directory: directory)
        let pages = try await store.pages(of: agreement.id)
        XCTAssertEqual(pages.map(\.content), [.template(.docAgreement)])
        let words = try await store.objects(on: pages[0].id).compactMap { object -> String? in
            if case .text(let box) = object.payload { box.text } else { nil }
        }
        XCTAssertEqual(Set(words), ["Agreement", "Date", "Parties", "First Party", "Second Party", "Terms", "Signatures",
                                    "Signature", "Name"], "the page has words that are not its headings")
    }

    /// The French and Spanish names that changed after QA's read (PM,
    /// 2026-12-08), at the largest text size, where a card has the row to
    /// itself: each card says its new name, and the screenshots show whether
    /// the name is whole on the card and in the preview's title. The pictures
    /// are what is judged; the audit does not see inside a card.
    func testInFrenchAndSpanishAtTheLargestTextSizeTheNewNamesAreOnTheirCards() async throws {
        let names: [(language: String, category: DocumentTemplate.Category, template: DocumentTemplate, name: String)] = [
            ("fr", .legal, .agreement, "Entente"),
            ("fr", .academic, .studyPlanner, "Planificateur d’études"),
            ("es", .personal, .checklist, "Lista de tareas"),
            ("es", .academic, .studyPlanner, "Planificador de estudio"),
            ("es", .academic, .assignmentTracker, "Seguimiento de trabajos"),
        ]
        for language in ["fr", "es"] {
            let directory = try await library()
            let app = launch(directory, size: "UICTContentSizeCategoryAccessibilityXXXL", language: language)
            openGallery(app)
            var foot: XCUICoordinate?
            for entry in names where entry.language == language {
                app.buttons["template-category-\(entry.category.rawValue)"].tap()
                foot = revealFoot(of: entry.template, in: app)
                XCTAssertEqual(card(entry.template, in: app).label, entry.name)
                snap(app, "axxxl-\(language)-card-\(entry.template.rawValue)")
            }
            // The last one's preview, the longest name: it is the screen's title.
            let last = try XCTUnwrap(names.last { $0.language == language })
            try XCTUnwrap(foot).tap()
            let use = app.buttons["template-use"]
            XCTAssertTrue(use.waitForExistence(timeout: 10), "\(language): the preview did not open")
            XCTAssertTrue(use.isHittable, "\(language): Use Template is out of reach at this size")
            snap(app, "axxxl-\(language)-preview-\(last.template.rawValue)")
            app.terminate()
        }
    }

    /// A template's notebook counts toward the free plan's three: with three
    /// already, Use Template shows the paywall and makes nothing.
    func testOnTheFreePlanAFourthNotebookFromATemplateAsksForPro() async throws {
        let directory = try await library(notebooks: 3)
        let app = launch(directory, extra: ["-PaperTackDebugProProducts", "test.papertack.pro.monthly,test.papertack.pro.yearly"])
        defer { app.terminate() }
        openGallery(app)
        reveal(.checklist, in: app)
        card(.checklist, in: app).tap()
        let use = app.buttons["template-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        use.tap()
        XCTAssertTrue(element("pro-locked-feature", in: app).waitForExistence(timeout: 15), "no paywall for a fourth notebook")
        snap(app, "paywall")
        let after = try await notebooks(in: directory)
        XCTAssertEqual(after.count, 3, "a notebook was made past the free plan's three")
    }

    /// At the largest text size: one chip and one card a row, no name cut
    /// off, and Use Template still in reach.
    func testAtTheLargestTextSizeTheGalleryKeepsItsWordsWhole() async throws {
        let directory = try await library()
        let app = launch(directory, size: "UICTContentSizeCategoryAccessibilityXXXL")
        defer { app.terminate() }
        openGallery(app)
        let all = app.buttons["template-category-all"], business = app.buttons["template-category-business"]
        XCTAssertTrue(all.isHittable && business.exists)
        XCTAssertGreaterThan(business.frame.minY, all.frame.maxY - 1, "the chips are side by side at this size")
        XCTAssertGreaterThanOrEqual(all.frame.height, 44, "a chip is under 44 points tall")
        var clipped: [String] = []
        try app.performAccessibilityAudit(for: .textClipped) { issue in
            let id = issue.element?.identifier ?? ""
            if id.hasPrefix("template-") { clipped.append("\(id): \(issue.compactDescription)") }
            return true
        }
        XCTAssertEqual(clipped, [], "words in the gallery are cut off")
        snap(app, "gallery-axxxl")
        reveal(.meetingNotes, in: app)
        card(.meetingNotes, in: app).tap()
        let use = app.buttons["template-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        XCTAssertTrue(use.isHittable, "Use Template is out of reach at this size")
        clipped = []
        try app.performAccessibilityAudit(for: .textClipped) { issue in
            let id = issue.element?.identifier ?? ""
            if id.hasPrefix("template-") { clipped.append("\(id): \(issue.compactDescription)") }
            return true
        }
        XCTAssertEqual(clipped, [], "words in the preview are cut off")
        snap(app, "preview-axxxl")
    }
}
