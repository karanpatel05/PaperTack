import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// Translate Page (PM, 2026-12-04): the title menu hands the page's words to
/// the system's translation sheet, and says so when the page has none.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class PageTranslationUITests: XCTestCase {
    private func library() async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-translate-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let lined: [LibraryStore.NewPage] = [.init(sourceSize: CGSize(width: 612, height: 792), content: .template(.lined))]
        let words = try await store.createItem(kind: .notebook, name: "With Words", pages: lined, assets: [])
        let page = try await store.pages(of: words.id)[0]
        try await store.saveObject(PageObject(pageID: page.id, zKey: "t",
            payload: .text(TextBox(frame: CGRect(x: 60, y: 110, width: 420, height: 60), text: "Good morning. The meeting is at ten.")),
            modifiedAt: Date()))
        _ = try await store.createItem(kind: .notebook, name: "Blank", pages: lined, assets: [])
        return directory
    }

    private func open(_ name: String, in directory: URL) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PaperTackDebugOpenItem", name]
        app.launch()
        return app
    }

    /// Opens the title menu and chooses Translate Page. A menu's items lose
    /// their identifiers, so it is found by its words.
    private func translate(_ name: String, in app: XCUIApplication) {
        let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30), "no title menu")
        title.tap()
        let item = app.buttons["Translate Page"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "no Translate Page in the title menu")
        item.tap()
    }

    func testAPageWithNoWordsSaysSo() async throws {
        let app = open("Blank", in: try await library())
        defer { app.terminate() }
        translate("Blank", in: app)
        let message = "There’s no text on this page to translate. Recognize Text, in Document Utilities, reads scanned pages."
        XCTAssertTrue(app.alerts.staticTexts[message].waitForExistence(timeout: 10), "no message for a page without words")
        app.alerts.buttons.firstMatch.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    func testAPageWithWordsOpensTheTranslationSheet() async throws {
        let app = open("With Words", in: try await library())
        defer { app.terminate() }
        translate("With Words", in: app)
        // The system's sheet: until someone accepts its privacy notice, it
        // shows the notice under its Translate symbol, on iPhone and iPad.
        let sheet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Translate", "About Translation")).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 15), "no translation sheet")
        XCTAssertFalse(app.alerts.firstMatch.exists, "a page with words was said to have none")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "translation-sheet"; shot.lifetime = .keepAlways; add(shot)
    }
}
