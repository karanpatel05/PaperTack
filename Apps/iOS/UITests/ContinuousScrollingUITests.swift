import XCTest
import PaperTackCore
import PaperTackStore

/// A document's pages lie one below the other and scroll, as a notebook's do
/// (owner, 2026-12-11: "pages does not show one below other so user can
/// scroll down to other page"). On unless turned off under Display.
///
/// Only the page being read carries `document-page-image`; its label is
/// "Page N of M". The other pages on screen are `notebook-preview-<id>`.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class ContinuousScrollingUITests: XCTestCase {
    private func library() async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-scrolling-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        for (name, texts) in [("Long Report", ["First page", "Second page", "Third page"]), ("Single Sheet", ["Only page"])] {
            let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: texts), kind: .pdf, originalFilename: "\(name).pdf")
            _ = try await store.createItem(kind: .document, name: name, pages: texts.indices.map {
                .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
            }, assets: [asset])
        }
        return directory
    }

    private func open(_ name: String, in directory: URL, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-PaperTackDebugOpenItem", name] + extra
        app.launch()
        XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 30), "\(name) did not open")
        return app
    }

    /// The page being read, once it reads `label` (looked up afresh each time:
    /// the page that carries the identifier changes as the reader scrolls).
    private func reads(_ label: String, in app: XCUIApplication, within seconds: Double = 8) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if app.images["document-page-image"].firstMatch.label == label { return true }
            usleep(200_000)
        }
        return app.images["document-page-image"].firstMatch.label == label
    }

    /// A held flick up the page column, from its left margin and not from a
    /// page's words: the finger moves from the first instant, so it scrolls.
    private func scrollDown(_ app: XCUIApplication, by points: CGFloat) {
        let column = app.scrollViews["document-page-scroll"].firstMatch
        XCTAssertTrue(column.waitForExistence(timeout: 5), "no page column")
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: column.frame.minX + 14, dy: column.frame.minY + column.frame.height * 0.7))
        start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -points)),
                    withVelocity: 900, thenHoldForDuration: 0.3)
    }

    func testScrollingDownMakesTheNextPageThePageBeingRead() async throws {
        let app = open("Long Report", in: try await library())
        defer { app.terminate() }
        XCTAssertTrue(reads("Page 1 of 3", in: app), "the document did not open on its first page")
        // The next page is already there, below the first.
        XCTAssertGreaterThan(app.images.matching(NSPredicate(format: "identifier BEGINSWITH %@", "notebook-preview-")).count, 0,
                             "only one page is laid out: the pages are not one below the other")
        XCTAssertFalse(app.descendants(matching: .any)["notebook-scroll-add"].exists, "a document offers to add a notebook page")
        let column = app.scrollViews["document-page-scroll"].firstMatch
        for _ in 0..<6 where !reads("Page 2 of 3", in: app, within: 1.5) {
            scrollDown(app, by: column.frame.height * 0.35)
        }
        XCTAssertTrue(reads("Page 2 of 3", in: app), "scrolling down did not make page 2 the page being read: “\(app.images["document-page-image"].firstMatch.label)”")
        let counter = app.descendants(matching: .any)["editor-page-counter"].firstMatch
        // The counter shows "2 / 3" and is read out as the page's own label.
        if counter.exists { XCTAssertEqual(counter.label, "Page 2 of 3", "the bar's counter did not follow the page") }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "scrolled-to-page-2"; shot.lifetime = .keepAlways; add(shot)
    }

    /// The bar's arrows scroll to their page, and the last page can be reached.
    func testTheArrowsScrollToTheirPage() async throws {
        let app = open("Long Report", in: try await library())
        defer { app.terminate() }
        XCTAssertTrue(reads("Page 1 of 3", in: app))
        let next = app.buttons["editor-page-next"].firstMatch
        guard next.waitForExistence(timeout: 5), next.isHittable else { throw XCTSkip("no page arrows on this layout") }
        next.tap()
        XCTAssertTrue(reads("Page 2 of 3", in: app), "the arrow did not go to page 2")
        next.tap()
        XCTAssertTrue(reads("Page 3 of 3", in: app), "the arrow did not go to page 3")
        app.buttons["editor-page-previous"].firstMatch.tap()
        XCTAssertTrue(reads("Page 2 of 3", in: app), "the arrow did not go back to page 2")
    }

    /// A thumbnail in Document Tools jumps to its page (iPad: the panel is open beside the page).
    func testAThumbnailJumpsToItsPage() async throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the panel sits beside the page only on an iPad") }
        let app = open("Long Report", in: try await library())
        defer { app.terminate() }
        XCTAssertTrue(reads("Page 1 of 3", in: app))
        let third = app.buttons["page-thumbnail-3"].firstMatch
        if !third.waitForExistence(timeout: 5) { app.buttons["editor-panels"].tap() }
        XCTAssertTrue(third.waitForExistence(timeout: 5), "no thumbnail for page 3")
        third.tap()
        XCTAssertTrue(reads("Page 3 of 3", in: app), "the thumbnail did not jump to page 3")
        app.buttons["page-thumbnail-1"].firstMatch.tap()
        XCTAssertTrue(reads("Page 1 of 3", in: app), "the thumbnail did not jump back to page 1")
    }

    /// The switch under Display gives one page at a time, with a swipe to turn it.
    func testWithTheSwitchOffADocumentShowsOnePageAndASwipeTurnsIt() async throws {
        let app = open("Long Report", in: try await library(), extra: ["-reader.continuousScrolling", "NO"])
        defer { app.terminate() }
        XCTAssertTrue(reads("Page 1 of 3", in: app))
        XCTAssertEqual(app.images.matching(NSPredicate(format: "identifier BEGINSWITH %@", "notebook-preview-")).count, 0,
                       "more than one page is laid out with continuous scrolling off")
        app.images["document-page-image"].firstMatch.swipeLeft()
        XCTAssertTrue(reads("Page 2 of 3", in: app), "a swipe did not turn the page with continuous scrolling off")
    }

    /// A long document opened for the first time stays on its first page and
    /// comes to rest there: nothing scrolls it while its pages are laid out.
    /// (On the Mac, 2026-12-11, two first opens of 300 pages were found on
    /// pages 4 and 7 with nobody known to have scrolled. No hand reaches a
    /// simulator's screen, so here only the app can move the page.)
    func testALongDocumentStaysOnItsFirstPageWhenFirstOpened() async throws {
        let directory = URL(fileURLWithPath: "/tmp/papertack-scrolling-long-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let texts = (1...300).map { "Page number \($0)" }
        let itemID: ItemID
        do {
            let store = try LibraryStore(directory: directory)
            let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: texts), kind: .pdf, originalFilename: "Three Hundred.pdf")
            itemID = try await store.createItem(kind: .document, name: "Three Hundred", pages: texts.indices.map {
                .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
            }, assets: [asset]).id
        }
        let app = open("Three Hundred", in: directory)
        XCTAssertTrue(reads("Page 1 of 300", in: app), "the long document did not open on its first page: “\(app.images["document-page-image"].firstMatch.label)”")
        XCTAssertGreaterThan(app.images.matching(NSPredicate(format: "identifier BEGINSWITH %@", "notebook-preview-")).count, 0,
                             "only one page is laid out: the pages are not one below the other")
        // Where the first page lies once the screen has come to rest (the
        // bars and Document Tools have finished arriving), then twice more.
        guard let settled = app.images["document-page-image"].firstMatch.settledFrame(timeout: 10) else {
            return XCTFail("the first page never came to rest after the document opened")
        }
        XCTAssertEqual(app.images["document-page-image"].firstMatch.label, "Page 1 of 300", "the page being read changed while the screen settled")
        var readings = ["at rest: Page 1 of 300 at y \(Int(settled.minY))"]
        for seconds in [4, 9] {
            sleep(UInt32(seconds == 4 ? 4 : 5))
            let page = app.images["document-page-image"].firstMatch
            readings.append("\(seconds) s later: \(page.label) at y \(Int(page.frame.minY))")
            XCTAssertEqual(page.label, "Page 1 of 300", "\(seconds) s after coming to rest, with nobody scrolling, the page being read is “\(page.label)”")
            XCTAssertEqual(page.frame.minY, settled.minY, accuracy: 0.5, "\(seconds) s after coming to rest the first page has moved by itself")
        }
        let counter = app.descendants(matching: .any)["editor-page-counter"].firstMatch
        if counter.exists { XCTAssertEqual(counter.label, "Page 1 of 300", "the bar's counter left page 1") }
        let note = XCTAttachment(string: readings.joined(separator: "\n"))
        note.name = "first-page-readings"; note.lifetime = .keepAlways; add(note)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "long-document-ten-seconds-after-opening"; shot.lifetime = .keepAlways; add(shot)
        app.terminate()
        // The library remembers a page only once the page being read has
        // changed (`DocumentModel.keepReadingPosition`): none, if it never did.
        let store = try LibraryStore(directory: directory)
        let remembered = try await store.readingPosition(of: itemID)
        XCTAssertNil(remembered, "the page being read changed during the first opening, with nobody scrolling")
    }

    /// One page has nothing to scroll to: it is shown as it always was.
    func testAOnePageDocumentIsUnchanged() async throws {
        let app = open("Single Sheet", in: try await library())
        defer { app.terminate() }
        XCTAssertTrue(reads("Page 1 of 1", in: app))
        XCTAssertEqual(app.images.matching(NSPredicate(format: "identifier BEGINSWITH %@", "notebook-preview-")).count, 0)
    }
}
