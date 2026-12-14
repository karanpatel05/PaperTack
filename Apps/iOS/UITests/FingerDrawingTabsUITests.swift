import XCTest
import PaperTackCore
import PaperTackStore

/// Draw with Finger on iPad (commit B, 2026-12-13): the first-launch Pencil
/// question's answer is what a document opens with; a flip of the switch
/// becomes that default for documents opened after it; and each open tab
/// keeps its own switch: another tab's flip never changes it (the PM).
@MainActor final class FingerDrawingTabsUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// A throwaway library with a notebook and a document.
    private func seeded() async throws -> (URL, ItemID) {
        let directory = URL(fileURLWithPath: "/tmp/papertack-finger-tabs-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let alpha = try await store.createItem(kind: .notebook, name: "Tab Alpha", pages: [
            .init(sourceSize: CGSize(width: 600, height: 800), content: .template(.blank))
        ], assets: [])
        _ = try await store.createItem(kind: .document, name: "Tab Beta", pages: [
            .init(sourceSize: CGSize(width: 600, height: 800), content: .template(.blank))
        ], assets: [])
        return (directory, alpha.id)
    }

    private func fingerTile(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["editor-finger-drawing"].firstMatch
    }

    private func isOn(_ tile: XCUIElement) -> Bool { (tile.value as? String) == "Selected" }

    func testThePencilQuestionsAnswerIsWhatADocumentOpensWith() async throws {
        try XCTSkipUnless(isPad, "the Pencil question is asked on iPad")
        let (directory, _) = try await seeded()
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "NO",
                               "-PaperTackDebugWelcomeKey", "finger-\(UUID().uuidString)",
                               "-PaperTackDebugOpenItem", "Tab Alpha", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        let start = app.buttons["welcome-continue"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "no welcome")
        start.tap()
        XCTAssertTrue(app.staticTexts["first-devices-title"].waitForExistence(timeout: 10))
        app.buttons["first-continue"].tap()
        XCTAssertTrue(app.staticTexts["first-uses-title"].waitForExistence(timeout: 10))
        app.buttons["first-skip"].tap()
        let finger = app.descendants(matching: .any)["first-pencil-finger"].firstMatch
        XCTAssertTrue(finger.waitForExistence(timeout: 10), "no Pencil question after the use question")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "first-launch-pencil"; shot.lifetime = .keepAlways; add(shot)
        // Side by side at this size: one height, and their tops level (the PM).
        let pencil = app.descendants(matching: .any)["first-pencil-yes"].firstMatch
        XCTAssertEqual(pencil.frame.height, finger.frame.height, accuracy: 1, "the two cards differ in height")
        XCTAssertEqual(pencil.frame.minY, finger.frame.minY, accuracy: 1, "the two cards' tops are not level")
        finger.tap()
        let tile = fingerTile(app)
        XCTAssertTrue(tile.waitForExistence(timeout: 20), "the document did not open with its tools")
        XCTAssertTrue(isOn(tile), "the answer was the finger, and the document opened with it off")
    }

    func testATabKeepsItsOwnSwitchAndTheLastFlipIsTheDefault() async throws {
        try XCTSkipUnless(isPad, "Draw with Finger's default is kept on iPad")
        continueAfterFailure = false
        let (directory, alphaID) = try await seeded()
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Tab Alpha", "-AppleLanguages", "(en)", "-libraryLayout", "list"]
        app.launch()
        defer { app.terminate() }
        let tile = fingerTile(app)
        XCTAssertTrue(tile.waitForExistence(timeout: 20), "Alpha did not open with its tools")
        XCTAssertFalse(isOn(tile), "a fresh library opens with the finger scrolling")
        tile.tap()
        XCTAssertTrue(isOn(tile), "the switch did not turn on in Alpha")

        // Beta, in a tab of its own, opens with the last flip.
        XCTAssertTrue(app.buttons["document-tab-add"].waitForExistence(timeout: 10))
        app.buttons["document-tab-add"].tap()
        let files = app.buttons["home-files"]
        if files.isHittable { files.tap() }
        let row = app.cells.containing(.staticText, identifier: "All Documents").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if row.buttons["All Documents"].isHittable { row.buttons["All Documents"].tap() } else if row.isHittable { row.tap() }
        let beta = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tab Beta")).firstMatch
        XCTAssertTrue(beta.waitForExistence(timeout: 10))
        beta.tap()
        XCTAssertTrue(app.navigationBars["Tab Beta"].waitForExistence(timeout: 10))
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "Beta did not open with its tools")
        XCTAssertTrue(isOn(tile), "Beta did not open with the last flip (on, in Alpha)")
        tile.tap()
        XCTAssertFalse(isOn(tile), "the switch did not turn off in Beta")

        // Back to Alpha: its own switch, still on.
        let menu = app.buttons["document-tabs-menu"]
        if menu.exists {
            menu.tap(); app.buttons["Tab Alpha"].firstMatch.tap()
        } else {
            app.buttons["document-tab-\(alphaID.rawValue)"].tap()
        }
        XCTAssertTrue(app.navigationBars["Tab Alpha"].waitForExistence(timeout: 10))
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        XCTAssertTrue(isOn(tile), "Beta's flip changed Alpha's switch")
    }
}
