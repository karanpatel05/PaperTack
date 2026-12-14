import UIKit
import XCTest

/// The scanner review's header and zoom controls at the largest text size
/// (QA 3, iPhone 17 Pro, 2026-12-13): the title was cut to "Scan E…",
/// "Save…" put its "…" on a second line inside the button, and the zoom
/// controls sat over the small page. The review is reached through the
/// stand-in pictures (`-PaperTackDebugScannerImages`), as in
/// `ScannerPresetsLargestTextUITests`.
@MainActor final class ScannerReviewLargestTextUITests: XCTestCase {
    private static let words: [String: (title: String, save: String)] = [
        "en": ("Scan Edit", "Save…"),
        "fr": ("Modifier le scan", "Enregistrer…"),
        "es": ("Editar escaneo", "Guardar…"),
    ]

    /// The stand-in page, made in each test and removed after it. (Kept in a
    /// stored property set from `setUpWithError`, which is not on the main
    /// actor, it built with three warnings; QA 3, 2026-12-13.)
    private func makeFixture() throws -> URL {
        let fixture = URL(fileURLWithPath: "/tmp/papertack-scanner-review-\(UUID().uuidString).png")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 320), format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 240, height: 320))
            UIColor.darkGray.setFill(); context.fill(CGRect(x: 24, y: 36, width: 160, height: 12))
        }
        try XCTUnwrap(image.pngData()).write(to: fixture)
        addTeardownBlock { try? FileManager.default.removeItem(at: fixture) }
        return fixture
    }

    private func reviewAtTheLargestSize(_ language: String, fixture: URL) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", "/tmp/papertack-scanner-review-\(UUID().uuidString)",
                               "-PaperTackDebugSkipWelcome", "YES", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", language == "en" ? "en_US" : language,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-PaperTackDebugScannerImages", fixture.path,
                               "-scanner.defaultMode", "document", "-scanner.defaultPreset", "original",
                               "-scanner.autoOnEntry", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["scanner.finish"].waitForExistence(timeout: 25), "\(language): no review screen")
        return app
    }

    /// The title's words whole, read from the picture, and "Save…" on one
    /// line: its button no taller than the name field below, one line of
    /// larger text. (A wrapped "…" is no letter, so reading cannot see it.)
    func testTheHeaderKeepsItsWordsWholeAtTheLargestTextSize() throws {
        let fixture = try makeFixture()
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            let app = reviewAtTheLargestSize(language, fixture: fixture)
            let (titleText, saveText) = try XCTUnwrap(Self.words[language])
            let title = app.staticTexts[titleText].firstMatch
            if title.waitForExistence(timeout: 5) {
                let (missing, read) = try title.wordsNotWhole(of: [titleText])
                if !missing.isEmpty { broken.append("\(language) title: \(missing) (read: \(read))") }
            } else {
                broken.append("\(language) title: not found")
            }
            let save = app.buttons["scanner.finish"]
            let (missing, read) = try save.wordsNotWhole(of: [saveText])
            if !missing.isEmpty { broken.append("\(language) Save: \(missing) (read: \(read))") }
            let name = app.textFields["scanner.name"]
            if name.waitForExistence(timeout: 5), save.frame.height > name.frame.height + 2 {
                broken.append("\(language) Save: \(Int(save.frame.height)) pt tall, over one line (the name field is \(Int(name.frame.height)))")
            }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "\(language)-scanner-review-header"; shot.lifetime = .keepAlways; add(shot)
            app.terminate()
        }
        XCTAssertTrue(broken.isEmpty, "The header at the largest text size:\n" + broken.joined(separator: "\n"))
    }

    /// On a phone at the largest size the page is small: the zoom controls
    /// stay beside it, not over it. (On an iPad they sit over a large page's
    /// corner, as at the ordinary sizes.)
    func testTheZoomControlsStayOffThePageOnAPhone() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("A phone's check") }
        let fixture = try makeFixture()
        let app = reviewAtTheLargestSize("en", fixture: fixture)
        let preview = app.descendants(matching: .any)["scanner.preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 10), "no page preview")
        var over: [String] = []
        for id in ["scanner.zoom.out", "scanner.zoom.fit", "scanner.zoom.in"] {
            let control = app.buttons[id]
            XCTAssertTrue(control.waitForExistence(timeout: 5), "\(id) not found")
            if control.frame.intersects(preview.frame.insetBy(dx: 1, dy: 1)) {
                over.append("\(id) \(control.frame) over the page \(preview.frame)")
            }
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "scanner-review-zoom"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(over.isEmpty, over.joined(separator: "\n"))
    }
}
