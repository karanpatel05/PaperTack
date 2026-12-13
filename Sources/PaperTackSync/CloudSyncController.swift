import CloudKit
import Foundation
import Network
import Observation
import PaperTackCore
import PaperTackStore

/// The one place the app asks about sync and tells it things.
///
/// Everything shown comes from real state: the pending count is the outbox's
/// row count, "up to date" needs a finished fetch and an empty outbox, and a
/// build with no iCloud container says so instead of showing a switch that
/// does nothing.
@MainActor @Observable
public final class CloudSyncController {
    public enum Availability: Sendable, Equatable {
        /// This build was made without an iCloud container.
        case notConfigured
        case checking
        case ready
        case noAccount
        case restricted
        case temporarilyUnavailable
        /// Sync was on for one iCloud account and the device is now signed in
        /// to another. Nothing moves until the person decides.
        case accountChanged
        case unknown
    }

    public private(set) var isEnabled = false
    public private(set) var availability: Availability = .checking
    public private(set) var snapshot = SyncSnapshot()
    public private(set) var counts = LibraryStore.SyncCounts()
    public private(set) var lastSynced: Date?
    public private(set) var failure: SyncFailure?
    public private(set) var conflicts: [SyncConflict] = []
    /// Documents with something that is only in iCloud.
    public private(set) var cloudOnlyItems: Set<ItemID> = []
    public private(set) var downloading: Set<ItemID> = []
    /// Another device runs a newer PaperTack and has sent something this
    /// version cannot read. It is kept aside, untouched.
    public private(set) var needsNewerApp = false
    public private(set) var downloadsOnDemand = false
    /// A switch is being thrown; the control that throws it waits.
    public private(set) var isChangingState = false
    /// Why sync is paused while the reader's switch stays on: PaperTack Pro
    /// has ended. Nil while it is not paused.
    public private(set) var pausedBecause: SyncPauseReason?
    /// What the app's subscription store last said (`setEntitlement`).
    public private(set) var entitlement: SyncEntitlement = .entitled
    /// "Download from iCloud" is under way.
    public private(set) var isDownloadingEverything = false

    /// Called after changes from another device were written, so open
    /// windows reload.
    public var onLibraryChanged: (@MainActor (SyncApplyReport) -> Void)?

    public var status: SyncStatus { .resolve(snapshot) }

    private let store: LibraryStore
    private let backend: (any SyncBackend)?
    private let blobSyncer: BlobSyncer?
    private var isRunning = false
    private var engineActive = false
    private var transferTask: Task<Void, Never>?
    private var transferWantsAnotherPass = false
    private var changeDebounce: Task<Void, Never>?
    private var pathMonitor: NWPathMonitor?
    private var accountObserver: (any NSObjectProtocol)?
    /// What an event asked for that stops or restarts the backend, running
    /// outside that event (`outsideTheEvent`).
    private var handedOver: Task<Void, Never>?

    public init(store: LibraryStore, backend: (any SyncBackend)?, monitorsNetwork: Bool = true) {
        self.store = store
        self.backend = backend
        blobSyncer = backend.map { BlobSyncer(store: store, transport: $0.blobs) }
        if backend == nil { availability = .notConfigured }
        if monitorsNetwork, backend != nil {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let online = path.status == .satisfied
                Task { @MainActor in self?.setOnline(online) }
            }
            monitor.start(queue: DispatchQueue(label: "PaperTack.sync.reachability"))
            pathMonitor = monitor
        }
    }

    /// The real thing when this build has a container; otherwise a
    /// controller that truthfully reports sync as not set up.
    public static func forApp(store: LibraryStore) -> CloudSyncController {
        let backend = CloudSyncConfiguration.fromBundle().map { CloudKitSyncBackend(store: store, configuration: $0) }
        return CloudSyncController(store: store, backend: backend)
    }

    // MARK: - Lifecycle

    /// Reads the saved choice and, if sync is on and the account is the one
    /// it was on for, starts.
    public func start() async {
        isEnabled = (try? await store.syncIsEnabled()) ?? false
        // Sync went off here because iCloud's data was removed, and the reader
        // has neither turned it on again nor dismissed that: it is still said,
        // also to someone who was not looking when it happened.
        if !isEnabled, (try? await store.syncMetaString(SyncMetaKey.stoppedBecause)) == SyncMetaKey.cloudDataDeleted {
            failure = .cloudDataDeleted
        }
        if isEnabled, let stored = try? await store.syncMetaString(SyncMetaKey.pausedBecause) {
            pausedBecause = SyncPauseReason(rawValue: stored) ?? .proEnded
        }
        switch entitlement {
        case .notEntitled(let reason) where isEnabled: await setPaused(reason)
        case .entitled where pausedBecause != nil: await setPaused(nil)
        default: snapshot.isPaused = pausedBecause != nil
        }
        downloadsOnDemand = (try? await store.syncMetaString(SyncMetaKey.downloadOnDemand)) == "1"
        if let text = try? await store.syncMetaString(SyncMetaKey.lastSynced), let seconds = Double(text) {
            lastSynced = Date(timeIntervalSinceReferenceDate: seconds)
        }
        snapshot.isEnabled = isEnabled
        await refresh()
        guard backend != nil else { return }
        if accountObserver == nil {
            accountObserver = NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in await self?.evaluateAccount() }
            }
        }
        await evaluateAccount()
    }

    /// Checks who is signed in and starts or stops accordingly. Run at
    /// launch, when iCloud says the account changed, and when the app comes
    /// to the front.
    public func evaluateAccount() async {
        guard let backend else { return }
        let state = await backend.accountState()
        switch state {
        case .available(let id):
            let known = try? await store.syncMetaString(SyncMetaKey.account)
            if isEnabled, let known, known != id {
                // Never merged into a different account on its own.
                availability = .accountChanged
                await stopBackend()
            } else {
                availability = .ready
                if isEnabled {
                    if known == nil { try? await store.syncSetMetaString(SyncMetaKey.account, id) }
                    await startBackend()
                }
            }
        case .noAccount:
            availability = .noAccount
            await stopBackend()
        case .restricted:
            availability = .restricted
            await stopBackend()
        case .temporarilyUnavailable:
            availability = .temporarilyUnavailable
            await stopBackend()
        case .couldNotDetermine:
            availability = .unknown
            await stopBackend()
        }
        snapshot.accountAvailable = availability == .ready
    }

    /// Whether turning sync on now would attach this library to a different
    /// iCloud account from the one it last synced with. The screen asks
    /// before doing that.
    public func enablingWouldSwitchAccounts() async -> Bool {
        guard let backend, case .available(let id) = await backend.accountState(),
              let known = try? await store.syncMetaString(SyncMetaKey.account) else { return false }
        return known != id
    }

    public enum EnableError: Error, Equatable {
        case notConfigured
        case accountUnavailable
        case failed
        /// iCloud sync is part of PaperTack Pro, and this reader does not have it.
        case proRequired
        /// The subscription store has not answered yet since launch.
        case proNotYetKnown
    }

    /// Turns sync on or off **for this device**. Off stops syncing and
    /// nothing else: every document stays here, and everything in iCloud
    /// stays there.
    public func setEnabled(_ enabled: Bool) async throws {
        guard let backend else { throw EnableError.notConfigured }
        isChangingState = true
        defer { isChangingState = false }
        if !enabled {
            await stopBackend()
            try await store.syncSetEnabled(false)
            // Off is off: there is nothing left to pause.
            await setPaused(nil)
            isEnabled = false
            snapshot.isEnabled = false
            await refresh()
            return
        }
        switch entitlement {
        case .entitled: break
        case .notEntitled: throw EnableError.proRequired
        case .unknown: throw EnableError.proNotYetKnown
        }
        guard case .available(let id) = await backend.accountState() else {
            await evaluateAccount()
            throw EnableError.accountUnavailable
        }
        do {
            if let known = try await store.syncMetaString(SyncMetaKey.account), known != id {
                // What the previous account confirmed means nothing to this
                // one. The documents themselves are not touched.
                try await store.syncResetCloudKnowledge()
            }
            if try await store.syncHasConfirmedRecords(), (try? await backend.libraryZoneExists()) == false {
                // iCloud's data was removed while sync was off here. Turning
                // sync on is the reader's latest word: what was confirmed is
                // forgotten and everything goes up again, instead of sync
                // turning itself off at its first read. While the zone is
                // there, what is known is kept, so a document deleted while
                // sync was off is still deleted from iCloud. If iCloud cannot
                // be asked now, what is known is kept as well.
                try await store.syncResetCloudKnowledge()
            }
            if try await store.syncMetaString(SyncMetaKey.recoveryCopy) == nil {
                let copy = try await store.syncWriteRecoveryCopy()
                try await store.syncSetMetaString(SyncMetaKey.recoveryCopy, copy.lastPathComponent)
            }
            try await store.syncSetMetaString(SyncMetaKey.account, id)
            try await store.syncSetEnabled(true)
        } catch {
            throw EnableError.failed
        }
        isEnabled = true
        snapshot.isEnabled = true
        failure = nil
        try? await store.syncSetMetaString(SyncMetaKey.stoppedBecause, nil)
        availability = .ready
        snapshot.accountAvailable = true
        await refresh()
        await startBackend()
    }

    /// The device is signed in to a different iCloud account than this
    /// library was syncing with.
    public enum AccountChoice: Sendable {
        /// Upload this library to the account now signed in.
        case syncWithCurrentAccount
        /// Keep everything on this device and stop syncing.
        case stopSyncing
    }

    public func resolveAccountChange(_ choice: AccountChoice) async throws {
        switch choice {
        case .stopSyncing:
            try await setEnabled(false)
            await evaluateAccount()
        case .syncWithCurrentAccount:
            // `setEnabled` sees the different account and starts afresh.
            try await setEnabled(true)
        }
    }

    private func startBackend() async {
        // Paused: PaperTack Pro has ended. Every way into syncing (launch,
        // coming to the front, Sync Now, an account change, the switch)
        // comes through here.
        guard let backend, !isRunning, pausedBecause == nil else { return }
        isRunning = true
        snapshot.remoteChangesProcessed = false
        do {
            try await backend.start { [weak self] event in await self?.handle(event) }
            runTransfers()
        } catch {
            isRunning = false
            failure = .other("start")
            await refresh()
        }
    }

    private func stopBackend() async {
        guard let backend, isRunning else { return }
        isRunning = false
        transferTask?.cancel()
        await backend.stop()
        engineActive = false
        snapshot.isTransferring = false
    }

    // MARK: - PaperTack Pro

    /// What the app's subscription store says now. The app calls this when
    /// the controller is made and whenever the answer changes.
    ///
    /// Pro ended: sync pauses. The switch stays on, so every edit and
    /// deletion keeps queuing; the engine is stopped; nothing in iCloud is
    /// touched, the 30-day removal of originals included. The reason is
    /// kept with the library, so a relaunch stays paused until the store
    /// says Pro is back. Pro back: sync resumes through the usual start and
    /// sends what built up. Not known: nothing changes.
    public func setEntitlement(_ new: SyncEntitlement) async {
        entitlement = new
        switch new {
        case .unknown:
            return
        case .entitled:
            guard pausedBecause != nil else { return }
            await setPaused(nil)
            await evaluateAccount()
        case .notEntitled(let reason):
            guard isEnabled, pausedBecause != reason else { return }
            await setPaused(reason)
            await stopBackend()
        }
        await refresh()
    }

    private func setPaused(_ reason: SyncPauseReason?) async {
        pausedBecause = reason
        snapshot.isPaused = reason != nil
        try? await store.syncSetMetaString(SyncMetaKey.pausedBecause, reason?.rawValue)
    }

    // MARK: - Download from iCloud

    public enum DownloadError: Error, Equatable {
        case notConfigured
        case accountUnavailable
        /// This library synced with another iCloud account.
        case accountDiffers
        /// iCloud could not be read now (offline, or the service).
        case couldNotReach
    }

    public struct DownloadReport: Equatable, Sendable {
        public var records = 0
        public var files = 0
        public var filesFailed = 0
        public init() {}
    }

    /// Brings to this device everything of this library that iCloud holds,
    /// once, and sends nothing: the recovery route for a reader whose Pro
    /// has ended (the brief: provide a download route for existing remote
    /// documents even when sync is no longer active). Free, whatever the
    /// subscription. It reads with direct questions, not the sync engine, so
    /// nothing is sent and the engine's saved position is untouched; the
    /// pause, if any, stays.
    public func downloadEverythingFromICloud() async throws -> DownloadReport {
        guard let backend, let blobSyncer else { throw DownloadError.notConfigured }
        guard case .available(let id) = await backend.accountState() else { throw DownloadError.accountUnavailable }
        if let known = try? await store.syncMetaString(SyncMetaKey.account), known != id {
            // Another account's iCloud is not this library's to merge in.
            throw DownloadError.accountDiffers
        }
        isDownloadingEverything = true
        defer { isDownloadingEverything = false }
        let records: [SyncIncoming]
        do {
            records = try await backend.readEverything()
        } catch {
            throw DownloadError.couldNotReach
        }
        var report = DownloadReport()
        if !records.isEmpty {
            // The same merge as any read: edits waiting here stay and win
            // where they should; nothing here is deleted.
            let applied = try await store.syncApply(modifications: records, deletions: [])
            report.records = records.count
            if applied.changed > 0 { onLibraryChanged?(applied) }
        }
        let files = await blobSyncer.downloadMissing(limit: 10_000)
        report.files = files.completed
        report.filesFailed = files.failed
        if files.completed > 0 { onLibraryChanged?(SyncApplyReport()) }
        await refresh()
        return report
    }

    // MARK: - Events

    private func handle(_ event: SyncBackendEvent) async {
        switch event {
        case .activity(let transferring):
            engineActive = transferring
            snapshot.isTransferring = engineActive || transferTask != nil
        case .applied(let report):
            await refresh()
            if report.changed > 0 { onLibraryChanged?(report) }
            runTransfers()
        case .sent:
            await refresh()
            await noteIfSettled()
        case .fetchCompleted:
            snapshot.remoteChangesProcessed = true
            await refresh()
            await noteIfSettled()
            runTransfers()
        case .accountChanged:
            outsideTheEvent { await $0.evaluateAccount() }
        case .recovered:
            if failure != .cloudDataDeleted { failure = nil }
            await refresh()
        case .failure(.cloudDataDeleted):
            outsideTheEvent { await $0.cloudDataWasDeleted() }
        case .failure(let other):
            failure = other
            await refresh()
        }
    }

    /// Someone removed PaperTack's data from iCloud. That was a decision
    /// about iCloud, not about this device: the library stays, sync goes
    /// off, and turning it back on uploads again.
    private func cloudDataWasDeleted() async {
        await stopBackend()
        try? await store.syncSetEnabled(false)
        try? await store.syncResetCloudKnowledge()
        // Kept with the library, so it is still said after a relaunch.
        try? await store.syncSetMetaString(SyncMetaKey.stoppedBecause, SyncMetaKey.cloudDataDeleted)
        await setPaused(nil)
        isEnabled = false
        snapshot.isEnabled = false
        failure = .cloudDataDeleted
        await refresh()
    }

    /// Does what stops or restarts the backend once the event that asked for
    /// it has returned, never inside it.
    ///
    /// The real backend reports from inside CKSyncEngine's delegate
    /// callbacks, and stopping it awaits the engine, which CloudKit forbids
    /// there (`SyncEngineCallback`). One at a time, in the order they were
    /// asked for.
    private func outsideTheEvent(_ work: @escaping @MainActor @Sendable (CloudSyncController) async -> Void) {
        let earlier = handedOver
        handedOver = SyncEngineCallback.handOver { [weak self] in
            await earlier?.value
            guard let self else { return }
            await work(self)
        }
    }

    /// Returns when everything events have handed over is done. Never call
    /// it from inside an event: it waits for the backend to stop.
    private func finishHandedOverWork() async {
        while let task = handedOver {
            await task.value
            if handedOver == task { handedOver = nil }
        }
    }

    /// "Last synced" is only moved when it is true: the server's changes are
    /// in and nothing of ours is waiting.
    private func noteIfSettled() async {
        // A pass that ended by stopping sync settled nothing.
        guard isRunning, snapshot.remoteChangesProcessed, counts.pendingChanges == 0, counts.pendingUploads == 0 else { return }
        let now = Date()
        lastSynced = now
        try? await store.syncSetMetaString(SyncMetaKey.lastSynced, String(now.timeIntervalSinceReferenceDate))
    }

    func setOnline(_ online: Bool) {
        let wasOnline = snapshot.isOnline
        snapshot.isOnline = online
        if online, !wasOnline, isRunning {
            Task { await self.backend?.localChangesQueued() }
            runTransfers()
        }
    }

    // MARK: - What the app tells sync

    /// Something was saved. Coalesced, so a burst of strokes costs one look
    /// at the outbox after the pen lifts rather than one per stroke.
    public func localDidChange() {
        guard isEnabled else { return }
        changeDebounce?.cancel()
        changeDebounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, let self else { return }
            await self.refresh()
            guard self.isRunning else { return }
            await self.backend?.localChangesQueued()
            self.runTransfers()
        }
    }

    /// The note a Sync Now leaves when it fails while online.
    private static let syncNowFailed = "syncNow"

    /// Sends and fetches now. Returns when both have finished or failed.
    public func syncNow() async {
        guard let backend else { return }
        await evaluateAccount()
        guard isRunning else { return }
        await runTransfersAndWait()
        // An upload may have found that iCloud's data was deleted: sync is
        // stopped for it before anything is sent.
        await finishHandedOverWork()
        guard isRunning else {
            await refresh()
            return
        }
        do {
            try await backend.syncNow()
            // That pass may have learned that the account changed or that
            // iCloud's data was deleted. Sync is stopped for it before
            // anything more is sent.
            await finishHandedOverWork()
            // Whatever the fetch brought may need its originals, and merging
            // may have left something to send.
            await runTransfersAndWait()
            if isRunning, (try? await store.syncCounts().pendingChanges) ?? 0 > 0 { try await backend.syncNow() }
            // This Sync Now got through, so the note an earlier one left is no
            // longer true. Only that note: another reason (a full iCloud, data
            // that could not be stored) is cleared by what fixes it.
            if failure == .other(Self.syncNowFailed) { failure = nil }
        } catch {
            // A pass cut short because sync was stopped under it (the
            // account changed, iCloud's data was deleted) did not fail.
            await finishHandedOverWork()
            if isRunning, snapshot.isOnline { failure = failure ?? .other(Self.syncNowFailed) }
        }
        await refresh()
        await noteIfSettled()
    }

    public func appBecameActive() async {
        guard backend != nil, isEnabled else { return }
        await evaluateAccount()
        guard isRunning else { return }
        try? await backend?.syncNow()
        await finishHandedOverWork()
        await refresh()
    }

    // MARK: - Originals

    private func runTransfers() {
        guard isRunning, blobSyncer != nil else { return }
        guard transferTask == nil else {
            transferWantsAnotherPass = true
            return
        }
        snapshot.isTransferring = true
        transferTask = Task { [weak self] in
            let movedAFile = await self?.transferPass() ?? false
            guard let self else { return }
            self.transferTask = nil
            self.snapshot.isTransferring = self.engineActive
            await self.refresh()
            // A pass that moved no file settled nothing that was not
            // settled before it: "last synced" stays where it was.
            if movedAFile { await self.noteIfSettled() }
            if self.transferWantsAnotherPass {
                self.transferWantsAnotherPass = false
                self.runTransfers()
            }
        }
    }

    private func runTransfersAndWait() async {
        runTransfers()
        // A pass that finds more to do starts another before it ends.
        while let task = transferTask { await task.value }
    }

    /// One pass over the original files. True when a file went up or came down.
    private func transferPass() async -> Bool {
        guard let blobSyncer, let backend else { return false }
        let uploaded = await blobSyncer.uploadPending(ifTheZoneIsMissing: await backend.whenASaveFindsNoZone())
        if uploaded.stopped == .cloudDataDeleted {
            // Handed over like the backend's own report: this pass can be
            // running in a task that was started inside a backend event.
            outsideTheEvent { await $0.cloudDataWasDeleted() }
            return false
        }
        var movedAFile = uploaded.completed > 0
        if uploaded.completed > 0 {
            // Records that were waiting for these files can go now.
            await backend.localChangesQueued()
        }
        if uploaded.stopped == .quotaExceeded { failure = .quotaExceeded }
        if !downloadsOnDemand, !Task.isCancelled {
            let downloaded = await blobSyncer.downloadMissing()
            if downloaded.completed > 0 {
                movedAFile = true
                onLibraryChanged?(SyncApplyReport())
            }
        }
        await blobSyncer.deleteExpired()
        return movedAFile
    }

    /// Fetches everything one document shows, for opening it or keeping it
    /// offline. Returns whether it is all here afterwards.
    @discardableResult
    public func download(_ item: ItemID) async -> Bool {
        // Also while paused: a document whose files are only in iCloud must
        // still open (the brief: do not trap files). This only fetches.
        guard let blobSyncer, isRunning || pausedBecause != nil else { return false }
        downloading.insert(item)
        let pass = await blobSyncer.downloadMissing(for: item)
        downloading.remove(item)
        await refresh()
        if pass.completed > 0 { onLibraryChanged?(SyncApplyReport()) }
        return (try? await store.syncIsAvailableOffline(item)) ?? false
    }

    /// Frees this device's copy of a document's originals that iCloud holds.
    /// The document stays in the library and downloads again when opened.
    public func removeDownloads(_ item: ItemID) async {
        guard let blobSyncer, isRunning else { return }
        let freed = await blobSyncer.removeDownloads(of: item)
        await refresh()
        if freed > 0 { onLibraryChanged?(SyncApplyReport()) }
    }

    public func setDownloadsOnDemand(_ onDemand: Bool) async {
        downloadsOnDemand = onDemand
        try? await store.syncSetMetaString(SyncMetaKey.downloadOnDemand, onDemand ? "1" : nil)
        if !onDemand { runTransfers() }
    }

    // MARK: - Conflicts and the far end

    public func resolveConflict(_ id: String, keepingCopy: Bool) async {
        try? await store.syncResolveConflict(id, keepingCopy: keepingCopy)
        await refresh()
        if !keepingCopy {
            onLibraryChanged?(SyncApplyReport())
            localDidChange()
        }
    }

    /// Deletes PaperTack's data from iCloud and turns sync off here. Every
    /// document on this device stays. Other devices keep theirs too, and
    /// stop syncing when they notice.
    public func deleteCloudData() async throws {
        guard let backend else { throw EnableError.notConfigured }
        isChangingState = true
        defer { isChangingState = false }
        await stopBackend()
        try await backend.deleteAllCloudData()
        try await store.syncSetEnabled(false)
        try await store.syncResetCloudKnowledge()
        // The reader chose this here: there is nothing to tell them later.
        try? await store.syncSetMetaString(SyncMetaKey.stoppedBecause, nil)
        await setPaused(nil)
        isEnabled = false
        snapshot.isEnabled = false
        failure = nil
        await refresh()
    }

    /// The reader has seen that iCloud's data was removed and that sync is
    /// off on this device, and does not need to be told again. Nothing else
    /// changes: sync stays off and every document stays.
    public func dismissCloudDataDeleted() async {
        guard failure == .cloudDataDeleted else { return }
        failure = nil
        try? await store.syncSetMetaString(SyncMetaKey.stoppedBecause, nil)
        await refresh()
    }

    // MARK: - Reading the store

    public func refresh() async {
        if let fresh = try? await store.syncCounts() { counts = fresh }
        conflicts = (try? await store.syncConflicts()) ?? []
        cloudOnlyItems = (try? await store.syncCloudOnlyItems()) ?? []
        needsNewerApp = (try? await store.syncHasRecordsFromNewerApp()) ?? false
        snapshot.pendingChanges = counts.pendingChanges
        snapshot.pendingUploads = counts.pendingUploads
        snapshot.unresolvedConflicts = counts.unresolvedConflicts
        snapshot.hasError = failure != nil || needsNewerApp || counts.failedChanges > 0
    }
}
