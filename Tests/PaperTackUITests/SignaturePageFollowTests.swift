import CoreGraphics
import Foundation
import Testing
import PaperTackCore
import PaperTackStore
import PaperTackTestSupport
@testable import PaperTackUI

/// The Sign panel stays open beside the page on an iPad and a Mac. While it
/// is open the reader can go to another page; the signature then goes on the
/// page being read when it is placed (QA 3, 2026-12-11: it went on the page
/// the panel had been opened on).
@MainActor @Suite(.serialized) struct SignaturePageFollowTests {
    private func fixture() async throws -> (URL, LibraryStore, DocumentModel) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SignPage-\(UUID())")
        let session = LibrarySession(libraryURL: root)
        await session.bootstrap()
        let store = try #require(session.environment?.store)
        let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: ["One", "Two", "Three"]), kind: .pdf, originalFilename: nil)
        let item = try await store.createItem(kind: .document, name: "Lease", pages: (0..<3).map {
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        let ink = [InkStroke(tool: .pen, color: .black, width: 2, points: [InkPoint(x: 0, y: 20), InkPoint(x: 100, y: 0)])]
        try await store.saveSignature(try #require(SavedSignature(name: "Ana Ruiz", capturing: ink)))
        let model = DocumentModel(itemID: item.id, session: session)
        await model.load()
        return (root, store, model)
    }

    @Test func aSignatureGoesOnThePageBeingReadWhenItIsPlaced() async throws {
        let (root, store, model) = try await fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(model.pages.count == 3)
        // The panel is opened on page 3.
        let third = model.pages[2]
        let draft = SignatureDraft(model: model, page: third)
        await draft.load()
        // The reader goes to page 1 with the panel still open, and the panel is told.
        model.selectedPageID = model.pages[0].id
        draft.follow(try #require(model.selectedPage))
        #expect(draft.page.id == model.pages[0].id, "the panel still holds the page it was opened on")
        #expect(await draft.place(undoManager: nil))
        #expect(try await store.objects(on: model.pages[0].id).count == 1, "the signature is not on the page being read")
        #expect(try await store.objects(on: third.id).isEmpty, "the signature went on the page the panel was opened on")
    }

    @Test func followingKeepsTheChosenSignatureAndWhereItSits() async throws {
        let (root, _, model) = try await fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let draft = SignatureDraft(model: model, page: model.pages[2])
        await draft.load()
        let chosen = try #require(draft.selected).id
        draft.resize(width: 0.5)
        let target = draft.target
        draft.follow(model.pages[1])
        #expect(draft.page.id == model.pages[1].id)
        #expect(draft.selected?.id == chosen)
        #expect(draft.target == target)
    }

    @Test func followingTheSamePageChangesNothing() async throws {
        let (root, _, model) = try await fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let draft = SignatureDraft(model: model, page: model.pages[2])
        await draft.load()
        draft.follow(model.pages[2])
        #expect(draft.page.id == model.pages[2].id)
    }
}
