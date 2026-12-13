import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// The note a failed Sync Now leaves ("Sync needs attention") is about that
/// Sync Now. One that gets through later clears it, even on a library with
/// nothing to send or to read; until 2026-12-12 only a send that saved or
/// deleted something did.
@MainActor
@Suite struct SyncNowNoteTests {
    @Test func aSyncNowThatGetsThroughClearsTheNoteAFailedOneLeft() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeNotebook("Saved before")
        await pad.syncNow()
        #expect(pad.sync.status == .upToDate)

        cloud.isOnline = false
        await pad.syncNow()
        #expect(pad.sync.failure == .other("syncNow"))
        #expect(pad.sync.status == .needsAttention)

        // Back: nothing was saved in between, so there is nothing to send.
        cloud.isOnline = true
        await pad.syncNow()
        #expect(pad.sync.failure == nil)
        #expect(pad.sync.status == .upToDate)
        #expect(try await pad.store.items(in: .all).count == 1)
    }

    /// Only that note: a full iCloud is still said after a Sync Now that
    /// gets through, because it is still true.
    @Test func otherReasonsAreNotClearedBySyncNow() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        await pad.syncNow()
        cloud.quotaExceeded = true
        try await pad.makeDocument("Too big for iCloud")
        await pad.syncNow()
        #expect(pad.sync.failure == .quotaExceeded)
        await pad.syncNow()
        #expect(pad.sync.failure == .quotaExceeded && pad.sync.status == .needsAttention)
    }
}
