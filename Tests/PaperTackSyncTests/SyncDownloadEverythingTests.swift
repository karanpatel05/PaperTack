import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// "Download from iCloud": the brief's recovery route for documents that
/// exist only in iCloud when sync is no longer active. Once, free, and it
/// sends nothing.
@MainActor
@Suite struct SyncDownloadEverythingTests {
    @Test func aPausedDeviceBringsHomeWhatOtherDevicesMadeAndSendsNothing() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let phone = try await TestDevice.syncing("iPhone", cloud: cloud)
        try await pad.makeDocument("Before the pause")
        await pad.syncNow()
        await phone.syncNow()

        await phone.sync.setEntitlement(.notEntitled(.proEnded))
        let waiting = try await phone.makeNotebook("Written on the phone while paused")
        let later = try await pad.makeDocument("Made on the iPad after the phone paused", bytes: TestDevice.pdfBytes("later", size: 30_000))
        await pad.syncNow()
        let sent = cloud.savedRecordCount

        let report = try await phone.sync.downloadEverythingFromICloud()
        #expect(try await phone.store.item(later.id) != nil, "what the iPad made is on the phone")
        #expect(report.records > 0 && report.files >= 1)
        #expect(phone.sync.cloudOnlyItems.isEmpty, "its files came too")
        #expect(cloud.savedRecordCount == sent, "nothing was sent")
        #expect(cloud.record(SyncRecordKey(.item, waiting.id.rawValue)) == nil)
        #expect(phone.sync.status == .paused, "the pause stays")
        await phone.sync.refresh()
        #expect(phone.sync.counts.pendingChanges > 0, "the phone's own edit still waits to go up")

        // Pro back: the edit goes up, and nothing is doubled.
        await phone.sync.setEntitlement(.entitled)
        await phone.syncNow()
        await pad.syncNow()
        let onThePad = try await pad.dump()
        let onThePhone = try await phone.dump()
        #expect(onThePad == onThePhone)
        #expect(try await pad.store.items(in: .all).count == 3)
    }

    @Test func aLibraryWithSyncOffCanRecoverWhatATrialPutInICloud() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let doc = try await pad.makeDocument("Made during the free week")
        await pad.syncNow()

        let mac = try TestDevice("Mac", cloud: cloud)
        await mac.sync.start()
        await mac.sync.setEntitlement(.notEntitled(.proEnded))
        let report = try await mac.sync.downloadEverythingFromICloud()
        #expect(report.records == 3)
        #expect(try await mac.store.item(doc.id) != nil)
        #expect(!mac.sync.isEnabled, "it does not turn sync on")
        #expect(mac.sync.cloudOnlyItems.isEmpty)
    }

    @Test func nothingInICloudChangesNothing() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("Mine")
        await mac.sync.start()
        let before = try await mac.dump()
        let report = try await mac.sync.downloadEverythingFromICloud()
        #expect(report == CloudSyncController.DownloadReport())
        let after = try await mac.dump()
        #expect(after == before)
    }

    @Test func offlineItSaysSoAndChangesNothing() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("In iCloud")
        await pad.syncNow()
        let mac = try TestDevice("Mac", cloud: cloud)
        await mac.sync.start()
        cloud.isOnline = false
        await #expect(throws: CloudSyncController.DownloadError.couldNotReach) {
            _ = try await mac.sync.downloadEverythingFromICloud()
        }
        #expect(try await mac.store.items(in: .all).isEmpty)
    }

    @Test func anotherAccountsICloudIsNotMergedIn() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        await pad.syncNow()
        await pad.sync.setEntitlement(.notEntitled(.proEnded))
        cloud.signIn("account-B")
        await #expect(throws: CloudSyncController.DownloadError.accountDiffers) {
            _ = try await pad.sync.downloadEverythingFromICloud()
        }
    }
}
