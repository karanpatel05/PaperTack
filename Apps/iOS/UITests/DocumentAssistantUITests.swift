import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// Summarize and Ask This Document (PM: Pro, Apple Intelligence only): each
/// point and answer cites its pages, and a citation opens its page; a
/// recording's summary cites times that play from there.
///
/// `-PaperTackDebugAI fake` puts core's scripted model behind the real
/// engines: a summary point is each page's first sentence, and an answer the
/// first sentence holding one of the question's longer words.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class DocumentAssistantUITests: XCTestCase {
    private static let report = ["Quarterly report\nSales grew in the north.", "Notes\nNothing to add this week.",
                                 "The launch moves to March.\nThe budget is approved."]

    private func library(_ pages: [String] = report, name: String = "Report") async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-assistant-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: pages), kind: .pdf, originalFilename: "\(name).pdf")
        _ = try await store.createItem(kind: .document, name: name, pages: pages.indices.map {
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        return directory
    }

    private func open(_ directory: URL, ai: String? = "fake", language: String = "en", size: String? = nil,
                      free: Bool = false, item: String? = "Report") -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                         "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "\(language)_\(language.uppercased())"]
        if let item { arguments += ["-PaperTackDebugOpenItem", item] }
        if let ai { arguments += ["-PaperTackDebugAI", ai] }
        if let size { arguments += ["-UIPreferredContentSizeCategoryName", size] }
        if free { arguments += ["-PaperTackDebugProProducts", "test.papertack.pro.monthly,test.papertack.pro.yearly"] }
        app.launchArguments = arguments
        app.launch()
        if item != nil { XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 30), "the document did not open") }
        return app
    }

    /// Opens the title menu and chooses `item`, scrolling the menu at large sizes.
    private func menu(_ item: String, in app: XCUIApplication, title: String = "Report") {
        let button = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), "no title menu")
        button.tap()
        let choice = app.buttons[item].firstMatch
        if !choice.waitForExistence(timeout: 5) {
            for _ in 0..<5 where !(choice.exists && choice.isHittable) { app.swipeUp() }
        }
        XCTAssertTrue(choice.exists, "no \(item) in the title menu")
        choice.tap()
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
        let folder = URL(fileURLWithPath: "/tmp/pn-assistant")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    /// Page `number` of `count` is on the screen: the citation opened it.
    private func expectPageShown(_ number: Int, of count: Int, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let page = app.images.matching(NSPredicate(format: "label == %@", "Page \(number) of \(count)")).firstMatch
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !(page.exists && app.frame.intersects(page.frame)) { usleep(250_000) }
        XCTAssertTrue(page.exists && app.frame.intersects(page.frame), "page \(number) is not on the screen", file: file, line: line)
    }

    func testASummarysPointsCiteTheirPagesAndOpenThem() async throws {
        let app = open(try await library())
        defer { app.terminate() }
        menu("Summarize", in: app)
        let last = element("ai-summary-point-2", in: app)
        XCTAssertTrue(last.waitForExistence(timeout: 30), "no summary")
        XCTAssertEqual(element("ai-summary-point-0", in: app).label, "Quarterly report")
        XCTAssertEqual(last.label, "The launch moves to March.")
        let citation = app.buttons["ai-citation-2-3"]
        XCTAssertTrue(citation.exists, "the last point does not cite page 3")
        XCTAssertEqual(citation.label, "Page 3")
        snap(app, "summary-en")
        citation.tap()
        XCTAssertTrue(last.waitForNonExistence(timeout: 10), "the sheet stayed over the page")
        expectPageShown(3, of: 3, in: app)
    }

    func testAnAnswerCitesItsPageAndAQuestionTheDocumentCannotAnswerSaysSo() async throws {
        let app = open(try await library())
        defer { app.terminate() }
        menu("Ask This Document", in: app)
        let field = element("ai-question", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no question field")
        field.tap()
        field.typeText("When is the launch?")
        app.buttons["ai-ask"].tap()
        let answer = element("ai-answer-0", in: app)
        XCTAssertTrue(answer.waitForExistence(timeout: 30), "no answer")
        XCTAssertEqual(answer.label, "The launch moves to March.")
        XCTAssertTrue(app.buttons["ai-answer-citation-0-3"].exists, "the answer does not cite page 3")

        field.tap()
        field.typeText("Who is the treasurer?")
        app.buttons["ai-ask"].tap()
        XCTAssertTrue(element("ai-not-in-document-0", in: app).waitForExistence(timeout: 30),
                      "an answer the document doesn't give was not said to be missing")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "ai-answer-citation-0-")).firstMatch.exists,
                       "a missing answer cites a page")
        snap(app, "ask-en")
        // The earlier answer, now second, still opens its page.
        let earlier = app.buttons["ai-answer-citation-1-3"]
        for _ in 0..<4 where !earlier.isHittable { app.swipeUp() }
        earlier.tap()
        expectPageShown(3, of: 3, in: app)
    }

    func testWithoutOnDeviceAINeitherIsOfferedAndAFreeUserIsShownThePaywall() async throws {
        let directory = try await library()
        for ai in ["aiOff", "notEligible", "notReady"] {
            let app = open(directory, ai: ai)
            let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Report")).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            title.tap()
            XCTAssertTrue(app.buttons["Translate Page"].firstMatch.waitForExistence(timeout: 10), "\(ai): no title menu")
            XCTAssertFalse(app.buttons["Summarize"].firstMatch.exists, "\(ai): Summarize offered")
            XCTAssertFalse(app.buttons["Ask This Document"].firstMatch.exists, "\(ai): Ask offered")
            app.terminate()
        }
        let app = open(directory, free: true)
        defer { app.terminate() }
        menu("Summarize", in: app)
        let locked = element("pro-locked-feature", in: app)
        XCTAssertTrue(locked.waitForExistence(timeout: 15), "Summarize opened without a subscription")
        XCTAssertEqual(locked.value as? String, "summarize")
        XCTAssertFalse(element("ai-summary-progress", in: app).exists, "it summarized behind the paywall")
    }

    /// A recording: its summary's times play from there.
    func testATranscriptsSummaryPlaysFromItsTimes() async throws {
        let base = URL(fileURLWithPath: "/tmp/papertack-assistant-audio-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: base) }
        let directory = base.appendingPathComponent("Library")
        let store = try LibraryStore(directory: directory)
        let source = base.appendingPathComponent("Budget memo.m4a")
        try await SyntheticDocuments.taggedAudio(seconds: 90, title: "Budget memo").write(to: source)
        let staged = try store.assets.store(contentsOf: source, kind: .file, originalFilename: "Budget memo.m4a")
        let item = try await store.createFileItem(named: "Budget memo", asset: staged, uti: "com.apple.m4a-audio",
                                                  originalFilename: "Budget memo.m4a")
        try await store.saveTranscript(Transcript(locale: "en_US", lines: [
            TranscriptLine(start: 0, end: 4, text: "The quarterly report is ready."),
            TranscriptLine(start: 5, end: 9, text: "Please review the budget."),
            TranscriptLine(start: 70, end: 74, text: "The launch moves to March."),
            TranscriptLine(start: 75, end: 79, text: "Thanks, see you on Friday."),
        ]), for: item.id)
        let app = open(directory, item: nil)
        defer { app.terminate() }
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Budget memo")).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the recording is not in the library")
        cell.tap()
        XCTAssertTrue(app.buttons["media-transcript"].waitForExistence(timeout: 20), "no Transcript in the player")
        app.buttons["media-transcript"].tap()
        let summarize = app.buttons["transcript-summarize"]
        XCTAssertTrue(summarize.waitForExistence(timeout: 10), "no Summarize in the transcript")
        summarize.tap()
        let second = element("transcript-summary-point-1", in: app)
        XCTAssertTrue(second.waitForExistence(timeout: 30), "no summary")
        XCTAssertEqual(second.label, "The launch moves to March.")
        let time = app.buttons["transcript-summary-time-1-0"]
        XCTAssertEqual(time.label, "Play from 1:10")
        snap(app, "transcript-summary-en")
        time.tap()
        let elapsed = app.staticTexts["media-elapsed"]
        let jumped = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1:10"), object: elapsed)
        XCTAssertEqual(XCTWaiter.wait(for: [jumped], timeout: 10), .completed, "the time did not play from 1:10: \(elapsed.value ?? "-")")
    }

    func testInFrenchAndSpanishAtTheLargestSize() async throws {
        let directory = try await library()
        for (language, item) in [("fr", "Résumer"), ("es", "Resumir")] {
            let app = open(directory, language: language, size: "UICTContentSizeCategoryAccessibilityXXXL")
            menu(item, in: app)
            let first = element("ai-summary-point-0", in: app)
            XCTAssertTrue(first.waitForExistence(timeout: 30), "\(language): no summary")
            var clipped: [String] = []
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                if let found = issue.element, found.identifier.hasPrefix("ai-") { clipped.append("\(found.identifier) \(found.label)") }
                return true // the document behind is not this check's
            }
            XCTAssertEqual(clipped, [], "\(language): the sheet's words are cut off")
            snap(app, "summary-\(language)-axxxl")
            let citation = app.buttons["ai-citation-0-1"]
            for _ in 0..<4 where !(citation.exists && citation.isHittable) { app.swipeUp() }
            XCTAssertTrue(citation.isHittable, "\(language): the citation can't be reached")
            XCTAssertGreaterThanOrEqual(citation.frame.height, 44, "\(language): the citation is under 44 points")
            app.terminate()
        }
    }

    /// Apple's own model where the simulator runs it: the summary is
    /// recorded, not judged, each point with its pages. A point whose words
    /// are on no page has none, rather than a wrong one (PM, 2026-12-16), so
    /// a point with no page is recorded, not failed.
    func testWithApplesModelEachPointIsRecordedWithItsPages() async throws {
        let app = open(try await library(), ai: nil)
        defer { app.terminate() }
        let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Report")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap()
        let summarize = app.buttons["Summarize"].firstMatch
        guard summarize.waitForExistence(timeout: 5) else {
            try? "not offered: on-device AI unavailable".write(toFile: "/tmp/pn-assistant-real.txt", atomically: true, encoding: .utf8)
            return
        }
        summarize.tap()
        let first = element("ai-summary-point-0", in: app)
        let problem = element("ai-problem", in: app)
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline, !first.exists, !problem.exists { usleep(500_000) }
        var record: [String] = []
        if problem.exists { record.append("problem: \(problem.label)") }
        var index = 0
        while element("ai-summary-point-\(index)", in: app).exists {
            let pages = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "ai-citation-\(index)-"))
                .allElementsBoundByIndex.map(\.label)
            record.append("\(element("ai-summary-point-\(index)", in: app).label) | \(pages.isEmpty ? "no page" : pages.joined(separator: ", "))")
            index += 1
        }
        try? (record.isEmpty ? "nothing within 120 s" : record.joined(separator: "\n"))
            .write(toFile: "/tmp/pn-assistant-real.txt", atomically: true, encoding: .utf8)
        snap(app, "summary-apple-model")
    }
}
