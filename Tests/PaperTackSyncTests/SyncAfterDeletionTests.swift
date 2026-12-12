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
    /// it" while iCloud has confirmed nothing of this library and "iCloud's
    /// data was deleted" once it has.
    @Test func aSaveThatFindsNoZoneMeansTwoThingsOnEitherSideOfTheFirstConfirmedRecord() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("First")
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        #expect(!cloud.zoneExists)

        // Nothing confirmed yet: the save finds no zone, the Mac makes it.
        await mac.syncNow()
        #expect(cloud.zoneExists && cloud.recordCount(account: "account-A") == 2)
        #expect(mac.sync.isEnabled && mac.sync.status == .upToDate)

        // Its records are confirmed now. The zone goes (the person's other
        // device, not syncing here), the Mac has an edit waiting, and its
        // save finds no zone.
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

    // MARK: Found by QA (3) on 2026-12-11 with its own unseen sequences

    /// The app is opened again before the library's zone was ever made:
    /// sync on, a first read, nothing to send yet. Nothing was deleted, so
    /// the first save makes the zone.
    @Test func aLibraryOpenedAgainBeforeItsZoneWasMadeStillMakesIt() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && !cloud.zoneExists)

        try await mac.relaunch()
        try await mac.makeDocument("The first")
        try await mac.makeNotebook("The second")
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil && mac.sync.status == .upToDate)
        #expect(cloud.zoneExists && cloud.recordCount(account: "account-A") == 5)
    }

    /// A first upload is cut short with most of the library confirmed; then
    /// iCloud's data is deleted on another device. What is left to send
    /// must not make the zone again and leave a part of the library there
    /// under "Up to date".
    @Test func aFirstUploadCutShortDoesNotLeaveAPartOfTheLibraryAfterADeletion() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        for number in 1...30 { try await mac.makeNotebook("Notebook \(number)") }
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        cloud.acceptLimit = 50                       // the connection drops after 50 of the 60 records
        await mac.syncNow()
        cloud.acceptLimit = nil
        #expect(cloud.recordCount(account: "account-A") == 50)
        #expect(mac.sync.counts.pendingChanges == 10)

        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.sync.deleteCloudData()

        await mac.syncNow()
        #expect(cloud.recordCount(account: "account-A") == 0, "a part of the library is in iCloud after Delete iCloud Data")
        #expect(!cloud.zoneExists)
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(mac.sync.status != .upToDate)
        #expect(try await mac.store.items(in: .all).count == 30)

        // Turned on again, the whole library goes up.
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 60)
    }

    /// After the person deleted PaperTack's data in iCloud's own settings,
    /// sync goes off once; turning it on again is their word, and it stays on.
    @Test func afterAPurgeSyncCanBeTurnedOnAgain() async throws {
        let cloud = FakeCloud()
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await mac.makeDocument("Already in iCloud")
        await mac.syncNow()
        cloud.purge()
        try await mac.makeNotebook("Written before the Mac knew")
        await mac.syncNow()
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(cloud.recordCount(account: "account-A") == 0)

        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 5 && cloud.blobCount(account: "account-A") == 1)
        #expect(cloud.refusedCalls == [])
    }

    /// The pass that turned sync off settled nothing: "last synced" stays
    /// where it was.
    @Test func aPassThatStoppedSyncDoesNotMoveLastSynced() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        await mac.syncNow()
        let before = try #require(mac.sync.lastSynced)

        try await pad.sync.deleteCloudData()
        try await Task.sleep(for: .milliseconds(30))
        await mac.syncNow()
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(mac.sync.lastSynced == before)
    }

    /// Why two facts cannot end differently for one device: a report that
    /// is taken for old news although it was a real deletion (it came
    /// during the first read of a library that already had records
    /// confirmed) is caught by the next save, which finds no zone.
    @Test func aReportWronglyTakenForOldNewsIsCaughtByTheNextSave() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        for number in 1...30 { try await mac.makeNotebook("Notebook \(number)") }
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        cloud.acceptLimit = 50
        await mac.syncNow()                          // 50 of 60 confirmed; no read has finished
        cloud.acceptLimit = nil
        cloud.wipe()                                 // a real deletion, elsewhere

        // The engine reads by itself before anything is sent: still its
        // first read, so the report is taken for old news.
        try await mac.backend.engineFetches()
        #expect(mac.sync.isEnabled)

        // The next save finds no zone, and 50 records were confirmed.
        await mac.syncNow()
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(cloud.recordCount(account: "account-A") == 0 && !cloud.zoneExists)
        #expect(try await mac.store.items(in: .all).count == 30)
    }

    /// A device that had synced has sync turned off; iCloud's data is
    /// deleted on another device; the reader turns sync on here again. That
    /// deletion came before they turned it on: it stays on, at the first try.
    @Test func turnedOffAndOnAgainAfterADeletionElsewhereStaysOnAtTheFirstTry() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await mac.makeDocument("On the Mac")
        await mac.syncNow()
        await pad.syncNow()
        try await mac.sync.setEnabled(false)
        try await pad.sync.deleteCloudData()

        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil && mac.sync.status == .upToDate)
        #expect(cloud.recordCount(account: "account-A") == 3 && cloud.blobCount(account: "account-A") == 1)
        #expect(try await mac.store.items(in: .all).count == 1)
    }

    /// The full pass that turning sync on now makes must not send again a
    /// file iCloud already holds, nor double a record.
    @Test func turningSyncOnAgainUploadsNoFileICloudAlreadyHolds() async throws {
        let cloud = FakeCloud()
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await mac.makeDocument("One")
        try await mac.makeDocument("Two")
        try await mac.makeNotebook("Three")
        await mac.syncNow()
        #expect(cloud.blobUploadCount == 2 && cloud.recordCount(account: "account-A") == 8)
        let before = try await mac.dump()

        try await mac.sync.setEnabled(false)
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.isEnabled && mac.sync.failure == nil && mac.sync.status == .upToDate)
        #expect(cloud.blobUploadCount == 2, "a file iCloud already held was uploaded again")
        #expect(cloud.blobCount(account: "account-A") == 2 && cloud.recordCount(account: "account-A") == 8)
        #expect(try await mac.dump() == before)
        #expect(mac.sync.conflicts.isEmpty)
    }

    /// The definition itself, at its edges. A report of a deletion is old
    /// news until the first read after a fresh start has finished. A save
    /// that finds no zone is decided by what iCloud has confirmed.
    @Test func whatAMissingZoneMeansAtItsEdges() {
        var fresh = JustTurnedOn(startedWithASavedPosition: false)
        #expect(fresh.isUnderWay && fresh.whenTheZoneIsReportedDeleted == .notMadeYet)
        fresh.firstReadFinished()
        #expect(!fresh.isUnderWay && fresh.whenTheZoneIsReportedDeleted == .iCloudDataWasDeleted)

        // A device that starts with a saved position has read before.
        let returning = JustTurnedOn(startedWithASavedPosition: true)
        #expect(!returning.isUnderWay && returning.whenTheZoneIsReportedDeleted == .iCloudDataWasDeleted)

        #expect(JustTurnedOn.whenASaveFindsNoZone(somethingWasConfirmed: false) == .notMadeYet)
        #expect(JustTurnedOn.whenASaveFindsNoZone(somethingWasConfirmed: true) == .iCloudDataWasDeleted)
    }

    /// The store's half of it: nothing confirmed until iCloud accepts or
    /// hands over a record, the same after the app is opened again, and
    /// nothing again once what the server confirmed is forgotten.
    @Test func whatICloudHasConfirmedIsKeptWithTheLibrary() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("First")
        await mac.sync.start()
        try await mac.sync.setEnabled(true)
        #expect(try await mac.store.syncHasConfirmedRecords() == false)
        await mac.syncNow()
        #expect(try await mac.store.syncHasConfirmedRecords())
        try await mac.relaunch()
        #expect(try await mac.store.syncHasConfirmedRecords())
        try await mac.store.syncResetCloudKnowledge()
        #expect(try await mac.store.syncHasConfirmedRecords() == false)
    }
}
