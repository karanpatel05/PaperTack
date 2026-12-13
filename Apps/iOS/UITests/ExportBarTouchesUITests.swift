import XCTest
import PaperTackCore
import PaperTackStore

/// The Export sheet's bar of actions, pinned at the foot on a phone, takes
/// the touches across its whole area, the strip under its buttons included.
/// It used to be painted down to the screen's edge while taking touches only
/// as far as its buttons: a tap in the strip below them went through to the
/// form behind and switched off "Allow copying", which the reader could not
/// see (QA 3, 2026-12-11, iPhone 18 Pro).
@MainActor final class ExportBarTouchesUITests: XCTestCase {
    private func openExport() async throws -> XCUIApplication {
        let directory = URL(fileURLWithPath: "/tmp/papertack-export-bar-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: ["One", "Two", "Three"]), kind: .pdf,
                                           originalFilename: "Statement.pdf")
        _ = try await store.createItem(kind: .document, name: "Statement", pages: (0..<3).map {
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Statement", "-PaperTackDebugShowExport", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        if !app.buttons["export-format-pdf"].waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(app.buttons["export-format-pdf"].waitForExistence(timeout: 30), "the export sheet did not open")
        return app
    }

    func testATapUnderTheBarsButtonsReachesNothingBehindIt() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the bar is pinned at the foot of a phone's sheet")
        let app = try await openExport()
        defer { app.terminate() }
        let copying = app.switches["export-allow-copying"], save = app.buttons["export-destination-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), "no bar")
        let window = app.windows.firstMatch.frame
        let stripTop = save.frame.maxY + 4, stripBottom = window.maxY - 2
        try XCTSkipUnless(stripBottom - stripTop > 12, "no strip under the bar's buttons on this phone")
        // The form is made as it scrolls: bring the switch into it first.
        // Drags start on the form's left side (a drag that starts on a
        // switch moves the switch).
        let form = app.collectionViews.containing(.button, identifier: "export-format-pdf").firstMatch
        func drag(_ dy: CGFloat) {
            let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
            start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: 300, thenHoldForDuration: 0.4)
        }
        for _ in 0..<10 where !copying.exists { drag(-150) }
        XCTAssertTrue(copying.exists, "no reader limits for a PDF")
        let before = copying.value as? String
        XCTAssertEqual(before, "1", "copying does not start allowed")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "export-bar-before-taps"; shot.lifetime = .keepAlways; add(shot)
        // Taps down the strip under the bar's buttons, every 6 points, at the
        // switch's x (its knob sits at the row's trailing edge; a tap on a
        // Toggle's words does not flip it). With the bar laid over the form
        // the switch lies behind the strip as the sheet opens, and the tap
        // that lands on its knob flips it (QA 3: about y 872 on an iPhone 18
        // Pro); with the bar below the form nothing is there. No dragging to
        // place it: a drag cannot set a position that finely, and a short
        // one lands as a tap on the password field.
        let x = copying.frame.maxX - 40
        var y = stripTop + 3
        while y <= stripBottom {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
            usleep(400_000)
            let now = copying.value as? String
            XCTAssertEqual(now, before, "a tap at y \(y), under the bar's buttons, switched Allow copying behind the bar")
            if now != before { break }
            y += 6
        }
    }
}
