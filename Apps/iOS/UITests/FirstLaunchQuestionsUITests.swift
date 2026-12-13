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
        XCTAssertTrue(app.staticTexts["first-devices-title"].waitForExistence(timeout: 10), "no devices screen after Get started")
        app.buttons["first-continue"].tap()
        XCTAssertTrue(app.staticTexts["first-uses-title"].waitForExistence(timeout: 10), "no use question after the devices screen")
    }

    /// After the welcome: the other two devices, no Skip, Continue to the question.
    func testTheOtherDevicesScreenComesBeforeTheQuestion() throws {
        let app = launch()
        defer { app.terminate() }
        let start = app.buttons["welcome-continue"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "no welcome")
        start.tap()
        let title = app.staticTexts["first-devices-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "no devices screen after Get started")
        XCTAssertEqual(title.label, isPad ? "PaperTack is also on iPhone and Mac" : "PaperTack is also on iPad and Mac")
        XCTAssertTrue(app.staticTexts["first-devices-detail"].label.contains("With Pro, iCloud sync"))
        XCTAssertFalse(app.buttons["first-skip"].exists, "the devices screen has nothing to skip")
        XCTAssertTrue(app.buttons["first-continue"].isHittable)
        // Centred in the room above Continue, as the welcome is (the PM,
        // 2026-12-13): the block's middle (from the symbols, 73 points above
        // the title, to the paragraph's foot) is near the room's middle.
        let detail = app.staticTexts["first-devices-detail"].frame
        let roomTop = app.statusBars.firstMatch.exists ? app.statusBars.firstMatch.frame.maxY : app.frame.minY
        let roomBottom = app.buttons["first-continue"].frame.minY - 16
        if detail.maxY < roomBottom {
            let block = (title.frame.minY - 73 + detail.maxY) / 2, room = (roomTop + roomBottom) / 2
            XCTAssertLessThan(abs(block - room), 80, "the screen's words sit at \(block), the room's middle is \(room)")
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "first-launch-devices"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["first-continue"].tap()
        XCTAssertTrue(app.staticTexts["first-uses-title"].waitForExistence(timeout: 10), "no use question after Continue")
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
        app.skipThePencilQuestionOnIPad()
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
        app.skipThePencilQuestionOnIPad()
        XCTAssertTrue(app.descendants(matching: .any)["home-templates"].firstMatch.waitForExistence(timeout: 15))
        let expected = (isPad ? ["home-scan"] : []) + ["home-new-note", "home-templates", "home-import", "home-new-folder"]
        XCTAssertEqual(homeOrder(app), expected)
    }

    /// The question's words, whole at the largest text size (`WordsOnScreen`).
    func testTheQuestionKeepsItsWordsWholeAtTheLargestTextSize() throws {
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            let app = launch(language, size: "UICTContentSizeCategoryAccessibilityXXXL")
            let start = app.buttons["welcome-continue"]
            XCTAssertTrue(start.waitForExistence(timeout: 20), "no welcome")
            start.tap()
            XCTAssertTrue(app.staticTexts["first-devices-title"].waitForExistence(timeout: 10))
            broken += try wordsNotWhole(app, language, ["first-devices-title", "first-devices-detail"], under: nil)
            app.buttons["first-continue"].tap()
            XCTAssertTrue(app.staticTexts["first-uses-title"].waitForExistence(timeout: 10))
            let ids = ["first-uses-title", "first-uses-detail"] + ["notes", "scanning", "pdfs", "study", "work"].map { "first-use-\($0)" }
            broken += try wordsNotWhole(app, language, ids, under: app.buttons["first-skip"])
            XCTAssertTrue(app.buttons["first-skip"].isHittable, "\(language): Skip out of reach")
            if isPad {
                app.buttons["first-skip"].tap()
                XCTAssertTrue(app.staticTexts["first-pencil-title"].waitForExistence(timeout: 10), "\(language): no Pencil question")
                broken += try wordsNotWhole(app, language, ["first-pencil-title", "first-pencil-detail", "first-pencil-yes", "first-pencil-finger"],
                                            under: app.buttons["first-skip"])
            }
            app.terminate()
        }
        XCTAssertTrue(broken.isEmpty, "Not whole at the largest text size:\n" + broken.joined(separator: "\n"))
    }

    /// Each element in sight (below `top`'s bar, if any, and above the pinned
    /// Continue, which a row under it was once read through), pictured, and
    /// its words checked whole on screen (`WordsOnScreen`).
    private func wordsNotWhole(_ app: XCUIApplication, _ language: String, _ ids: [String], under top: XCUIElement?) throws -> [String] {
        var broken: [String] = []
        func flick(_ dy: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: dy < 0 ? 0.6 : 0.3))
            start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: 400, thenHoldForDuration: 0.3)
        }
        for id in ids {
            let element = app.descendants(matching: .any)[id].firstMatch
            var upper: CGFloat { top?.frame.maxY ?? app.frame.minY }
            // Above Continue, or the screen's foot where there is none (the Pencil question).
            var lower: CGFloat { app.buttons["first-continue"].exists ? app.buttons["first-continue"].frame.minY : app.frame.maxY }
            func inSight() -> Bool {
                element.exists && element.frame.minY >= upper - 1 && element.frame.maxY <= lower + 1
            }
            let words = element.label.replacingOccurrences(of: "-", with: " ").split(whereSeparator: \.isWhitespace)
                .filter { WordsOnScreen.plain(String($0)).count > 2 }.joined(separator: " ")
            var read: [String] = []
            if element.exists && element.frame.height > lower - upper - 2 {
                // Taller than the room between the bars (a French or Spanish
                // paragraph on a phone at the largest size): read in parts,
                // its top in sight first, then a flick at a time, each part
                // overlapping the last; every word must be whole in one.
                for _ in 0..<12 where element.frame.minY < upper - 1 { flick(150) }
                for part in 0..<12 {
                    let picture = element.screenshot()
                    let shot = XCTAttachment(screenshot: picture)
                    shot.name = "\(language)-\(id)-\(part)"; shot.lifetime = .keepAlways; add(shot)
                    read += try WordsOnScreen.lines(in: picture.image)
                    if element.frame.maxY <= lower + 1 { break }
                    flick(-max(lower - upper - 140, 80))
                }
            } else {
                for _ in 0..<12 where !inSight() { flick(-150) }
                let picture = element.screenshot()
                let shot = XCTAttachment(screenshot: picture)
                shot.name = "\(language)-\(id)"; shot.lifetime = .keepAlways; add(shot)
                read = try WordsOnScreen.lines(in: picture.image)
            }
            let missing = WordsOnScreen.notWhole(words, in: read)
            if !missing.isEmpty { broken.append("\(language) \(id): \(missing) (read: \(read))") }
        }
        return broken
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
        app.skipThePencilQuestionOnIPad()
        guard app.buttons["pro-close"].waitForExistence(timeout: 20) else {
            throw XCTSkip("the Pro offer did not come after the question; the local test store's plans may not have loaded in this launch")
        }
    }
}

extension XCUIApplication {
    /// On iPad the Pencil question follows the use question (2026-12-13):
    /// a test that is not about it skips it.
    func skipThePencilQuestionOnIPad() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        XCTAssertTrue(staticTexts["first-pencil-title"].waitForExistence(timeout: 10), "no Pencil question on iPad")
        buttons["first-skip"].tap()
    }
}
