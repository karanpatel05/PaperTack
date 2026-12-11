import Foundation
import Testing
import PaperTackCore
import PaperTackStore
@testable import PaperTackUI

/// Recovering from Recently Deleted respects the free notebook allowance, as
/// creating, starting from a template and duplicating do. With three
/// notebooks a free user could delete one, make another and recover the
/// first: four (PM's audit, 2026-12-11).
@MainActor
@Suite(.serialized) struct RecoverAllowanceTests {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PaperTackRecover-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    private func readySession() async throws -> LibrarySession {
        let session = LibrarySession(libraryURL: root.appendingPathComponent("Library", isDirectory: true))
        await session.bootstrap()
        guard case .ready = session.state else {
            Issue.record("library did not open: \(session.state)")
            throw CancellationError()
        }
        return session
    }

    /// The boundary on and nothing bought: a free user.
    private var free: SubscriptionStore { SubscriptionStore(configuration: .init(productIDs: ["test.papertack.recover"])) }

    @Test func aFreeUserCannotRecoverAFourthNotebookAndNothingIsHalfRecovered() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let session = try await readySession()
        let env = try #require(session.environment)
        let library = LibraryModel(session: session)
        library.subscriptions = free
        func make(_ kind: ItemKind, _ name: String) async throws -> ItemID {
            try await env.store.createItem(kind: kind, name: name, pages: [], assets: []).id
        }
        func live() async throws -> [LibraryStore.ItemSummary] { try await env.store.items(in: .all) }

        let first = try await make(.notebook, "One")
        _ = try await make(.notebook, "Two")
        _ = try await make(.notebook, "Three")
        let letter = try await make(.document, "Letter")
        try await env.store.moveToRecentlyDeleted([first, letter])
        let fourth = try await make(.notebook, "Four")
        #expect(try await live().filter { $0.item.kind == .notebook }.count == ProFeature.freeNotebookAllowance)

        // A document and the notebook together: refused as a whole.
        await library.recover([letter, first])
        #expect(try await live().filter { $0.item.kind == .notebook }.count == ProFeature.freeNotebookAllowance, "a fourth notebook")
        #expect(try await !live().contains { $0.id == letter }, "half of the recover went through")
        #expect(library.proPaywall == .notebooks, "no paywall for the refused recover")

        // The document alone is nobody's allowance.
        library.proPaywall = nil
        await library.recover([letter])
        #expect(try await live().contains { $0.id == letter })
        #expect(library.proPaywall == nil)

        // With room again, the notebook comes back.
        try await env.store.moveToRecentlyDeleted([fourth])
        await library.recover([first])
        #expect(try await live().contains { $0.id == first })
        #expect(library.proPaywall == nil)
    }

    @Test func withoutTheBoundaryRecoveringIsAsItWas() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let session = try await readySession()
        let env = try #require(session.environment)
        let library = LibraryModel(session: session)
        library.subscriptions = SubscriptionStore(configuration: .init(productIDs: []))
        var ids: [ItemID] = []
        for name in ["One", "Two", "Three", "Four"] {
            ids.append(try await env.store.createItem(kind: .notebook, name: name, pages: [], assets: []).id)
        }
        try await env.store.moveToRecentlyDeleted([ids[0]])
        await library.recover([ids[0]])
        #expect(try await env.store.items(in: .all).filter { $0.item.kind == .notebook }.count == 4)
        #expect(library.proPaywall == nil)
    }
}
