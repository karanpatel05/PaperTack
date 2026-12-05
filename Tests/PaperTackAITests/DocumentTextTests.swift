import CoreGraphics
import Foundation
import Testing
import PaperTackCore
import PaperTackImport
import PaperTackRender
import PaperTackStore
import PaperTackTestSupport
@testable import PaperTackAI

/// The words the AI engines read: what find reads, page by page, keyed by
/// page ID.
@Suite struct DocumentTextTests {
    @Test func eachPageIsReadWithItsIDNumberAndWordsIncludingTypedText() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DocumentText-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LibraryStore(directory: root)
        let item = try await DocumentImporter(store: store).importItem(.data(SyntheticDocuments.textPDF(pages: [
            "Invoice 4471 from Harbour Supplies", "Payment is due within thirty days",
        ]), name: "Invoice.pdf"))
        let pages = try await store.pages(of: item.id)
        _ = try await store.placeText("Paid on 3 March", on: pages[1].id, frame: CGRect(x: 60, y: 600, width: 200, height: 30),
                                      fontSize: 14, color: .black, alignment: .leading)
        let text = try await DocumentText.read(try await store.pages(of: item.id), renderer: PageRenderer(store: store))

        #expect(text.pages.map(\.pageID) == pages.map(\.id))
        #expect(text.pages.map(\.number) == [1, 2])
        #expect(text.pages[0].text.contains("Harbour Supplies"))
        #expect(text.pages[1].text.contains("thirty days"))
        #expect(text.pages[1].text.contains("Paid on 3 March"), "typed text is part of the page's words")
        #expect(text.page(pages[1].id)?.citation == PageCitation(pageID: pages[1].id, number: 2))
        #expect(PassagePlanner.passages(text).map(\.label) == [1, 2])
    }

    /// A scan nobody has recognised has no words: the engines say so
    /// (`AIError.noText`) rather than asking a model about nothing.
    @Test func aScanNotYetRecognisedHasNoText() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DocumentText-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LibraryStore(directory: root)
        let item = try await DocumentImporter(store: store).importItem(.data(SyntheticDocuments.textImage(lines: ["Receipt"]), name: "Scan.png"))
        let text = try await DocumentText.read(try await store.pages(of: item.id), renderer: PageRenderer(store: store))
        #expect(text.pages.count == 1)
        #expect(text.isEmpty)
    }
}
