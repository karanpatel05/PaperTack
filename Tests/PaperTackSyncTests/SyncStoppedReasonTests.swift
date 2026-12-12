import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// Why sync went off is kept with the library.
///
/// When iCloud's data is removed on another device, this device turns sync
/// off and says so. Seen in the sync lab on 2026-12-11: after the app was
/// opened again the reason was gone, so a reader who was not looking when it
/// happened never learned why sync was off. It stays until the reader turns
/// sync on again or dismisses it.
@MainActor
@Suite struct SyncStoppedReasonTests {
    /// The Mac after the iPad's reader chose Delete iCloud Data.
    private func aMacToldThatICloudDataWasRemoved() async throws -> (FakeCloud, TestDevice) {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        await mac.syncNow()
        try await pad.sync.deleteCloudData()
        await mac.syncNow()
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        return (cloud, mac)
    }

    @Test func theReasonIsStillSaidAfterTheAppIsOpenedAgain() async throws {
        let (_, mac) = try await aMacToldThatICloudDataWasRemoved()
        try await mac.relaunch()
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(try await mac.store.items(in: .all).count == 1)
        // And after another launch, as long as the reader does nothing.
        try await mac.relaunch()
        #expect(mac.sync.failure == .cloudDataDeleted)
    }

    @Test func dismissedItIsGoneAndStaysGone() async throws {
        let (_, mac) = try await aMacToldThatICloudDataWasRemoved()
        try await mac.relaunch()
        #expect(mac.sync.failure == .cloudDataDeleted)

        await mac.sync.dismissCloudDataDeleted()
        #expect(mac.sync.failure == nil && !mac.sync.isEnabled)
        try await mac.relaunch()
        #expect(mac.sync.failure == nil && !mac.sync.isEnabled)
        #expect(try await mac.store.items(in: .all).count == 1)
    }

    @Test func turningSyncOnAgainClearsIt() async throws {
        let (cloud, mac) = try await aMacToldThatICloudDataWasRemoved()
        try await mac.relaunch()
        #expect(mac.sync.failure == .cloudDataDeleted)

        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 3)
        // Turned off by the reader later, it has nothing left to say.
        try await mac.sync.setEnabled(false)
        try await mac.relaunch()
        #expect(!mac.sync.isEnabled && mac.sync.failure == nil)
    }

    /// The device whose reader chose Delete iCloud Data is not told
    /// afterwards what its reader did.
    @Test func theDeviceThatDeletedIsNotToldLater() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        try await pad.sync.deleteCloudData()
        #expect(!pad.sync.isEnabled && pad.sync.failure == nil)
        try await pad.relaunch()
        #expect(!pad.sync.isEnabled && pad.sync.failure == nil)
    }
}
