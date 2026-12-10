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
            // Under 1024 points the app's sidebar folds while the panel is
            // open, so the page keeps its bars whole: every tool is left of
            // the panel and can be tapped. A 13-inch held upright keeps the
            // sidebar beside the page too; that leaves the page about 464
            // points, and its bars, which scroll sideways, have their last
            // tools out of sight (QA, 2026-12-09: Insert ends at 729 against
            // 713). There each tool is reached by scrolling its bar:
            // `testEveryToolCanBeReachedAndTheFirstTapLandsAtTheLargestOrdinaryTextSize`.
            let ownColumn = width < 1024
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
            notes.append("\(language): window \(width), page \(edge), panel \(panel.frame.width)")
            if language == "en" {
                // By hand: closed, the page takes the room; open again, it is back.
                // Under 1024 points the app's sidebar makes way for the panel
                // and returns when it closes.
                let folds = ownColumn && width < 1024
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
