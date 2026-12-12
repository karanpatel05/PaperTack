import XCTest
import PaperTackCore
import PaperTackStore

/// The Sign panel stays open beside the page on an iPad. With it open the
/// reader can go to another page, and the signature then goes on the page
/// being read when it is placed. QA 3, 2026-12-11: opened on page 3, page 1
/// brought into reading with the arrows, Place put the signature on page 3.
@MainActor final class SignaturePageUITests: XCTestCase {
    private func waitForPage(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let page = app.images["document-page-image"]
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !(page.exists && page.firstMatch.label == label) { usleep(100_000) }
        XCTAssertEqual(page.exists ? page.firstMatch.label : "<absent>", label, file: file, line: line)
    }

    func testASignatureGoesOnThePageBeingReadWhenItIsPlaced() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad,
                          "on a phone the Sign panel covers the page, which cannot change under it")
        let directory = URL(fileURLWithPath: "/tmp/papertack-signpage-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: ["First page", "Second page", "Third page"]),
                                           kind: .pdf, originalFilename: "Lease.pdf")
        let item = try await store.createItem(kind: .document, name: "Lease", pages: (0..<3).map {
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        try await store.saveSignature(SavedSignature(name: "Ana Ruiz", strokes: [
            InkStroke(tool: .pen, color: .black, width: 0.02, points: [InkPoint(x: 0, y: 0.2), InkPoint(x: 1, y: 0)]),
        ]))
        let pages = try await store.pages(of: item.id)
        XCTAssertEqual(pages.count, 3)

        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Lease", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 30), "the document did not open")
        waitForPage(app, "Page 1 of 3")

        // To page 3, and the Sign panel opened there.
        let next = app.buttons["editor-page-next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5), "no page arrows")
        next.tap()
        waitForPage(app, "Page 2 of 3")
        next.tap()
        waitForPage(app, "Page 3 of 3")
        let sign = app.buttons["editor-signature"]
        app.revealInDocumentTools(sign)
        sign.tap()
        let preview = app.descendants(matching: .any)["signature-preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 10), "the saved signature is not chosen")
        XCTAssertTrue(preview.label.hasSuffix("Page 3 of 3"), "the preview does not say it shows page 3: “\(preview.label)”")

        // Back to page 1 with the panel still open beside the page.
        let previous = app.buttons["editor-page-previous"].firstMatch
        previous.tap()
        waitForPage(app, "Page 2 of 3")
        previous.tap()
        waitForPage(app, "Page 1 of 3")
        XCTAssertTrue(preview.exists, "the Sign panel closed when the page changed")
        // The preview goes with the page being read, as the placement will.
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline, !preview.label.hasSuffix("Page 1 of 3") { usleep(200_000) }
        XCTAssertTrue(preview.label.hasSuffix("Page 1 of 3"), "the preview still shows the page the panel was opened on: “\(preview.label)”")

        let place = app.buttons["signature-place"]
        XCTAssertTrue(place.waitForExistence(timeout: 5) && place.isEnabled, "nothing to place the signature with")
        place.tap()

        // The library says where it went.
        var onFirst = 0, onThird = 0
        for _ in 0..<40 {
            onFirst = try await store.objects(on: pages[0].id).count
            onThird = try await store.objects(on: pages[2].id).count
            if onFirst + onThird > 0 { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "signature-placed"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertEqual(onThird, 0, "the signature went on the page the panel was opened on, not the page being read")
        XCTAssertEqual(onFirst, 1, "the signature is not on the page being read")
    }
}
