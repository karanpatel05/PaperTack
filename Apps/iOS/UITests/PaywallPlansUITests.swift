import XCTest
import PaperTackCore
import PaperTackStore
import StoreKitTest

/// When the paywall opens, both plans with their prices, the billing line
/// (with the free week where it applies) and the button that buys are in
/// sight without scrolling, at the ordinary text size on a phone and an
/// iPad, and stay in sight while the list of what Pro unlocks scrolls
/// (QA 3, 2026-12-11: the list filled the sheet and was cut at "Sign
/// documents"; a reader had to scroll past all of it to find a way to buy).
/// At the accessibility sizes the plans scroll with the rest, but must still
/// be reachable.
///
/// Pro's plans come from Apple's local test store made here
/// (`Tests/Fixtures/PaperTack.storekit`, as `AdsUITests` does). They reach
/// the app under a UI test on iOS 27 simulators, and never on iOS 26.5 from
/// `xcodebuild`: where they did not load, the test is skipped with the
/// reason, not passed. Run it on the iPad Pro 13-inch or the iPhone 18 Pro.
@MainActor final class PaywallPlansUITests: XCTestCase {
    private let localProducts = "test.papertack.pro.monthly,test.papertack.pro.yearly"
    private var store: SKTestSession?

    private static let noPlans = "Apple's local test store's plans did not reach the app in this launch (every launch on iOS 26.5 from xcodebuild, some on an iOS 27 iPhone). Without plans the paywall has nothing to show in sight: this test proves nothing here. Run it again, on an iOS 27 simulator."

    private func localStore() throws {
        let fixture = try XCTUnwrap(Bundle(for: PaywallPlansUITests.self).url(forResource: "PaperTack", withExtension: "storekit"),
                                    "the StoreKit test file is not in the UI test bundle")
        let session: SKTestSession
        do {
            session = try SKTestSession(contentsOf: fixture)
        } catch {
            throw XCTSkip("Apple's local test store could not be set up on this simulator (\(error)): run it on an iOS 27 simulator.")
        }
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        store = session
    }

    private func seed() async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-paywall-plans-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let data = SyntheticDocuments.textPDF(pages: ["Quarterly report"])
        let asset = try store.assets.store(data, kind: .pdf, originalFilename: "Statement.pdf")
        _ = try await store.createItem(kind: .document, name: "Statement", pages: [
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: 0)),
        ], assets: [asset])
        return directory
    }

    private func launch(_ library: URL, language: String, size: String, openItem: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", library.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_US",
                               "-UIPreferredContentSizeCategoryName", size,
                               // The boundary on against the local test store's plans; nothing is bought.
                               "-PaperTackDebugProProducts", localProducts]
        if let openItem { app.launchArguments += ["-PaperTackDebugOpenItem", openItem] }
        app.launch()
        return app
    }

    /// Opens the paywall from Profile's Upgrade. Profile offers Upgrade to a
    /// free reader whether or not the plans have loaded (`3f7e88a`), so
    /// whether they came is judged on the paywall itself (`plansOrSkip`).
    private func openFromProfile(_ app: XCUIApplication) throws {
        let profile = app.buttons["home-profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 20), "no Profile button")
        profile.tap()
        let upgrade = app.buttons["profile-upgrade"]
        guard upgrade.waitForExistence(timeout: 10) else { throw XCTSkip(Self.noPlans) }
        upgrade.tap()
    }

    /// The paywall's line when the store gave it no plans, in each language
    /// the cases use (`pro.proUnavailable`).
    private static let unavailableLines = [
        "Subscriptions are unavailable right now. You can continue with Free.",
        "Les abonnements sont indisponibles pour le moment. Vous pouvez continuer gratuitement.",
        "Las suscripciones no están disponibles ahora. Puedes continuar gratis.",
    ]

    /// The paywall is open and has its plans; or it says there are none to
    /// buy, and the case is skipped with the reason. On iOS 26.5 Apple's
    /// local test store gives no plans, and the paywall opened saying so
    /// while the cases failed "the paywall did not open" (QA 3, 2026-12-15).
    private func plansOrSkip(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertTrue(app.descendants(matching: .any)["pro-paywall"].waitForExistence(timeout: 15),
                      "the paywall did not open", file: file, line: line)
        if app.buttons["pro-plan-yearly"].waitForExistence(timeout: 15) { return }
        let unavailable = app.staticTexts.matching(NSPredicate(format: "label IN %@", Self.unavailableLines)).firstMatch
        if unavailable.exists { throw XCTSkip(Self.noPlans) }
        XCTFail("the paywall is open with neither its plans nor its line saying there are none", file: file, line: line)
    }

    /// Both plans, the billing line and the button: on screen, inside the
    /// window, and hittable, with no scroll. A view scrolled out of its
    /// scroll view's visible area is not hittable.
    private func expectPlansInSight(_ app: XCUIApplication, _ when: String,
                                    file: StaticString = #filePath, line: UInt = #line) {
        let buy = app.buttons["pro-purchase"]
        guard buy.waitForExistence(timeout: 15) else {
            return XCTFail("no purchase button \(when)", file: file, line: line)
        }
        let window = app.windows.firstMatch.frame
        let wanted: [(String, XCUIElement)] = [
            ("the yearly plan", app.buttons["pro-plan-yearly"]), ("the monthly plan", app.buttons["pro-plan-monthly"]),
            ("the billing line", app.staticTexts["pro-billing"]), ("the purchase button", buy),
        ]
        for (name, element) in wanted {
            XCTAssertTrue(element.exists && element.isHittable && window.contains(element.frame),
                          "\(name) is not in sight \(when) (frame \(element.frame), window \(window))", file: file, line: line)
        }
    }

    /// The purchase button's words are light on the accent by day: the
    /// brightest pixel in the middle of the button is near white. Opened
    /// from Profile they took the presenter's navy and read dark on purple
    /// (PM, 2026-12-12); then the brightest pixel there is the fill itself.
    private func expectLegiblePurchaseWords(_ app: XCUIApplication, _ when: String,
                                            file: StaticString = #filePath, line: UInt = #line) {
        let buy = app.buttons["pro-purchase"]
        guard buy.exists, let image = buy.screenshot().image.cgImage else {
            return XCTFail("no purchase button to look at \(when)", file: file, line: line)
        }
        let inner = CGRect(x: image.width / 4, y: image.height * 3 / 10, width: image.width / 2, height: image.height * 2 / 5).integral
        guard let middle = image.cropping(to: inner) else { return XCTFail("could not crop the button", file: file, line: line) }
        let width = middle.width, height = middle.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(middle, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var brightest = 0
        for i in stride(from: 0, to: pixels.count, by: 4) { brightest = max(brightest, min(Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))) }
        XCTAssertGreaterThan(brightest, 220, "the purchase button's words are not light on the accent \(when) (brightest channel \(brightest))",
                             file: file, line: line)
    }

    private func picture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    /// A held flick up the paywall's own list (not a screen under the
    /// sheet): a quarter of it at 400 points a second, held 0.3 s, the way
    /// that never left a sheet stuck (TEST_MATRIX, 2026-12-11).
    private func flickTheListUp(_ app: XCUIApplication) {
        let list = app.scrollViews.containing(.button, identifier: "pro-continue-free").firstMatch
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -list.frame.height * 0.25)),
                    withVelocity: 400, thenHoldForDuration: 0.3)
    }

    func testThePlansAreInSightWhenThePaywallOpens() async throws {
        for language in ["en", "fr", "es"] {
            try localStore()
            let library = try await seed()
            let app = launch(library, language: language, size: "UICTContentSizeCategoryL")
            defer { app.terminate() }
            try openFromProfile(app)
            try plansOrSkip(app)
            let buy = app.buttons["pro-purchase"]
            XCTAssertTrue(buy.waitForExistence(timeout: 15), "no purchase button in \(language)")
            sleep(1) // the sheet's own rise
            picture(app, "paywall-plans-\(language)")
            expectPlansInSight(app, "when the paywall opens in \(language)")
            expectLegiblePurchaseWords(app, "from Profile in \(language)")
            // The reasons as well as the price: the list's first rows lie
            // above the plans, below the bar, when it opens (PM, 2026-12-12).
            let plansTop = app.buttons["pro-plan-yearly"].frame.minY, barFoot = app.navigationBars.firstMatch.frame.maxY
            for row in ["pro-benefit-notebooks", "pro-benefit-sync"] {
                let line = app.descendants(matching: .any)[row]
                XCTAssertTrue(line.exists && line.frame.minY >= barFoot - 1 && line.frame.maxY <= plansTop + 1,
                              "\(row) is not in sight above the plans when the paywall opens in \(language)")
            }
            // The list scrolls; the plans and the button stay where they are.
            let before = buy.frame
            flickTheListUp(app)
            sleep(1)
            picture(app, "paywall-plans-\(language)-scrolled")
            expectPlansInSight(app, "after the list scrolled in \(language)")
            XCTAssertEqual(buy.frame.minY, before.minY, accuracy: 1, "the purchase button moved with the list in \(language)")
        }
    }

    /// A refusal adds its line to the top of the paywall; the plans are
    /// still in sight.
    func testThePlansAreInSightWhenARefusalOpensThePaywall() async throws {
        try localStore()
        let app = launch(try await seed(), language: "en", size: "UICTContentSizeCategoryL", openItem: "Statement")
        defer { app.terminate() }
        guard app.images["document-page-image"].waitForExistence(timeout: 30) else { return XCTFail("no document") }
        let compress = app.buttons["utilities-compress"]
        app.revealInDocumentTools(compress)
        compress.tap()
        let locked = app.descendants(matching: .any)["pro-locked-feature"]
        XCTAssertTrue(locked.waitForExistence(timeout: 15), "Compress opened without a subscription")
        sleep(2)
        // What a reader sees first, plans or not (the foot says so when the
        // App Store offered none).
        picture(app, "paywall-plans-refused-compress-at-opening")
        try plansOrSkip(app)
        sleep(1)
        picture(app, "paywall-plans-refused-compress")
        expectPlansInSight(app, "when a refusal opens the paywall")
    }

    /// At the largest text size the plans may scroll with the rest; the
    /// first plan and the button must still be reachable.
    func testAtTheLargestTextSizeThePlansCanBeReached() async throws {
        try localStore()
        let app = launch(try await seed(), language: "es", size: "UICTContentSizeCategoryAccessibilityXXXL")
        defer { app.terminate() }
        try openFromProfile(app)
        try plansOrSkip(app)
        let yearly = app.buttons["pro-plan-yearly"], buy = app.buttons["pro-purchase"]
        sleep(1)
        picture(app, "paywall-plans-es-xxxl")
        var flicks = 0
        while !yearly.isHittable, flicks < 30 { flickTheListUp(app); flicks += 1 }
        XCTAssertTrue(yearly.isHittable, "the yearly plan could not be reached in \(flicks) flicks")
        while !buy.isHittable, flicks < 40 { flickTheListUp(app); flicks += 1 }
        XCTAssertTrue(buy.isHittable, "the purchase button could not be reached in \(flicks) flicks")
        picture(app, "paywall-plans-es-xxxl-reached")
    }
}
