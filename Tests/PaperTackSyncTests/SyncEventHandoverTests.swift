import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// What a backend event asks for that stops the backend is never awaited
/// inside that event.
///
/// Against real iCloud on 2026-12-11 a device that learned its iCloud data
/// had been deleted ended the app instead of turning sync off: the backend
/// told the controller from inside one of CKSyncEngine's delegate callbacks,
/// the controller stopped the backend there, and stopping awaits the engine,
/// which CloudKit forbids inside a callback. The pretend backend now delivers
/// its events under a mark of the same kind and refuses what the real one
/// would die on (`FakeBackend.insideEvent`); a refusal is written down in
/// `FakeCloud.refusedCalls`.
///
/// One test for each way in. The real backend has two places that report a
/// deletion on a fetch (the database's changes, and the library zone's own
/// fetch error) and one on a save; to the controller they are the same event,
/// so here they are a fetch, a save, and a fetch that says it twice. The
/// account change is the fourth. The fifth is the backend's own: reading
/// everything again restarts the engine, and the backend hands that over
/// from inside a callback with `SyncEngineCallback.handOver`, which the
/// pretend backend calls at the same point. What these cannot show is the
/// rest of the real backend's code, which no unit test can build: that is
/// the sync lab's part.
@MainActor
@Suite struct SyncEventHandoverTests {
    /// Waits for something an event handed over, which finishes on its own.
    private func eventually(_ what: String, _ condition: @MainActor () async -> Bool,
                            sourceLocation: SourceLocation = #_sourceLocation) async {
        for _ in 0..<200 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("never happened: \(what)", sourceLocation: sourceLocation)
    }

    @Test func aDeletionLearnedOnAFetchTurnsSyncOffWithoutStoppingTheBackendInsideTheEvent() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        await mac.syncNow()
        #expect(try await mac.store.items(in: .all).count == 1)

        try await pad.sync.deleteCloudData()
        await mac.syncNow()

        #expect(cloud.refusedCalls == [], "the backend was awaited from inside its own event: the real engine ends the app here")
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(await mac.backend.isStopped)
        #expect(try await mac.store.syncIsEnabled() == false)
        #expect(try await mac.store.items(in: .all).count == 1)
        #expect(cloud.recordCount(account: "account-A") == 0)

        // Opened again: sync is off and stays off, and nothing is asked of the backend.
        try await mac.relaunch()
        await mac.syncNow()
        #expect(!mac.sync.isEnabled && cloud.refusedCalls == [])
        #expect(try await mac.store.items(in: .all).count == 1)
        #expect(cloud.recordCount(account: "account-A") == 0)
    }

    @Test func aDeletionLearnedOnASaveTurnsSyncOffAndPutsNothingBack() async throws {
        let cloud = FakeCloud()
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await mac.makeDocument("Already in iCloud")
        await mac.syncNow()
        #expect(cloud.recordCount(account: "account-A") == 3)

        // The person deletes PaperTack's data in iCloud's settings; the Mac
        // has an edit waiting and sends before it fetches.
        cloud.purge()
        try await mac.makeNotebook("Written before the Mac knew")
        await mac.syncNow()

        #expect(cloud.refusedCalls == [], "the backend was awaited from inside its own event: the real engine ends the app here")
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(await mac.backend.isStopped)
        #expect(try await mac.store.items(in: .all).count == 2)
        #expect(cloud.recordCount(account: "account-A") == 0 && cloud.blobCount(account: "account-A") == 0)
    }

    @Test func aDeletionSaidTwiceInOneFetchIsHandledOnce() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        try await pad.makeDocument("Keep me")
        await pad.syncNow()
        await mac.syncNow()

        // Among the database's changes, and again as the zone's own fetch error.
        await mac.backend.setDeletionSignals(2)
        try await pad.sync.deleteCloudData()
        await mac.syncNow()

        #expect(cloud.refusedCalls == [], "the backend was awaited from inside its own event: the real engine ends the app here")
        #expect(!mac.sync.isEnabled && mac.sync.failure == .cloudDataDeleted)
        #expect(await mac.backend.isStopped)
        #expect(try await mac.store.items(in: .all).count == 1)

        // Turning sync on again uploads the library afresh, once.
        try await mac.sync.setEnabled(true)
        await mac.syncNow()
        #expect(mac.sync.status == .upToDate && cloud.refusedCalls == [])
        #expect(cloud.recordCount(account: "account-A") == 3)
    }

    @Test func anAccountChangeTheEngineReportsStopsSyncOutsideTheEvent() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        try await pad.makeDocument("Private to account A")
        await pad.syncNow()
        #expect(cloud.recordCount(account: "account-A") == 3)

        // Signed out of iCloud; the engine says so before the app asks.
        cloud.signIn(nil)
        await pad.backend.engineNoticesTheAccount()
        await eventually("the iPad saw that nobody is signed in") { pad.sync.availability == .noAccount }
        await eventually("the backend was stopped") { await pad.backend.isStopped }
        await eventually("the status says iCloud is unavailable") { pad.sync.status == .cloudUnavailable }
        #expect(cloud.refusedCalls == [], "the backend was awaited from inside its own event: the real engine ends the app here")
        #expect(pad.sync.isEnabled)
        #expect(try await pad.store.items(in: .all).count == 1)

        // Back on the same account: sync starts again. Then someone else
        // signs in, and the engine reports that too.
        cloud.signIn("account-A")
        await pad.sync.evaluateAccount()
        #expect(pad.sync.availability == .ready)
        #expect(await !pad.backend.isStopped)
        cloud.signIn("account-B")
        await pad.backend.engineNoticesTheAccount()
        await eventually("the iPad saw another account") { pad.sync.availability == .accountChanged }
        await eventually("the backend was stopped") { await pad.backend.isStopped }
        #expect(cloud.refusedCalls == [])
        await pad.syncNow()
        #expect(cloud.recordCount(account: "account-B") == 0 && cloud.recordCount(account: "account-A") == 3)
        #expect(try await pad.store.items(in: .all).count == 1)
    }

    @Test func aFullRefetchIsHandedOverOutsideTheEventThatAskedForIt() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let mac = try await TestDevice.syncing("Mac", cloud: cloud)
        let notebook = try await pad.makeNotebook("Journal", pages: 2)
        await pad.syncNow()
        await mac.syncNow()
        #expect(try await mac.pages(notebook).count == 2)

        // The Mac deletes the document for good and has not sent that yet.
        // The iPad, not knowing, renames it.
        try await mac.store.moveToRecentlyDeleted([notebook.id])
        try await mac.store.deletePermanently([notebook.id])
        let renamed = try await pad.store.rename(notebook.id, to: "Journal continued")
        await pad.syncNow()

        // The Mac fetches before it sends. The edit wins, and what the Mac
        // threw away has to be read again from the start.
        try await mac.backend.engineFetches()
        #expect(cloud.refusedCalls == [], "the refetch was started inside the event that asked for it: the real engine ends the app here")
        #expect(try await mac.store.item(notebook.id)?.name == renamed.name)
        #expect(try await mac.pages(notebook).count == 2, "the pages were not read again")

        await mac.syncNow()
        await pad.syncNow()
        let onThePad = try await pad.dump()
        let onTheMac = try await mac.dump()
        #expect(onThePad == onTheMac)
        #expect(try await pad.pages(notebook).count == 2)
    }

    /// The mark is a task-local, like CloudKit's: a plain `Task` started
    /// inside an event carries it along and is refused as the event itself
    /// would be; only a detached task is outside. (This is about the pretend
    /// backend and the language, so it reads the same before and after the
    /// fix. It is why "start a task" is not enough of a hand-over.)
    @Test func aPlainTaskStartedInsideAnEventIsStillInsideIt() async throws {
        let cloud = FakeCloud()
        let device = try TestDevice("Mac", cloud: cloud)
        let backend = device.backend

        let plain = SendableBox<Task<Void, Never>>()
        try await backend.start { event in
            guard case .accountChanged = event else { return }
            plain.value = Task { await backend.stop() }
        }
        cloud.signIn(nil)
        await backend.engineNoticesTheAccount()
        await plain.value?.value
        #expect(cloud.refusedCalls == ["stop"])
        #expect(await !backend.isStopped)

        let detached = SendableBox<Task<Void, Never>>()
        try await backend.start { event in
            guard case .accountChanged = event else { return }
            detached.value = Task.detached { await backend.stop() }
        }
        cloud.signIn("account-B")
        await backend.engineNoticesTheAccount()
        await detached.value?.value
        #expect(cloud.refusedCalls == ["stop"], "the detached task was refused too")
        #expect(await backend.isStopped)
    }
}

/// Somewhere a `@Sendable` closure can leave one value for the test.
private final class SendableBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?
    var value: Value? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
