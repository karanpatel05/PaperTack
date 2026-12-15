import XCTest

/// Bold Text: PaperTack's own typeface follows the reader's setting. QA 3
/// found that turning Bold Text on in Settings changed nothing in the app's
/// text: iOS makes only the system's fonts heavier. `-PaperTackDebugBoldText
/// YES` turns it on as the app's views see it, without the device's Settings
/// (debug builds only). Heavier words hold more ink, so the test reads Home:
/// the greeting, which sets its own weight, and the line under it, which
/// takes the style's. Ink, not width: semibold to bold hardly widens this
/// face (the greeting went from 164 to 165 points).
@MainActor final class BoldTextUITests: XCTestCase {
    private struct Words { let greeting: Int; let subtitle: Int; let widths: String }

    /// The element's pixels darker than the middle grey.
    private func ink(of element: XCUIElement) -> Int {
        guard let image = element.screenshot().image.cgImage else { return 0 }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var dark = 0
        for index in stride(from: 0, to: pixels.count, by: 4)
        where Int(pixels[index]) * 299 + Int(pixels[index + 1]) * 587 + Int(pixels[index + 2]) * 114 < 128_000 {
            dark += 1
        }
        return dark
    }

    private func homeWords(boldText: Bool, _ name: String) -> Words {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", "/tmp/papertack-bold-\(UUID().uuidString)",
                               "-PaperTackDebugSkipWelcome", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-PaperTackDebugBoldText", boldText ? "YES" : "NO"]
        app.launch()
        defer { app.terminate() }
        let greeting = app.staticTexts["home-greeting"]
        let subtitle = app.staticTexts["A little space for what matters."]
        XCTAssertTrue(greeting.waitForExistence(timeout: 30), "no greeting on Home")
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5), "no line under the greeting")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        return Words(greeting: ink(of: greeting), subtitle: ink(of: subtitle),
                     widths: "widths \(greeting.frame.width) and \(subtitle.frame.width) pt")
    }

    func testBoldTextMakesTheAppsOwnWordsHeavier() {
        let regular = homeWords(boldText: false, "home-bold-text-off")
        let bold = homeWords(boldText: true, "home-bold-text-on")
        XCTAssertGreaterThan(Double(bold.greeting), Double(regular.greeting) * 1.05,
                             "the greeting's ink: \(bold.greeting) px with Bold Text, \(regular.greeting) without (\(bold.widths); \(regular.widths))")
        XCTAssertGreaterThan(Double(bold.subtitle), Double(regular.subtitle) * 1.05,
                             "the line under it: \(bold.subtitle) px with Bold Text, \(regular.subtitle) without (\(bold.widths); \(regular.widths))")
    }
}
