import XCTest

/// Manage Subscription on iPhone and iPad opens StoreKit's own sheet in the
/// app (the owner's TestFlight testing, 2026-12-14): the App Store's account
/// page, which the button used to open in Safari, does not list TestFlight
/// purchases. The real sheet needs a device signed in to the App Store; here
/// the test checks the reader stays in PaperTack instead of being sent to
/// Safari, and keeps a picture of what the simulator shows.
@MainActor final class ManageSubscriptionUITests: XCTestCase {
    func testManageSubscriptionStaysInTheApp() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", "/tmp/papertack-manage-\(UUID().uuidString)",
                               "-PaperTackDebugSkipWelcome", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        let profile = app.descendants(matching: .any)["home-profile"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 30), "no Profile on Home")
        profile.tap()
        let manage = app.descendants(matching: .any)["pro-manage"].firstMatch
        XCTAssertTrue(manage.waitForExistence(timeout: 10), "no Manage Subscription on Profile")
        manage.tap()
        sleep(3)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "manage-subscription"; shot.lifetime = .keepAlways; add(shot)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertNotEqual(safari.state, .runningForeground, "Manage Subscription sent the reader to Safari")
        XCTAssertEqual(app.state, .runningForeground, "PaperTack left the front")
    }
}
