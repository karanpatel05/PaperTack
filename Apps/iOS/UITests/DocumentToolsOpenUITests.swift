import UIKit
import XCTest
import PaperTackCore
import PaperTackStore

/// Document Tools are open beside the page when a document opens on an iPad
/// (owner, 2026-12-09: "mac ipad should make documents and utilities visible
/// by default").
///
/// Until then the panel opened by itself only in a window of 900 points or
/// more. Under that the system lays its inspector over the page, and its
/// tap-outside-to-close took the reader's first touch
/// (`EditorFirstTouchUITests`), so an 11-inch iPad held upright (834 points)
/// started with the panel closed. There the panel is now a column of the
/// editor's own, which takes no touch that is not its own.
///
/// Run it on an 11-inch iPad for the case that changed; on a 13-inch it
/// passes as it did before.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class DocumentToolsOpenUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private let pictures = URL(fileURLWithPath: "/tmp/pn-tools-open")
    /// `DocumentView.ownToolsColumnMinimumEditorWidth`: narrower, the page
    /// would have under 460 points beside the column.
    private let leastWidth: CGFloat = 780

    /// A notebook, a PDF and a PDF left read only.
    private func library() async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-tools-open-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        _ = try await store.createItem(kind: .notebook, name: "Field Notes", pages: [
            .init(sourceSize: CGSize(width: 600, height: 800), content: .template(.blank)),
        ], assets: [])
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let pdf = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            ("Quarterly report" as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 28)])
        }
        for name in ["Report", "Signed Lease"] {
            let asset = try store.assets.store(pdf, kind: .pdf, originalFilename: "\(name).pdf")
            let item = try await store.createItem(kind: .document, name: name, pages: [
                .init(sourceSize: bounds.size, content: .pdfPage(asset.id, index: 0)),
            ], assets: [asset])
            if name == "Signed Lease" { try await store.setReadOnly(true, for: item.id) }
        }
        // Three pages, for the page that must stay put while the panel comes and goes.
        let long = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for number in 1...3 {
                context.beginPage()
                ("Page \(number)" as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 28)])
            }
        }
        let asset = try store.assets.store(long, kind: .pdf, originalFilename: "Long Report.pdf")
        _ = try await store.createItem(kind: .document, name: "Long Report", pages: (0..<3).map {
            .init(sourceSize: bounds.size, content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        try? FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        return directory
    }

    private func open(_ name: String, in directory: URL, language: String = "en", more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let locale = ["en": "en_US", "fr": "fr_CA", "es": "es_US"][language] ?? "en_US"
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", name, "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + more
        app.launch()
        return app
    }

    /// `DocumentView.appSidebarFolds`: the sidebar (240 at the default text
    /// size) folds while the panel (321) is open if the page would have less
    /// than its tool bar's 489 points.
    private func sidebarFolds(at width: CGFloat) -> Bool { width - 240 - 321 < 489 }

    private func upright() async throws {
        XCUIDevice.shared.orientation = .portrait
        try await Task.sleep(for: .milliseconds(1000))
    }

    private func tools(_ app: XCUIApplication) -> [XCUIElement] {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'studio-tool-'")).allElementsBoundByIndex
    }

    private func save(_ app: XCUIApplication, as name: String) {
        try? app.screenshot().pngRepresentation.write(to: pictures.appendingPathComponent("\(name).png"))
    }

    /// The case that had to change, in the three languages: the panel is
    /// there as the notebook opens, beside the page and not over it; the
    /// first tap on a tool lands and leaves the panel where it is; and the
    /// toolbar's button still closes and opens it.
    func testUprightANotebookOpensWithDocumentToolsAndTheFirstTapLands() async throws {
        guard isPad else { throw XCTSkip("A phone's Document Tools are a drawer, closed until asked for.") }
        try await upright()
        let directory = try await library()
        var notes: [String] = []
        for language in ["en", "fr", "es"] {
            let app = open("Field Notes", in: directory, language: language)
            let pen = app.buttons["studio-tool-pen"]
            XCTAssertTrue(pen.waitForExistence(timeout: 30), "\(language): the notebook did not open")
            let width = app.windows.firstMatch.frame.width
            let panel = app.scrollViews["pdf-tools-list"]
            guard width >= leastWidth else {
                XCTAssertFalse(panel.exists, "\(language): at \(width) points the page has no room beside the panel, so it is not opened for you")
                app.buttons["editor-panels"].tap()
                XCTAssertTrue(panel.waitForExistence(timeout: 10), "\(language): the toolbar's button did not open Document Tools")
                app.terminate()
                continue
            }
            XCTAssertTrue(panel.waitForExistence(timeout: 10), "\(language): at \(width) points Document Tools are not open as the notebook opens")
            let edge = panel.frame.minX
            // Held upright the app's sidebar folds while the panel is open
            // (wherever the page would otherwise be narrower than its tool
            // bar, 489 points: an 11-inch and a 13-inch both), so the page
            // keeps its bars whole: every tool is left of the panel and can
            // be tapped. With the sidebar beside it a 13-inch's page had
            // about 464 points and its bars' last tools were out of sight
            // (QA, 2026-12-09: Insert ended at 729 against 713).
            let ownColumn = sidebarFolds(at: width)
            if ownColumn {
                for tool in tools(app) {
                    XCTAssertLessThanOrEqual(tool.frame.maxX, edge + 1, "\(language): \(tool.identifier) is under Document Tools")
                    XCTAssertTrue(tool.isHittable, "\(language): \(tool.identifier) cannot be tapped")
                }
                XCTAssertGreaterThanOrEqual(edge, 450, "\(language): the page is left \(edge) points")
            }
            // The first tap lands, and it does not close the panel.
            // The pen's value is words in the app's language: it has to change.
            let unselected = pen.value as? String ?? ""
            XCTAssertFalse(unselected.isEmpty, "\(language): the pen says nothing about being selected")
            pen.tap()
            let selected = expectation(for: NSPredicate(format: "value != %@", unselected), evaluatedWith: pen)
            await fulfillment(of: [selected], timeout: 10)
            XCTAssertTrue(panel.exists, "\(language): the first tap closed Document Tools")
            XCTAssertEqual(panel.frame.minX, edge, accuracy: 1, "\(language): Document Tools moved")
            save(app, as: "notebook-\(language)-\(Int(width))")
            let pageArea = app.descendants(matching: .any).matching(identifier: "document-page-scroll").firstMatch
            notes.append("\(language): window \(width), page \(edge), panel \(panel.frame.width), sidebar \(ownColumn ? "folded" : "shown"), page area \(pageArea.exists ? "\(pageArea.frame.minX) to \(pageArea.frame.maxX)" : "not found")")
            if language == "en" {
                // By hand: closed, the page takes the room; open again, it is back.
                // Under 1024 points the app's sidebar makes way for the panel
                // and returns when it closes.
                let folds = ownColumn
                let sidebar = app.descendants(matching: .any).matching(identifier: "sidebar-home").firstMatch
                if folds { XCTAssertFalse(sidebar.exists, "the app's sidebar is beside the page and Document Tools at \(width) points") }
                let button = app.buttons["editor-panels"]
                button.tap()
                let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: panel)
                await fulfillment(of: [gone], timeout: 10)
                if folds { XCTAssertTrue(sidebar.waitForExistence(timeout: 10), "the app's sidebar did not come back when Document Tools closed") }
                button.tap()
                XCTAssertTrue(panel.waitForExistence(timeout: 10), "the toolbar's button did not bring Document Tools back")
                if folds {
                    let folded = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: sidebar)
                    await fulfillment(of: [folded], timeout: 10)
                    // Leaving the document gives the sidebar back.
                    app.buttons["editor-back"].tap()
                    XCTAssertTrue(sidebar.waitForExistence(timeout: 10), "the app's sidebar did not come back after the document was closed")
                }
            }
            app.terminate()
        }
        try? notes.joined(separator: "\n").write(to: pictures.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
    }

    /// A PDF, and a PDF left read only, open with the panel too; the first
    /// tap on the PDF's zoom lands.
    func testUprightADocumentAndAReadOnlyOneOpenWithDocumentTools() async throws {
        guard isPad else { throw XCTSkip("A phone's Document Tools are a drawer, closed until asked for.") }
        try await upright()
        let directory = try await library()
        for name in ["Report", "Signed Lease"] {
            let app = open(name, in: directory)
            let fit = app.buttons["editor-zoom-fit"]
            XCTAssertTrue(fit.waitForExistence(timeout: 30), "\(name) did not open")
            let width = app.windows.firstMatch.frame.width
            let panel = app.scrollViews["pdf-tools-list"]
            guard width >= leastWidth else {
                XCTAssertFalse(panel.exists, "\(name): at \(width) points the panel is not opened for you")
                app.terminate()
                continue
            }
            XCTAssertTrue(panel.waitForExistence(timeout: 10), "\(name): at \(width) points Document Tools are not open as it opens")
            let before = fit.value as? String
            app.buttons["editor-zoom-in"].tap()
            let enlarged = expectation(for: NSPredicate(format: "value != %@", before ?? ""), evaluatedWith: fit)
            await fulfillment(of: [enlarged], timeout: 10)
            XCTAssertTrue(panel.exists, "\(name): the first tap closed Document Tools")
            save(app, as: "\(name.replacingOccurrences(of: " ", with: "-").lowercased())-\(Int(width))")
            app.terminate()
        }
    }

    /// On its side an iPad has room for the sidebar, the page and the panel
    /// together, so nothing folds: the page keeps its tool bar's 489 points
    /// beside both.
    func testOnItsSideTheSidebarStaysBesideThePageAndDocumentTools() async throws {
        guard isPad else { throw XCTSkip("A phone's Document Tools are a drawer, closed until asked for.") }
        XCUIDevice.shared.orientation = .landscapeLeft
        try await Task.sleep(for: .milliseconds(1000))
        defer { XCUIDevice.shared.orientation = .portrait }
        let directory = try await library()
        let app = open("Field Notes", in: directory)
        defer { app.terminate() }
        let pen = app.buttons["studio-tool-pen"]
        XCTAssertTrue(pen.waitForExistence(timeout: 30), "the notebook did not open")
        let width = app.windows.firstMatch.frame.width
        guard !sidebarFolds(at: width) else { throw XCTSkip("At \(width) points on its side the sidebar folds as it does upright.") }
        let panel = app.scrollViews["pdf-tools-list"]
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "at \(width) points Document Tools are not open as the notebook opens")
        let sidebar = app.descendants(matching: .any).matching(identifier: "sidebar-home").firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5) && sidebar.isHittable, "at \(width) points the sidebar is not beside the page")
        let edge = panel.frame.minX
        // The page's tool bar is whole beside both.
        for tool in tools(app) where tool.identifier != "studio-tool-settings" {
            XCTAssertLessThanOrEqual(tool.frame.maxX, edge + 1, "\(tool.identifier) is under Document Tools")
            XCTAssertTrue(tool.isHittable, "\(tool.identifier) cannot be tapped")
        }
        let unselected = pen.value as? String ?? ""
        pen.tap()
        let selected = expectation(for: NSPredicate(format: "value != %@", unselected), evaluatedWith: pen)
        await fulfillment(of: [selected], timeout: 10)
        XCTAssertTrue(panel.exists, "the first tap closed Document Tools")
        XCTAssertTrue(sidebar.exists && sidebar.isHittable, "the sidebar went away")
        let page = app.descendants(matching: .any).matching(identifier: "document-page-scroll").firstMatch
        save(app, as: "side-\(Int(width))")
        let line = "on its side: window \(width), panel from \(edge), page \(page.exists ? "\(page.frame.minX) to \(page.frame.maxX), \(page.frame.width) wide" : "not found"), first tool from \(tools(app).first?.frame.minX ?? -1)"
        try? line.write(to: pictures.appendingPathComponent("side-notes.txt"), atomically: true, encoding: .utf8)
    }

    /// A notebook made from Home is ready for its first tap soon after
    /// Create, with Document Tools open beside it. QA measured 2.7 to 2.9 s
    /// on a 13-inch iPad with the editor's own column and 2.5 to 2.6 s with
    /// the system's inspector before it (2026-12-10); a test that tapped the
    /// pen the instant the notebook was made had failed in between. Three
    /// notebooks; the seconds from Create to a pen that can be tapped are
    /// written to `/tmp/pn-tools-open/ready.txt`, and ten is too many.
    func testANotebookMadeFromHomeIsReadyForItsFirstTap() async throws {
        guard isPad else { throw XCTSkip("Measured where Document Tools open beside the page.") }
        try await upright()
        let directory = try await library()
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        var seconds: [Double] = []
        for round in 1...3 {
            let newNote = app.buttons["home-new-note"]
            XCTAssertTrue(newNote.waitForExistence(timeout: 30), "round \(round): no New Note on Home")
            newNote.tap()
            let name = app.textFields["notebook-name"]
            XCTAssertTrue(name.waitForExistence(timeout: 10), "round \(round): no name field")
            name.tap()
            name.typeText("Ready \(round)")
            app.buttons["notebook-create"].tap()
            let created = Date()
            let pen = app.buttons["studio-tool-pen"]
            var ready = false
            while Date().timeIntervalSince(created) < 40 {
                if pen.exists, pen.isEnabled, pen.isHittable { ready = true; break }
                usleep(100_000)
            }
            let took = Date().timeIntervalSince(created)
            seconds.append(took)
            XCTAssertTrue(ready, "round \(round): the pen could not be tapped \(Int(took)) s after Create")
            guard ready else { break }
            let unselected = pen.value as? String ?? ""
            pen.tap()
            let selected = expectation(for: NSPredicate(format: "value != %@", unselected), evaluatedWith: pen)
            await fulfillment(of: [selected], timeout: 10)
            app.buttons["editor-back"].tap()
        }
        let line = "window \(app.windows.firstMatch.frame.width): seconds from Create to a pen that can be tapped: "
            + seconds.map { String(format: "%.1f", $0) }.joined(separator: ", ")
        try? line.write(to: pictures.appendingPathComponent("ready.txt"), atomically: true, encoding: .utf8)
        XCTAssertLessThan(seconds.max() ?? 99, 10, line)
    }

    /// Closing Document Tools on the last page, and opening them again,
    /// keeps the last page, time after time. QA (2026-12-10, 13-inch iPad
    /// upright) saw `DocumentUtilitiesUITests/testClosingAndOpeningThePanelKeepsThePage`
    /// fail once in eight: on page 3 of 3 the panel closed and the reader was
    /// on page 2. Since the sidebar folds while the panel is open, closing
    /// the panel there changes the page's width twice at once (the column
    /// goes, the sidebar returns). Twenty rounds in one launch, so that a
    /// fault that shows one time in eight shows in one run.
    func testClosingDocumentToolsOnTheLastPageKeepsItTimeAfterTime() async throws {
        guard isPad else { throw XCTSkip("The panel sits beside the page only on an iPad.") }
        try await upright()
        let directory = try await library()
        let app = open("Long Report", in: directory)
        defer { app.terminate() }
        let toggle = app.buttons["editor-panels"], panel = app.scrollViews["pdf-tools-list"]
        let page = app.images["document-page-image"]
        XCTAssertTrue(page.waitForExistence(timeout: 30), "the document did not open")
        if !panel.waitForExistence(timeout: 5) { toggle.tap() }
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let last = "Page 3 of 3"
        func choosesLastPage() {
            let thumbnail = app.buttons["page-thumbnail-3"]
            XCTAssertTrue(thumbnail.waitForExistence(timeout: 5))
            thumbnail.tap()
            for _ in 0..<40 where page.label != last { usleep(100_000) }
        }
        /// What the page reads once it has had time to move: a refit that
        /// moves the reader does so within a second.
        func settled() -> String {
            var label = page.label
            for _ in 0..<15 { usleep(100_000); label = page.label; if label != last { break } }
            return label
        }
        choosesLastPage()
        XCTAssertEqual(page.label, last, "the last page was not chosen")
        var wrong: [String] = []
        for round in 1...20 {
            toggle.tap()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "round \(round): the panel did not close")
            let closed = settled()
            if closed != last { wrong.append("round \(round), closing: \(closed)") }
            toggle.tap()
            XCTAssertTrue(panel.waitForExistence(timeout: 5), "round \(round): the panel did not open")
            let opened = settled()
            if opened != last, closed == last { wrong.append("round \(round), opening: \(opened)") }
            if opened != last { choosesLastPage() }
        }
        let width = app.windows.firstMatch.frame.width
        let line = "window \(width): 20 rounds on the last page, moved in \(wrong.count): \(wrong.joined(separator: "; "))"
        try? line.write(to: pictures.appendingPathComponent("last-page.txt"), atomically: true, encoding: .utf8)
        XCTAssertEqual(wrong, [], line)
    }

    /// A held flick on a bar: the finger moves from the first instant, so it
    /// is a scroll and not a tap on the button it starts on.
    private func flick(_ start: XCUIElement, by dx: CGFloat) {
        let from = start.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: 900, thenHoldForDuration: 0.3)
    }

    /// At the default text size and at the largest ordinary one: the panel is
    /// open where the window has room for it, the first tap lands and leaves
    /// it open, and every tool of the page's two bars can be tapped, after
    /// scrolling its bar where the page is narrower than the bar.
    ///
    /// QA (2026-12-10), with the system's inspector on a 13-inch held upright
    /// at XXXL: the first tap on the pen did not land and closed the panel
    /// (the inspector overlaid the page there). Every iPad has the editor's
    /// own column now. The bars' last tools out of sight on a narrow page are
    /// the bars scrolling, which this test does before it calls a tool out of
    /// reach.
    func testEveryToolCanBeReachedAndTheFirstTapLandsAtTheLargestOrdinaryTextSize() async throws {
        guard isPad else { throw XCTSkip("A phone's Document Tools are a drawer, closed until asked for.") }
        try await upright()
        let directory = try await library()
        var notes: [String] = []
        for size in ["L", "XXXL"] {
            let app = open("Field Notes", in: directory, more: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            let pen = app.buttons["studio-tool-pen"]
            XCTAssertTrue(pen.waitForExistence(timeout: 30), "\(size): the notebook did not open")
            let width = app.windows.firstMatch.frame.width
            let panel = app.scrollViews["pdf-tools-list"]
            let opens = width >= leastWidth
            if opens { XCTAssertTrue(panel.waitForExistence(timeout: 10), "\(size) at \(width) points: Document Tools are not open as the notebook opens") }
            let unselected = pen.value as? String ?? ""
            pen.tap()
            let selected = expectation(for: NSPredicate(format: "value != %@", unselected), evaluatedWith: pen)
            await fulfillment(of: [selected], timeout: 10)
            if opens { XCTAssertTrue(panel.exists, "\(size) at \(width) points: the first tap closed Document Tools") }
            var scrolled: [String] = []
            for tool in tools(app) {
                let id = tool.identifier
                let lower = id == "studio-tool-settings"
                for _ in 0..<3 where !tool.isHittable {
                    // Something of the same bar that is in sight, to start the flick on.
                    let inSight = lower
                        ? ["editor-zoom-in", "editor-zoom-fit", "editor-page-next"].map { app.buttons[$0] }.first { $0.exists && $0.isHittable }
                        : tools(app).first { $0.identifier != "studio-tool-settings" && $0.isHittable }
                    guard let inSight else { break }
                    flick(inSight, by: -220)
                    if !scrolled.contains(id) { scrolled.append(id) }
                }
                XCTAssertTrue(tool.isHittable, "\(size) at \(width) points: \(id) cannot be reached, even by scrolling its bar")
            }
            if opens { XCTAssertTrue(panel.exists, "\(size) at \(width) points: scrolling the bars closed Document Tools") }
            save(app, as: "reach-\(size)-\(Int(width))")
            notes.append("\(size): window \(width), panel \(opens ? "open from \(panel.frame.minX)" : "closed"), reached by scrolling: \(scrolled.isEmpty ? "none needed it" : scrolled.joined(separator: ", "))")
            app.terminate()
        }
        try? notes.joined(separator: "\n").write(to: pictures.appendingPathComponent("reach-notes.txt"), atomically: true, encoding: .utf8)
    }

    /// A measurement, for deciding where the panel stays closed: the page's
    /// tools beside the editor's own column at a width or a text size the
    /// app does not open it at. Run it with
    /// `TEST_RUNNER_PAPERTACK_TOOLS_MEASURE=<least width>` and, for a text
    /// size, `TEST_RUNNER_PAPERTACK_TOOLS_SIZE=AccessibilityL`. It fails
    /// nothing; it writes what it saw to `/tmp/pn-tools-open`.
    func testMeasureThePagesToolsBesideTheColumn() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard isPad, let least = environment["PAPERTACK_TOOLS_MEASURE"] else { throw XCTSkip("A measurement, run on request.") }
        try await upright()
        let directory = try await library()
        var more = ["-PaperTackDebugToolsColumnMinimum", least]
        let size = environment["PAPERTACK_TOOLS_SIZE"]
        if let size { more += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] }
        let app = open("Field Notes", in: directory, more: more)
        XCTAssertTrue(app.buttons["studio-tool-pen"].waitForExistence(timeout: 30), "the notebook did not open")
        let panel = app.scrollViews["pdf-tools-list"]
        if !panel.waitForExistence(timeout: 5) { app.buttons["editor-panels"].tap() }
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Document Tools did not open")
        let width = app.windows.firstMatch.frame.width
        var lines = ["window \(width), panel from \(panel.frame.minX), \(panel.frame.width) wide, text size \(size ?? "default")"]
        for tool in tools(app) {
            let frame = tool.frame
            lines.append("\(tool.identifier): x \(Int(frame.minX))–\(Int(frame.maxX)), \(Int(frame.width)) × \(Int(frame.height)), "
                         + (tool.isHittable ? "can be tapped" : "CANNOT be tapped")
                         + (frame.maxX > panel.frame.minX + 1 ? ", UNDER the panel" : ""))
        }
        let name = "measure-\(Int(width))-\(size ?? "default")"
        save(app, as: name)
        try? lines.joined(separator: "\n").write(to: pictures.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
        app.terminate()
    }
}
