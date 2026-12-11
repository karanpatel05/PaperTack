import XCTest
import PaperTackCore
import PaperTackStore

/// Hide Toolbars (owner, 2026-12-03, the GoodNotes quick wins): from the
/// title menu, the navigation bar, the tools and the bottom bar go and the
/// page stays, still turned by a flick; the corner button brings them back.
@MainActor final class HideToolbarsUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/pt-chrome-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation
            .write(to: folder.appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(name).png"))
    }

    /// `onePageAtATime` turns continuous scrolling off (on by default since
    /// 2026-12-11), for the test that turns a page by a flick.
    private func openReport(language: String = "en", onePageAtATime: Bool = false,
                            pages: [String] = ["First page", "Second page", "Third page"]) async throws -> XCUIApplication {
        let directory = URL(fileURLWithPath: "/tmp/papertack-chrome-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let data = SyntheticDocuments.textPDF(pages: pages)
        let asset = try store.assets.store(data, kind: .pdf, originalFilename: "Report.pdf")
        _ = try await store.createItem(kind: .document, name: "Report", pages: (0..<pages.count).map {
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Report", "-AppleLanguages", "(\(language))"]
            + (onePageAtATime ? ["-reader.continuousScrolling", "NO"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["editor-find"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 15))
        return app
    }

    private func waitForPage(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let page = app.images["document-page-image"]
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !(page.exists && page.label == label) { usleep(100_000) }
        XCTAssertEqual(page.exists ? page.label : "<absent>", label, file: file, line: line)
    }

    private func hideToolbars(_ app: XCUIApplication, label: String = "Hide Toolbars",
                              file: StaticString = #filePath, line: UInt = #line) {
        let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Report")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "no title to open the menu from", file: file, line: line)
        title.tap()
        let item = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(label) is not in the title menu", file: file, line: line)
        item.tap()
    }

    func testHidingTheToolbarsLeavesThePageAndTheCornerButtonBringsThemBack() async throws {
        // One page at a time: with the toolbars hidden this test turns the page by a flick.
        let app = try await openReport(onePageAtATime: true)
        defer { app.terminate() }
        waitForPage(app, "Page 1 of 3")
        XCTAssertTrue(app.buttons["studio-tool-select"].exists, "no tools to hide")
        // What is beside the document to begin with, by the window's width
        // (`bcc1212`, 2026-12-09). An iPad opens Document Tools from 780
        // points. The app's sidebar is beside the document as well where the
        // page keeps its tool bar's 489 points (an iPad on its side); held
        // upright, an 11-inch and a 13-inch both, the sidebar folds while the
        // panel is open. Narrower than 780, the sidebar alone.
        let sidebarRow = app.descendants(matching: .any)["sidebar-home"].firstMatch
        let panel = app.scrollViews["pdf-tools-list"]
        let width = app.windows.firstMatch.frame.width
        let panelOpens = isPad && width >= 780
        let sidebarFolds = panelOpens && width - 240 - 321 < 489
        func sidebarShows() -> Bool { sidebarRow.exists && sidebarRow.isHittable }
        if panelOpens { XCTAssertTrue(panel.waitForExistence(timeout: 10), "at \(width) points Document Tools are not open to begin with") }
        snap(app, "start")
        if isPad && !sidebarFolds {
            _ = sidebarRow.waitForExistence(timeout: 5)
            XCTAssertTrue(sidebarShows(),
                          "no sidebar to hide: exists \(sidebarRow.exists), frame \(sidebarRow.exists ? sidebarRow.frame : .zero)")
        } else if sidebarFolds {
            XCTAssertFalse(sidebarShows(), "at \(width) points the sidebar is beside the document and Document Tools")
        }
        // Find is open, and closes with the bars.
        app.buttons["editor-find"].tap()
        XCTAssertTrue(app.textFields["find-field"].waitForExistence(timeout: 5), "find did not open")

        hideToolbars(app)
        let back = app.buttons["editor-show-toolbars"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "nothing to bring the toolbars back")
        XCTAssertTrue(app.buttons["editor-find"].waitForNonExistence(timeout: 5), "the navigation bar stayed")
        XCTAssertFalse(app.buttons["studio-tool-select"].exists, "the tools stayed")
        XCTAssertFalse(app.buttons["editor-page-previous"].exists, "the bottom bar stayed")
        XCTAssertFalse(app.textFields["find-field"].exists, "find stayed open")
        XCTAssertTrue(app.images["document-page-image"].exists, "the page went too")
        if isPad {
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline, sidebarShows() { usleep(100_000) }
            XCTAssertFalse(sidebarShows(), "the sidebar stayed")
            XCTAssertFalse(panel.exists, "Document Tools stayed")
        }
        snap(app, "hidden")

        // Still turned by a flick.
        app.images["document-page-image"].swipeLeft()
        waitForPage(app, "Page 2 of 3")

        back.tap()
        XCTAssertTrue(app.buttons["editor-find"].waitForExistence(timeout: 5), "the navigation bar did not come back")
        XCTAssertTrue(app.buttons["studio-tool-select"].exists, "the tools did not come back")
        XCTAssertTrue(app.buttons["editor-page-previous"].exists, "the bottom bar did not come back")
        XCTAssertFalse(back.exists)
        // Back as it was before hiding: the panel beside the page again,
        // and the sidebar where it was (folded under 1024 points).
        if panelOpens { XCTAssertTrue(panel.waitForExistence(timeout: 10), "Document Tools did not come back with the toolbars") }
        if isPad && !sidebarFolds {
            XCTAssertTrue(sidebarRow.waitForExistence(timeout: 5) && sidebarRow.isHittable, "the sidebar did not come back")
        } else if sidebarFolds {
            sleep(1) // the fold, if it were going to come undone
            XCTAssertFalse(sidebarShows(), "the sidebar came back beside Document Tools at \(width) points")
        }
        waitForPage(app, "Page 2 of 3")
        // And the next tap lands: the panel's return takes no touch.
        let fit = app.buttons["editor-zoom-fit"]
        let before = fit.value as? String ?? ""
        app.buttons["editor-zoom-in"].tap()
        let enlarged = expectation(for: NSPredicate(format: "value != %@", before), evaluatedWith: fit)
        await fulfillment(of: [enlarged], timeout: 10)
        if panelOpens { XCTAssertTrue(panel.exists, "the tap after coming back closed Document Tools") }
        snap(app, "back")
    }

    func testTheMenuAndTheButtonInFrenchAndSpanish() async throws {
        for (language, label) in [("fr", "Masquer les barres d’outils"), ("es", "Ocultar barras de herramientas")] {
            let app = try await openReport(language: language)
            hideToolbars(app, label: label)
            XCTAssertTrue(app.buttons["editor-show-toolbars"].waitForExistence(timeout: 5))
            snap(app, "\(language)-hidden")
            app.terminate()
        }
    }

    /// Read Aloud's bar stays while the toolbars are hidden, and the corner
    /// button sits over the page below it, so its Stop is not covered
    /// (review, 2026-12-03: the button sat on top of Stop).
    func testReadAloudCanBeStoppedWhileTheToolbarsAreHidden() async throws {
        // Twelve pages, and paused at once, so the reading is still going
        // when the toolbars are hidden: a short document finishes first.
        let app = try await openReport(pages: (1...12).map { "Page \($0) has a sentence to read aloud." })
        defer { app.terminate() }
        waitForPage(app, "Page 1 of 12")
        hideToolbars(app, label: "Read Aloud")
        let stop = app.buttons["read-aloud-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10), "Read Aloud did not start")
        app.buttons["read-aloud-pause"].tap()
        hideToolbars(app)
        let corner = app.buttons["editor-show-toolbars"]
        XCTAssertTrue(corner.waitForExistence(timeout: 5), "no way back to the toolbars")
        XCTAssertTrue(stop.exists, "Read Aloud's bar went with the toolbars")
        XCTAssertFalse(corner.frame.intersects(stop.frame), "the corner button covers Stop: \(corner.frame) over \(stop.frame)")
        XCTAssertGreaterThanOrEqual(corner.frame.minY, app.descendants(matching: .any)["read-aloud-bar"].firstMatch.frame.maxY - 1,
                                    "the corner button is not below Read Aloud's bar")
        snap(app, "hidden-read-aloud")
        stop.tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 5), "Read Aloud did not stop")
        corner.tap()
        XCTAssertTrue(app.buttons["studio-tool-select"].waitForExistence(timeout: 5), "the toolbars did not come back")
    }
}
