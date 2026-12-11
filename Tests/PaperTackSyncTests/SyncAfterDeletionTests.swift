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

    /// A device with edits waiting sends before it reads. If iCloud's data
    /// was deleted meanwhile, its save finds no zone; it has synced before,
    /// so that is a deletion, and nothing is put back.
    @Test func aDeviceThatHasSyncedDoesNotMakeTheZoneAgainForEditsThatWereWaiting() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await pad.makeDocument("Shared")
        await pad.syncNow()
        await mac.syncNow()
        #expect(try await mac.store.items(in: .all).count == 1)

        // The Mac works without syncing; the iPad's reader chooses Delete iCloud Data.
        try await mac.makeNotebook("Written while away")
        try await pad.sync.deleteCloudData()

        await mac.syncNow()
        #expect(cloud.recordCount(account: "account-A") == 0, "part of a library is back in iCloud after Delete iCloud Data")
        #expect(!cloud.zoneExists, "the zone was made again")
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(await mac.backend.isStopped)
        #expect(cloud.refusedCalls == [])
        #expect(try await mac.store.items(in: .all).count == 2)

        // Its reader turns sync on: now the Mac has just turned sync on, the
        // zone is its to make, and everything goes up.
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 5)
    }

    /// The edge for a save: the same answer, "zone not found", means "make
    /// it" before this device's first read has finished and "iCloud's data
    /// was deleted" once it has.
    @Test func aSaveThatFindsNoZoneMeansTwoThingsOnEitherSideOfTheFirstRead() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("First")
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        #expect(!cloud.zoneExists)

        // Before its first read: the save finds no zone, the Mac makes it.
        await mac.syncNow()
        #expect(cloud.zoneExists && cloud.recordCount(account: "account-A") == 2)
        #expect(mac.sync.isEnabled && mac.sync.status == .upToDate)

        // After it: the zone goes (the person's other device, not syncing
        // here), the Mac has an edit waiting, and its save finds no zone.
        cloud.wipe()
        try await mac.makeNotebook("Second")
        await mac.syncNow()
        #expect(!cloud.zoneExists && cloud.recordCount(account: "account-A") == 0)
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(try await mac.store.items(in: .all).count == 2)
    }

    /// The files as well. A device that has synced, with a document waiting,
    /// does not put its file back after Delete iCloud Data: both zones stay
    /// absent and its reader is told why sync is off.
    @Test func aDeviceThatHasSyncedDoesNotPutAFileBackAfterDeleteICloudData() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await pad.makeDocument("Shared")
        await pad.syncNow()
        await mac.syncNow()
        #expect(cloud.blobCount(account: "account-A") == 1 && cloud.originalsZoneExists)

        // The Mac imports a document without syncing; the iPad's reader
        // chooses Delete iCloud Data.
        try await mac.makeDocument("Imported while away")
        try await pad.sync.deleteCloudData()
        #expect(!cloud.zoneExists && !cloud.originalsZoneExists)

        await mac.syncNow()
        #expect(cloud.blobCount(account: "account-A") == 0, "a file is back in iCloud after Delete iCloud Data")
        #expect(cloud.recordCount(account: "account-A") == 0)
        #expect(!cloud.zoneExists && !cloud.originalsZoneExists, "a zone was made again")
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(await mac.backend.isStopped)
        #expect(cloud.refusedCalls == [])
        #expect(try await mac.store.items(in: .all).count == 2)

        // Its reader turns sync on: everything goes up, files included.
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 6 && cloud.blobCount(account: "account-A") == 2)
    }

    /// The zone for files is made by the first upload into it, also on a
    /// device that has synced for a long time with notebooks only.
    @Test func theFirstFileOfALibraryThatHasSyncedStillGoesUp() async throws {
        let cloud = FakeCloud()
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await mac.makeNotebook("Only notebooks so far")
        await mac.syncNow()
        #expect(cloud.zoneExists && !cloud.originalsZoneExists)

        try await mac.makeDocument("The first file")
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.status == .upToDate)
        #expect(cloud.originalsZoneExists && cloud.blobCount(account: "account-A") == 1)
        #expect(cloud.recordCount(account: "account-A") == 5)
    }

    /// The deciding function for the files' zone: made, unless a device
    /// that has synced finds the library zone gone too.
    @Test func theZoneForFilesIsMadeUnlessASyncedDeviceFindsTheLibraryZoneGoneToo() async {
        typealias Missing = JustTurnedOn.MissingZone
        let justTurnedOn = await Missing.whenTheZoneForOriginalsIsMissing(for: .notMadeYet) { false }
        let firstFile = await Missing.whenTheZoneForOriginalsIsMissing(for: .iCloudDataWasDeleted) { true }
        let dataRemoved = await Missing.whenTheZoneForOriginalsIsMissing(for: .iCloudDataWasDeleted) { false }
        #expect(justTurnedOn == .notMadeYet)
        #expect(firstFile == .notMadeYet)
        #expect(dataRemoved == .iCloudDataWasDeleted)
    }

    /// The definition itself, at its edges: it ends when the first read has
    /// finished and the zone has been seen, in either order, and both ways
    /// of finding the zone missing are read from it and never disagree.
    @Test func justTurnedOnEndsWhenTheFirstReadHasFinishedAndTheZoneWasSeen() {
        func agrees(_ device: JustTurnedOn, _ meaning: JustTurnedOn.MissingZone) -> Bool {
            device.whenTheZoneIsReportedDeleted == meaning && device.whenASaveFindsNoZone == meaning
        }
        var readFirst = JustTurnedOn(startedWithASavedPosition: false)
        #expect(readFirst.isUnderWay && agrees(readFirst, .notMadeYet))
        readFirst.firstReadFinished()
        #expect(readFirst.isUnderWay && agrees(readFirst, .notMadeYet), "the first read finished before the zone was made")
        readFirst.theZoneIsThere()
        #expect(!readFirst.isUnderWay && agrees(readFirst, .iCloudDataWasDeleted))

        var zoneFirst = JustTurnedOn(startedWithASavedPosition: false)
        zoneFirst.theZoneIsThere()
        #expect(zoneFirst.isUnderWay && agrees(zoneFirst, .notMadeYet), "the zone was made before the first read finished")
        zoneFirst.firstReadFinished()
        #expect(!zoneFirst.isUnderWay && agrees(zoneFirst, .iCloudDataWasDeleted))

        // A device that starts with a saved position has synced before.
        let synced = JustTurnedOn(startedWithASavedPosition: true)
        #expect(!synced.isUnderWay && agrees(synced, .iCloudDataWasDeleted))
    }
}
