import XCTest

/// Each refusal names what was refused, and each line of what Pro unlocks
/// reads whole, at the largest text size in en, fr and es (PM, 2026-12-11
/// and 12): read from pictures (`WordsOnScreen`), since an audit passes a
/// word broken in the middle. The paywall opens for each feature in turn
/// through the debug route `-PaperTackDebugShowPaywall` (debug builds only)
/// rather than by walking to each tool: that each tool refuses under its own
/// name is the unit tests' and `ProToolGateUITests`' business.
///
/// "No ads" is not read here: it is listed only where the build has an ad
/// service, which this launch does not start.
@MainActor final class ProWordsUITests: XCTestCase {
    /// The refusals that borrowed a neighbour's line until 2026-12-12.
    private static let refused = ["stamps", "stickers", "editPDF", "measure", "handwriting", "findRedact", "readerLimits"]

    private func launch(_ language: String, paywalls: [String], ai: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", "/tmp/papertack-pro-words-\(UUID().uuidString)",
                               "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_US",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-PaperTackDebugAI", ai,
                               "-PaperTackDebugShowPaywall", paywalls.joined(separator: ",")]
        app.launch()
        return app
    }

    /// The paywall's own scroll view, not one of the screens under the sheet.
    private func paywallList(_ app: XCUIApplication) -> XCUIElement {
        app.scrollViews.containing(.button, identifier: "pro-continue-free").firstMatch
    }

    /// The part of the paywall's list that is on screen, below the
    /// navigation bar.
    private func visibleArea(_ app: XCUIApplication) -> CGRect {
        var visible = paywallList(app).frame.intersection(app.windows.firstMatch.frame)
        let bar = app.navigationBars.firstMatch.frame
        if bar.maxY > visible.minY { visible = CGRect(x: visible.minX, y: bar.maxY, width: visible.width, height: visible.maxY - bar.maxY) }
        return visible
    }

    /// A quarter of the list at 400 points a second, held: a fast flick can
    /// leave a sheet stuck (TEST_MATRIX, 2026-12-11).
    private func flick(_ app: XCUIApplication, up: Bool) {
        let list = paywallList(app)
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let step = list.frame.height * 0.25
        start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: up ? -step : step)),
                    withVelocity: 400, thenHoldForDuration: 0.3)
    }

    /// Flicks the paywall until `element` lies wholly in view; false at once
    /// for an element taller than the view (`readTall` reads those).
    private func bringIntoView(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<30 {
            let visible = visibleArea(app), frame = element.frame
            if frame.height > visible.height { return false }
            if visible.contains(frame) { return true }
            flick(app, up: frame.midY > visible.midY)
        }
        return false
    }

    /// The lines read from pictures of the screen while `element`, taller
    /// than the view, goes by a quarter at a time from its top to its foot:
    /// a word cut by the screen's edge in one picture is whole in the next.
    private func readTall(_ element: XCUIElement, _ where_: String, in app: XCUIApplication) throws -> [String]? {
        for _ in 0..<30 {
            let visible = visibleArea(app), top = element.frame.minY
            if top >= visible.minY, top < visible.minY + visible.height * 0.3 { break }
            flick(app, up: top > visible.minY)
        }
        var read: [String] = []
        for step in 0..<20 {
            let picture = app.screenshot()
            read += try WordsOnScreen.lines(in: picture.image)
            let shot = XCTAttachment(screenshot: picture)
            shot.name = "\(where_)-\(step)"; shot.lifetime = .keepAlways; add(shot)
            if element.frame.maxY <= visibleArea(app).maxY { return read }
            flick(app, up: true)
        }
        return nil
    }

    /// The words of a label that are checked: a hyphen is a fair place for a
    /// line to break ("Password-" / "protected"), and a word of one or two
    /// letters cannot break in its middle, while the reading mistakes some
    /// ("y" read as a Cyrillic "у").
    private static func checked(_ label: String) -> String {
        label.replacingOccurrences(of: "-", with: " ").split(whereSeparator: \.isWhitespace)
            .filter { WordsOnScreen.plain(String($0)).count > 2 }.joined(separator: " ")
    }

    /// The words of `element`'s own label that the pictures do not show
    /// whole, as "where: words (read: …)"; nil when all are whole.
    private func notWhole(_ element: XCUIElement, _ where_: String, in app: XCUIApplication) throws -> String? {
        let words = Self.checked(element.label)
        if bringIntoView(element, in: app) {
            let shot = XCTAttachment(screenshot: element.screenshot())
            shot.name = where_; shot.lifetime = .keepAlways; add(shot)
            let (missing, read) = try element.wordsNotWhole(of: [words])
            return missing.isEmpty ? nil : "\(where_): \(missing) not whole (read: \(read))"
        }
        guard let read = try readTall(element, where_, in: app) else {
            return "\(where_): could not be read to its foot"
        }
        let missing = WordsOnScreen.notWhole(words, in: read)
        return missing.isEmpty ? nil : "\(where_): \(missing) not whole (read in pieces: \(read))"
    }

    private func read(_ language: String, paywalls: [String], ai: String, into broken: inout [String]) throws {
        let app = launch(language, paywalls: paywalls, ai: ai)
        defer { app.terminate() }
        let locked = app.descendants(matching: .any)["pro-locked-feature"]
        for (index, feature) in paywalls.enumerated() {
            let shown = expectation(for: NSPredicate(format: "exists == true AND value == %@", feature), evaluatedWith: locked)
            guard XCTWaiter().wait(for: [shown], timeout: 20) == .completed else {
                broken.append("\(language) \(feature): the paywall naming it did not open")
                return
            }
            if let fault = try notWhole(locked, "\(language)-\(ai)-refused-\(feature)", in: app) { broken.append(fault) }
            if index == 0 {
                // The list, once per launch: every line of what Pro unlocks.
                let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'pro-benefit-'"))
                let count = rows.count
                if count < 8 { broken.append("\(language) \(ai): only \(count) lines of what Pro unlocks were found") }
                for row in 0..<count {
                    let line = rows.element(boundBy: row)
                    if let fault = try notWhole(line, "\(language)-\(ai)-\(line.identifier)", in: app) { broken.append(fault) }
                }
            }
            app.buttons["pro-close"].tap()
        }
    }

    func testEachRefusalAndEachLineIsWholeAtTheLargestTextSize() throws {
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            // Key Details' wording of the details line where on-device AI
            // runs ("fake" stands in for it) …
            try read(language, paywalls: Self.refused + ["keyDetails"], ai: "fake", into: &broken)
            // … and Extract Details' wording where it does not.
            try read(language, paywalls: ["keyDetails"], ai: "notEligible", into: &broken)
        }
        XCTAssertTrue(broken.isEmpty, "Not whole at the largest text size:\n" + broken.joined(separator: "\n"))
    }
}
