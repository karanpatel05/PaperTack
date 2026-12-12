import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// iCloud sync is part of PaperTack Pro (owner, 2026-12-12). When Pro ends,
/// sync pauses: the reader's switch stays on, every edit and deletion keeps
/// queuing, nothing in iCloud is touched, and it resumes when Pro is back. It
/// pauses only on the subscription store's answer that Pro has ended, never
/// because the store could not be asked.
@MainActor
@Suite struct SyncProPauseTests {
    @Test func aLapsePausesSyncAndResumingSendsWhatBuiltUp() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let kept = try await pad.makeDocument("Kept")
        let doomed = try await pad.makeDocument("Deleted while paused")
        await pad.syncNow()
        let before = cloud.recordCount(account: "account-A")

        await pad.sync.setEntitlement(.notEntitled(.proEnded))
        #expect(pad.sync.pausedBecause == .proEnded)
        #expect(pad.sync.isEnabled, "the reader's switch stays on")
        #expect(pad.sync.status == .paused)
        #expect(await pad.backend.isStopped)

        let written = try await pad.makeNotebook("Written while paused")
        _ = try await pad.store.rename(kept.id, to: "Renamed while paused")
        try await pad.store.moveToRecentlyDeleted([doomed.id])
        _ = try await pad.store.deletePermanently([doomed.id])
        await pad.syncNow()
        await pad.sync.appBecameActive()
        #expect(cloud.recordCount(account: "account-A") == before, "nothing is sent while paused")
        #expect(cloud.record(SyncRecordKey(.item, doomed.id.rawValue)) != nil, "nothing is deleted in iCloud while paused")
        await pad.sync.refresh()
        #expect(pad.sync.counts.pendingChanges > 0, "the edits wait")
        #expect(pad.sync.status == .paused)

        await pad.sync.setEntitlement(.entitled)
        await pad.syncNow()
        #expect(pad.sync.pausedBecause == nil && pad.sync.status == .upToDate)
        #expect(cloud.record(SyncRecordKey(.item, written.id.rawValue)) != nil)
        #expect(cloud.record(SyncRecordKey(.item, doomed.id.rawValue)) == nil, "the deletion made while paused went up")
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        await mac.syncNow()
        let onTheMac = try await mac.dump()
        let onThePad = try await pad.dump()
        #expect(onTheMac == onThePad)
    }

    @Test func notKnownChangesNothingEitherWay() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        await pad.sync.setEntitlement(.unknown)
        try await pad.makeNotebook("Still syncing")
        await pad.syncNow()
        #expect(pad.sync.status == .upToDate && cloud.recordCount(account: "account-A") == 2)

        await pad.sync.setEntitlement(.notEntitled(.proEnded))
        await pad.sync.setEntitlement(.unknown)
        try await pad.makeNotebook("Still paused")
        await pad.syncNow()
        #expect(pad.sync.status == .paused && cloud.recordCount(account: "account-A") == 2)
    }

    @Test func aRelaunchStaysPausedUntilProIsBack() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        await pad.syncNow()
        await pad.sync.setEntitlement(.notEntitled(.billingProblem))
        let written = try await pad.makeNotebook("Written while paused")

        // Opened again before the subscription store has answered.
        try await pad.relaunch(entitlement: .unknown)
        await pad.syncNow()
        #expect(pad.sync.pausedBecause == .billingProblem && pad.sync.status == .paused)
        #expect(await pad.backend.isStopped)
        #expect(cloud.record(SyncRecordKey(.item, written.id.rawValue)) == nil)

        await pad.sync.setEntitlement(.entitled)
        await pad.syncNow()
        #expect(pad.sync.pausedBecause == nil && pad.sync.status == .upToDate)
        #expect(cloud.record(SyncRecordKey(.item, written.id.rawValue)) != nil)

        // Opened again with Pro: nothing is paused.
        try await pad.relaunch(entitlement: .entitled)
        #expect(pad.sync.pausedBecause == nil)
    }

    @Test func turningSyncOnNeedsPro() async throws {
        let cloud = FakeCloud()
        let mac = try TestDevice("Mac", cloud: cloud)
        try await mac.makeNotebook("Mine")
        await mac.sync.start()

        await mac.sync.setEntitlement(.notEntitled(.proEnded))
        await #expect(throws: CloudSyncController.EnableError.proRequired) { try await mac.sync.setEnabled(true) }
        await #expect(throws: CloudSyncController.EnableError.proRequired) {
            try await mac.sync.resolveAccountChange(.syncWithCurrentAccount)
        }
        await mac.sync.setEntitlement(.unknown)
        await #expect(throws: CloudSyncController.EnableError.proNotYetKnown) { try await mac.sync.setEnabled(true) }
        #expect(!mac.sync.isEnabled && cloud.recordCount(account: "account-A") == 0)

        await mac.sync.setEntitlement(.entitled)
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.status == .upToDate && cloud.recordCount(account: "account-A") == 2)
    }

    @Test func turningSyncOffAndDeletingICloudDataStayFreeWhilePaused() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        await pad.sync.setEntitlement(.notEntitled(.proEnded))
        try await pad.sync.deleteCloudData()
        #expect(cloud.recordCount(account: "account-A") == 0)
        #expect(!pad.sync.isEnabled && pad.sync.pausedBecause == nil && pad.sync.status == .savedLocally)
        #expect(try await pad.store.items(in: .all).count == 1)

        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        await mac.sync.setEntitlement(.notEntitled(.proEnded))
        #expect(mac.sync.status == .paused)
        try await mac.sync.setEnabled(false)
        #expect(mac.sync.pausedBecause == nil && mac.sync.status == .savedLocally)
        try await mac.relaunch(entitlement: .notEntitled(.proEnded))
        #expect(mac.sync.pausedBecause == nil && !mac.sync.isEnabled)
    }

    @Test func aDocumentsFilesStillDownloadWhilePaused() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let phone = try await TestDevice.syncing("iPhone", cloud: cloud)
        await phone.sync.setDownloadsOnDemand(true)
        let pdf = try await pad.makeDocument("Only in iCloud for the phone", bytes: TestDevice.pdfBytes("only", size: 20_000))
        await pad.syncNow()
        await phone.syncNow()
        #expect(phone.sync.cloudOnlyItems == [pdf.id])

        await phone.sync.setEntitlement(.notEntitled(.proEnded))
        #expect(phone.sync.status == .paused)
        #expect(await phone.sync.download(pdf.id), "the brief: do not trap files")
        #expect(phone.sync.cloudOnlyItems.isEmpty)
        #expect(phone.sync.status == .paused)
    }

    @Test func theSubscriptionStoresAnswerAsSyncReadsIt() {
        typealias E = SyncEntitlement
        #expect(E.forSubscription(sellsPro: false, hasAnswered: false, hasPro: false, billingProblem: false) == .entitled,
                "a build that does not sell Pro syncs")
        #expect(E.forSubscription(sellsPro: true, hasAnswered: false, hasPro: false, billingProblem: false) == .unknown)
        #expect(E.forSubscription(sellsPro: true, hasAnswered: true, hasPro: true, billingProblem: false) == .entitled)
        #expect(E.forSubscription(sellsPro: true, hasAnswered: true, hasPro: false, billingProblem: false) == .notEntitled(.proEnded),
                "a lapse, or a free trial that ended unpaid")
        #expect(E.forSubscription(sellsPro: true, hasAnswered: true, hasPro: false, billingProblem: true) == .notEntitled(.billingProblem))
    }
}
