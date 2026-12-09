import CoreGraphics
import UIKit
import XCTest
import PaperTackCore
import PaperTackStore

/// Redacting a page of a ready-made document, through the app: the page is
/// flattened into a picture, and its paper is the right way up in it. Until
/// 2026-12-08 the paper of every notebook page came out upside down
/// (`PageRenderer.uprightSourceRaster`), which a unit test now covers; QA
/// could not see it through the app, so this does.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class TemplateRedactionUITests: XCTestCase {
    func testARedactedInvoicePageKeepsItsHeaderAtItsHead() async throws {
        let directory = URL(fileURLWithPath: "/tmp/papertack-redact-template-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let size = LibraryStore.notebookPageSize
        let item = try await store.createNotebook(named: "Invoice", folderID: nil,
                                                  pages: [.init(template: .docInvoice, headings: [])])
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Invoice", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["studio-tool-lasso"].waitForExistence(timeout: 30), "the notebook did not open")

        let redact = app.buttons["utilities-redact"]
        app.revealInDocumentTools(redact)
        redact.tap()
        let page = app.descendants(matching: .any)["redact-page"]
        XCTAssertTrue(page.waitForExistence(timeout: 30), "the Redact screen did not open")
        // A small area in the notes card at the page's foot, away from the header.
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.90))
            .press(forDuration: 0.15, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.94)))
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline, page.value as? String != "1" { usleep(100_000) }
        XCTAssertEqual(page.value as? String, "1", "the drag did not mark an area")
        app.buttons["redact-review"].tap()
        let apply = app.buttons["redact-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 30), "no review")
        if !apply.isHittable { app.swipeUp() }
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 30), "the Redact screen stayed open")

        // The page is now a picture. Read it from the library on disk.
        let reopened = try LibraryStore(directory: directory)
        let pages = try await reopened.pages(of: item.id)
        let redacted = try XCTUnwrap(pages.first)
        guard case .image(let asset) = redacted.content else { return XCTFail("the page was not flattened: \(redacted.content)") }
        let data = try reopened.assets.read(asset, kind: .png)
        let image = try XCTUnwrap(UIImage(data: data)?.cgImage)
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(drawn)
        /// How far from white the picture is at a point of the page, in points from its top left.
        func ink(x: CGFloat, y: CGFloat) -> Int {
            let column = min(max(Int(x / size.width * CGFloat(width)), 0), width - 1)
            let row = min(max(Int(y / size.height * CGFloat(height)), 0), height - 1)
            let offset = (row * width + column) * 4
            return 255 - Int(min(bytes[offset], bytes[offset + 1], bytes[offset + 2]))
        }
        let layout = PageTemplateLayout.layout(for: .docInvoice, size: size)
        let band = try XCTUnwrap(layout.shapes.first { if case .gradient = $0.fill { true } else { false } }).rect
        XCTAssertLessThan(band.midY, size.height / 4, "the invoice's header is not at its head in the layout")
        XCTAssertGreaterThan(ink(x: band.minX + 6, y: band.midY), 6, "the header band is not at the head of the redacted page")
        XCTAssertLessThan(ink(x: band.minX + 6, y: size.height - band.midY), 4, "the header band is at the foot: the paper is upside down")
        // The area that was marked is black, where it was marked.
        XCTAssertGreaterThan(ink(x: size.width * 0.40, y: size.height * 0.92), 240, "the marked area is not painted out")
        XCTAssertLessThan(ink(x: size.width * 0.40, y: size.height * 0.08), 60, "the area is painted out at the head instead")

        let folder = URL(fileURLWithPath: "/tmp/pn-template-pages-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? data.write(to: folder.appendingPathComponent("\(device)-redacted-invoice-page.png"))
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(device)-after-redaction.png"))
    }
}
