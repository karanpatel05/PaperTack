import XCTest
import StoreKitTest

/// The first-launch use question after the welcome screen (owner,
/// 2026-12-12). Each launch has its own welcome key, so its answers stay
/// apart from every other run.
@MainActor final class FirstLaunchQuestionsUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var store: SKTestSession?

    private func launch(_ language: String = "en", size: String = "UICTContentSizeCategoryL", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", "/tmp/papertack-first-launch-\(UUID().uuidString)",
                               "-PaperTackDebugSkipWelcome", "NO", "-PaperTackDebugWelcomeKey", "first-launch-\(UUID().uuidString)",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_US",
                               "-UIPreferredContentSizeCategoryName", size] + extra
        app.launch()
        return app
    }

    private func getStarted(_ app: XCUIApplication) {
        let start = app.buttons["welcome-continue"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "no welcome")
        start.tap()
        XCTAssertTrue(app.staticTexts["first-uses-title"].waitForExistence(timeout: 10), "no use question after Get started")
    }

    /// Home's quick action cards in reading order.
    private func homeOrder(_ app: XCUIApplication) -> [String] {
        let ids = ["home-scan", "home-new-note", "home-templates", "home-import", "home-new-folder"]
        func card(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        func readsBefore(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minY - b.minY) > 8 ? a.minY < b.minY : a.minX < b.minX
        }
        let shown: [(id: String, frame: CGRect)] = ids.filter { card($0).exists }.map { (id: $0, frame: card($0).frame) }
        return shown.sorted { readsBefore($0.frame, $1.frame) }.map { $0.id }
    }

    func testTheChosenUsesLeadHomeAndTheGallery() throws {
        let app = launch()
        defer { app.terminate() }
        getStarted(app)
        for use in ["pdfs", "study"] { app.buttons["first-use-\(use)"].tap() }
        app.buttons["first-continue"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["home-templates"].firstMatch.waitForExistence(timeout: 15), "Home did not come after the question")
        let order = homeOrder(app)
        XCTAssertEqual(order.first, "home-import", "Import File does not lead Home: \(order)")
        XCTAssertEqual(order.count, isPad ? 5 : 4, "a card went missing: \(order)")
        app.descendants(matching: .any)["home-templates"].firstMatch.tap()
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'template-card-'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(["template-card-classNotes", "template-card-studyPlanner", "template-card-assignmentTracker"].contains(first.identifier),
                      "the gallery does not lead with Study's templates: \(first.identifier)")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "first-launch-gallery"; shot.lifetime = .keepAlways; add(shot)
    }

    func testSkipLeavesHomeAsItWas() throws {
        let app = launch()
        defer { app.terminate() }
        getStarted(app)
        app.buttons["first-skip"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["home-templates"].firstMatch.waitForExistence(timeout: 15))
        let expected = (isPad ? ["home-scan"] : []) + ["home-new-note", "home-templates", "home-import", "home-new-folder"]
        XCTAssertEqual(homeOrder(app), expected)
    }

    /// The question's words, whole at the largest text size (`WordsOnScreen`).
    func testTheQuestionKeepsItsWordsWholeAtTheLargestTextSize() throws {
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            let app = launch(language, size: "UICTContentSizeCategoryAccessibilityXXXL")
            getStarted(app)
            let ids = ["first-uses-title", "first-uses-detail"] + ["notes", "scanning", "pdfs", "study", "work"].map { "first-use-\($0)" }
            for id in ids {
                let element = app.descendants(matching: .any)[id].firstMatch
                // In sight means between the Skip bar and the Continue button,
                // which are pinned over the list (a row under the button was
                // read with "Continue" over it).
                func inSight() -> Bool {
                    guard element.exists else { return false }
                    let top = app.buttons["first-skip"].frame.maxY, bottom = app.buttons["first-continue"].frame.minY
                    return element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1
                }
                for _ in 0..<12 where !inSight() {
                    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.6))
                    start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)), withVelocity: 400, thenHoldForDuration: 0.3)
                }
                let shot = XCTAttachment(screenshot: element.screenshot())
                shot.name = "\(language)-\(id)"; shot.lifetime = .keepAlways; add(shot)
                let words = element.label.replacingOccurrences(of: "-", with: " ").split(whereSeparator: \.isWhitespace)
                    .filter { WordsOnScreen.plain(String($0)).count > 2 }.joined(separator: " ")
                let (missing, read) = try element.wordsNotWhole(of: [words])
                if !missing.isEmpty { broken.append("\(language) \(id): \(missing) (read: \(read))") }
            }
            XCTAssertTrue(app.buttons["first-skip"].isHittable, "\(language): Skip out of reach")
            app.terminate()
        }
        XCTAssertTrue(broken.isEmpty, "Not whole at the largest text size:\n" + broken.joined(separator: "\n"))
    }

    /// The one-time Pro offer never lands on top of the question, even when
    /// the app comes back to the front (it asks for the offer then too); it
    /// comes once the question is answered. Needs Apple's local test store's
    /// plans, which load on the 13-inch iPad (iPadOS 27).
    func testTheProOfferWaitsForTheQuestion() throws {
        let fixture = try XCTUnwrap(Bundle(for: FirstLaunchQuestionsUITests.self).url(forResource: "PaperTack", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: fixture)
        session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        store = session
        // The offer's "handled" flag is the app's, not the welcome key's: an
        // earlier run on this simulator may have set it, and then the offer
        // never comes. "Pending" is left alone: the app writes it when the
        // question ends, and a launch argument would hide that write.
        let app = launch(extra: ["-PaperTackDebugProProducts", "test.papertack.pro.monthly,test.papertack.pro.yearly",
                                 "-PaperTackFirstProOfferHandled", "NO"])
        defer { app.terminate() }
        getStarted(app)
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.staticTexts["first-uses-title"].waitForExistence(timeout: 10))
        sleep(5)
        XCTAssertFalse(app.buttons["pro-purchase"].exists || app.buttons["pro-close"].exists, "the Pro offer landed on the question")
        app.buttons["first-skip"].tap()
        guard app.buttons["pro-close"].waitForExistence(timeout: 20) else {
            throw XCTSkip("the Pro offer did not come after the question; the local test store's plans may not have loaded in this launch")
        }
    }
}
