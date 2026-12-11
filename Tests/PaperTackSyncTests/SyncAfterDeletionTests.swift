import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// What a device does when it finds the library zone missing, on either side
/// of "has just turned sync on" (`JustTurnedOn`).
///
/// Against real iCloud on 2026-12-11 a library that turned sync on after
/// Delete iCloud Data was told of that earlier deletion on most first tries
/// (1 s to 21 minutes after it) and turned itself off again. The pretend
/// cloud now does the same to a brand-new engine that finds no zone, and
/// answers a save into a missing zone "zone not found".
@MainActor
@Suite struct SyncAfterDeletionTests {
    @Test func syncTurnedOnAgainAfterDeleteICloudDataStaysOn() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        #expect(cloud.recordCount(account: "account-A") == 3)

        try await pad.sync.deleteCloudData()
        #expect(cloud.recordCount(account: "account-A") == 0 && !pad.sync.isEnabled)

        // The reader turns sync on again. The engine is new, finds no zone,
        // and is told of the deletion that was made before it started.
        try await pad.sync.setEnabled(true)
        await pad.syncNow()
        #expect(pad.sync.isEnabled && pad.sync.failure == nil && pad.sync.status == .upToDate)
        #expect(cloud.refusedCalls == [])
        // And iCloud holds this library again.
        #expect(cloud.recordCount(account: "account-A") == 3 && cloud.blobCount(account: "account-A") == 1)
        #expect(try await pad.store.items(in: .all).count == 1)
    }

    @Test func aDeviceTurningSyncOnForTheFirstTimeAfterADeletionElsewhereStaysOn() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("On the iPad")
        await pad.syncNow()
        try await pad.sync.deleteCloudData()

        // The Mac has never synced. Its reader turns sync on after the
        // iPad's deletion.
        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("On the Mac")
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 2)
        #expect(try await mac.store.items(in: .all).count == 1)

        // The iPad stays off, with its document, until its reader says otherwise.
        await pad.syncNow()
        #expect(!pad.sync.isEnabled)
        #expect(try await pad.store.items(in: .all).count == 1)
    }

    /// The edge: the same report is old news before this device's first read
    /// has finished, and a stop once it has.
    @Test func aDeletionReportedAfterTheFirstReadTurnsSyncOff() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("On the iPad")
        await pad.syncNow()
        try await pad.sync.deleteCloudData()

        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("On the Mac")
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        // The Mac's first read: the iPad's deletion came before it.
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil)

        // The iPad joins again, both settle, and the iPad's reader deletes
        // iCloud's data once more: after the Mac's first read this time.
        try await pad.sync.setEnabled(true)
        await pad.syncNow()
        await mac.syncNow()
        #expect(try await mac.store.items(in: .all).count == 2)
        try await pad.sync.deleteCloudData()
        await mac.syncNow()
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(cloud.refusedCalls == [])
        #expect(try await mac.store.items(in: .all).count == 2)
        #expect(cloud.recordCount(account: "account-A") == 0)
    }

    /// The definition itself, at its edge.
    @Test func justTurnedOnEndsWhenTheFirstReadFinishes() {
        var fresh = JustTurnedOn(startedWithASavedPosition: false)
        #expect(fresh.isUnderWay)
        #expect(fresh.whenTheZoneIsReportedDeleted == .notMadeYet)
        fresh.firstReadFinished()
        #expect(!fresh.isUnderWay)
        #expect(fresh.whenTheZoneIsReportedDeleted == .iCloudDataWasDeleted)

        // A device that starts with a saved position has synced before.
        let synced = JustTurnedOn(startedWithASavedPosition: true)
        #expect(!synced.isUnderWay)
        #expect(synced.whenTheZoneIsReportedDeleted == .iCloudDataWasDeleted)
    }
}
