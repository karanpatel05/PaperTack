import XCTest
import PaperTackCore
import PaperTackStore
import StoreKitTest

/// Ads in the free version on iPhone and iPad. Google's test ads
/// (`-PaperTackDebugAds YES`) and the Pro boundary on
/// (`-PaperTackDebugProProducts`) against the plans in Apple's local test
/// store (`Tests/Fixtures/PaperTack.storekit`, `localStore()`): since
/// 2026-12-10 ads come only once the App Store has offered Pro's plans, so
/// product IDs no store has show none
/// (`testNoBannerWhileTheAppStoreOffersNoPlan`).
///
/// **Needs the network.** Google's consent check and its test ads come from
/// Google's servers. Where a step depends on them the failure says so.
/// Apple's tracking prompt is answered "Ask App Not to Track" when it comes;
/// it comes once per install. Screenshots: `/tmp/pn-ads-shots`.
///
/// No `async` `tearDown`: cleanup goes through `addTeardownBlock`.
@MainActor final class AdsUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// The plans in Apple's local test store.
    private let localProducts = "test.papertack.pro.monthly,test.papertack.pro.yearly"
    /// Product IDs no store has: StoreKit answers "free" and loads no plan,
    /// as in a country where Pro is not sold.
    private let unsoldProducts = "test.papertack.ads.monthly,test.papertack.ads.yearly"
    private var store: SKTestSession?

    /// Apple's local test store for the app under test, with nothing bought.
    /// Kept for the length of the test. Its plans reach the app under a UI
    /// test on iOS 27.0 (2026-12-10: every launch on the iPad Pro 13-inch,
    /// most on an iPhone 18 Pro). On iOS 26.5 from `xcodebuild` they never
    /// do, a fault Apple knows of: the session is made without an error and
    /// the app still loads no plan (`plansReachedTheApp`, `requireAdSlot`).
    private func localStore() throws {
        let fixture = try XCTUnwrap(Bundle(for: AdsUITests.self).url(forResource: "PaperTack", withExtension: "storekit"),
                                    "the StoreKit test file is not in the UI test bundle")
        let session: SKTestSession
        do {
            session = try SKTestSession(contentsOf: fixture)
        } catch {
            throw XCTSkip("Apple's local test store could not be set up on this simulator (\(error)). Without Pro's plans no ad shows, so this test needs it: run it on an iOS 27 simulator.")
        }
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        store = session
    }

    private static let noPlans = "Apple's local test store's plans did not reach the app in this launch. That is every launch on iOS 26.5 from xcodebuild (a fault Apple knows of) and some launches on an iOS 27 iPhone simulator (QA, 2026-12-10). Without Pro's plans no ad shows, which is the rule: this test proves nothing here. Run it again, on an iOS 27 simulator."

    /// Whether Pro's plans reached the app, read from the app itself:
    /// Profile offers Upgrade only with plans loaded. With none it says so
    /// and offers to try again.
    private func plansReachedTheApp(_ app: XCUIApplication) -> Bool {
        let profile = app.buttons["home-profile"]
        guard profile.waitForExistence(timeout: 10) else { return false }
        profile.tap()
        let done = app.buttons["profile-done"]
        guard done.waitForExistence(timeout: 10) else { return false }
        let reached = app.buttons["profile-upgrade"].waitForExistence(timeout: 8)
        done.tap()
        _ = done.waitForNonExistence(timeout: 5)
        return reached
    }

    /// The ad slot under the library. Its absence fails the test only where
    /// Pro's plans loaded; where the local test store did not reach the app
    /// the test is skipped with the reason, not passed.
    private func requireAdSlot(_ app: XCUIApplication) throws {
        if banner(app).waitForExistence(timeout: 30) { return }
        try XCTSkipUnless(plansReachedTheApp(app), Self.noPlans)
        XCTAssertTrue(banner(app).waitForExistence(timeout: 10), "no ad slot under the library although Pro's plans loaded")
    }

    private func seed() async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-ads-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let report = try store.assets.store(SyntheticDocuments.textPDF(pages: ["Quarterly report"]),
                                            kind: .pdf, originalFilename: "Report.pdf")
        _ = try await store.createItem(kind: .document, name: "Report", pages: [
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(report.id, index: 0)),
        ], assets: [report])
        return directory
    }

    /// `products`: the Pro product IDs this launch is configured with, or nil
    /// for a build that sells nothing.
    private func launch(_ library: URL, ads: Bool = true, products: String?, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-PaperTackLibraryPath", library.path, "-PaperTackDebugSkipWelcome", "YES",
                         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if ads { arguments += ["-PaperTackDebugAds", "YES"] }
        if let products { arguments += ["-PaperTackDebugProProducts", products] }
        app.launchArguments = arguments + extra
        app.launch()
        return app
    }

    /// Polls `condition` until it holds or `timeout` passes.
    private func eventually(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            usleep(250_000)
        }
        return condition()
    }

    private func banner(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["ad-banner"].firstMatch
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/pn-ads-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(name).png"))
    }

    /// Google's consent messages and Apple's tracking prompt, if one comes
    /// within `timeout`. Google's message for its sample app is an explainer
    /// before Apple's prompt ("Our app wants to stay free for you",
    /// Continue), shown by Google's consent SDK in the app; the prompt is the
    /// system's, declined.
    @discardableResult
    private func declineTrackingIfAsked(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let decline = springboard.buttons["Ask App Not to Track"]
        let explainer = app.buttons["Continue"]
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if explainer.exists, explainer.isHittable {
                snap(app, "consent-explainer")
                // Google's message is a web view that redraws: a tap on the
                // element looks it up again and can miss it, so tap where it is.
                let frame = explainer.frame
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
                return true
            }
            if decline.exists {
                decline.tap()
                return true
            }
            usleep(250_000)
        } while Date() < deadline
        return false
    }

    /// The banner's state once Google's consent has allowed ads: `loading`,
    /// `shown` or `empty`. `waiting` means it never got that far.
    private func bannerStateOnceReady(_ app: XCUIApplication, timeout: TimeInterval = 120) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        var value: String?
        while Date() < deadline {
            if banner(app).exists { value = banner(app).value as? String }
            if let value, value != "waiting" { return value }
            declineTrackingIfAsked(in: app, timeout: 0.5)
        }
        return value
    }

    func testNoBannerWhileProCannotBeBought() async throws {
        let app = launch(try await seed(), products: nil)
        defer { app.terminate() }
        XCTAssertTrue(app.descendants(matching: .any)[isPad ? "sidebar-home" : "home-greeting"].waitForExistence(timeout: 30))
        sleep(4)
        XCTAssertFalse(banner(app).exists, "an ad nobody could buy their way out of")
        XCTAssertFalse(declineTrackingIfAsked(in: app, timeout: 1), "asked to track with no ads to show")
        snap(app, "no-boundary")
    }

    /// Owner, 2026-12-10 (sold in every country): product IDs in the build
    /// are not enough. Here no store has the plans, as in a country where Pro
    /// is not sold: the paywall has nothing to sell, so no ad slot, no
    /// consent form and no tracking prompt. Needs no network.
    func testNoBannerWhileTheAppStoreOffersNoPlan() async throws {
        let app = launch(try await seed(), products: unsoldProducts)
        defer { app.terminate() }
        XCTAssertTrue(app.descendants(matching: .any)[isPad ? "sidebar-home" : "home-greeting"].waitForExistence(timeout: 30))
        // StoreKit's answer, and room for a slot to come if one wrongly did.
        sleep(8)
        XCTAssertFalse(banner(app).exists, "an ad where Pro's plans did not load: nobody here could buy their way out of it")
        XCTAssertFalse(declineTrackingIfAsked(in: app, timeout: 1), "asked to track with no ads to show")
        snap(app, "no-plans")
        let profile = app.buttons["home-profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        XCTAssertTrue(app.buttons["profile-done"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["profile-ad-privacy"].exists, "Google's consent was asked with no ads to show")
        // Profile has nothing to sell here either: with no plan loaded it
        // says so and offers to try again, with no Upgrade. That shows this
        // launch is the case under test.
        sleep(2)
        XCTAssertFalse(app.buttons["profile-upgrade"].exists, "Profile offers Pro, so its plans loaded: this is not the case under test")
        XCTAssertFalse(app.buttons["pro-purchase"].exists)
        snap(app, "no-plans-profile")
    }

    func testNoBannerInABuildWithoutAdUnits() async throws {
        try localStore()
        let app = launch(try await seed(), ads: false, products: localProducts)
        defer { app.terminate() }
        XCTAssertTrue(app.descendants(matching: .any)[isPad ? "sidebar-home" : "home-greeting"].waitForExistence(timeout: 30))
        sleep(4)
        XCTAssertFalse(banner(app).exists)
        XCTAssertFalse(declineTrackingIfAsked(in: app, timeout: 1), "asked to track in a build without ads")
        // With no plan loaded there would be no banner whatever the build:
        // only with them does this show that a build without units asks for none.
        try XCTSkipUnless(plansReachedTheApp(app), Self.noPlans)
    }

    func testAFreeUserGetsTheBannerInTheLibraryAndNotInADocument() async throws {
        try localStore()
        let app = launch(try await seed(), products: localProducts)
        defer { app.terminate() }
        try requireAdSlot(app)
        let state = bannerStateOnceReady(app)
        XCTAssertNotNil(state)
        XCTAssertNotEqual(state, "waiting", "Google's consent never allowed ads (network?)")
        // Give a test ad a moment to fill, for the screenshot.
        for _ in 0..<20 where (banner(app).value as? String) == "loading" { usleep(500_000) }
        snap(app, "library-\(banner(app).value as? String ?? "none")")
        if !isPad {
            XCTAssertTrue(app.buttons["home-files"].isHittable, "the banner covered the bottom bar")
        }

        // An opened document covers the slot.
        app.terminate()
        let reopened = launch(try await seed(), products: localProducts, extra: ["-PaperTackDebugOpenItem", "Report"])
        XCTAssertTrue(reopened.buttons["editor-export"].waitForExistence(timeout: 30))
        sleep(2)
        XCTAssertFalse(banner(reopened).exists && banner(reopened).isHittable, "a banner over the document")
        snap(reopened, "document")
        reopened.terminate()
    }

    /// Copy is the export with no system sheet to drive. The pacing's stored
    /// time is overridden for this launch (an argument hides it) so an
    /// earlier run within five minutes does not hold the ad back. The
    /// document is opened from the library, as a person would, after the
    /// banner there has gathered consent and started the SDK.
    func testAFullScreenAdFollowsAFinishedExport() async throws {
        try localStore()
        let app = launch(try await seed(), products: localProducts, extra: ["-PaperTackAdsInterstitialLastShown", ""])
        defer { app.terminate() }
        try requireAdSlot(app)
        XCTAssertNotEqual(bannerStateOnceReady(app), "waiting", "Google's consent never allowed ads (network?)")
        // The SDK loads a full-screen ad in the background.
        sleep(8)
        let report = app.staticTexts["Report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 10), "Report is not in the library")
        report.tap()
        XCTAssertTrue(app.buttons["editor-export"].waitForExistence(timeout: 30), "the document did not open")
        app.buttons["editor-export"].tap()
        let copy = app.buttons["export-destination-copy"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "no Copy in Export")
        copy.tap()
        XCTAssertTrue(app.descendants(matching: .any)["export-copied"].waitForExistence(timeout: 30), "the export was not copied")
        snap(app, "export-copied")
        app.buttons["Done"].firstMatch.tap()
        // The sheet goes first: nothing may cover it.
        let sheet = app.descendants(matching: .any)["export-copied"]
        XCTAssertTrue(eventually(10) { !sheet.exists }, "the export sheet did not close")

        // Then Google's test interstitial over the document, with its own
        // close button ("Close Advertisement", counting down).
        let close = app.buttons["Close Advertisement"]
        let shown = close.waitForExistence(timeout: 20)
        snap(app, "after-export")
        let tree = URL(fileURLWithPath: "/tmp/pn-ads-shots/\(isPad ? "ipad" : "iphone")-after-export-tree.txt")
        try? app.debugDescription.write(to: tree, atomically: true, encoding: .utf8)
        XCTAssertTrue(shown, "no full-screen ad after the export (network, or none loaded in time)")
        XCTAssertFalse(app.buttons["editor-export"].exists && app.buttons["editor-export"].isHittable,
                       "the document is still reachable under the ad")
    }

    /// Where Google's rules require a way back to the ad choices (here a US
    /// state with a privacy law, by Google's debug geography), Profile offers
    /// Ad Privacy Choices, and it opens Google's form over Profile.
    func testProfileOffersAdPrivacyChoicesWhereRequired() async throws {
        try localStore()
        let app = launch(try await seed(), products: localProducts, extra: ["-PaperTackDebugAdsGeography", "regulatedUSState"])
        defer { app.terminate() }
        try requireAdSlot(app)
        XCTAssertNotEqual(bannerStateOnceReady(app), "waiting", "Google's consent never allowed ads (network?)")
        let profile = app.buttons["home-profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        let row = app.buttons["profile-ad-privacy"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no Ad Privacy Choices in Profile")
        XCTAssertEqual(row.label, "Ad Privacy Choices")
        snap(app, "profile-ad-privacy")
        row.tap()
        // Google's form is presented over Profile, which leaves reach.
        let done = app.buttons["profile-done"]
        let covered = eventually(15) { !done.exists || !done.isHittable }
        snap(app, "privacy-form")
        XCTAssertTrue(covered, "Google's privacy form did not open")
    }

    /// In a build without ads Profile has no such row: Google's consent SDK
    /// is never asked.
    func testProfileHasNoAdPrivacyRowWithoutAds() async throws {
        try localStore()
        let app = launch(try await seed(), ads: false, products: localProducts)
        defer { app.terminate() }
        let profile = app.buttons["home-profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 30))
        profile.tap()
        XCTAssertTrue(app.buttons["profile-done"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["profile-ad-privacy"].exists)
        // As above: it shows something only where the plans loaded.
        try XCTSkipUnless(app.buttons["profile-upgrade"].waitForExistence(timeout: 8), Self.noPlans)
    }
}
