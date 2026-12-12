import Foundation
import PaperTackCore
import PaperTackStore

/// Whether iCloud can be used right now, and as whom.
public enum CloudAccountState: Sendable, Equatable {
    /// Signed in. `id` is CloudKit's opaque name for the account; it is
    /// compared, never shown.
    case available(id: String)
    case noAccount
    /// Parental controls or device management forbid iCloud here.
    case restricted
    case temporarilyUnavailable
    case couldNotDetermine

    public var accountID: String? {
        if case .available(let id) = self { return id }
        return nil
    }
}

/// Whether this reader may sync, as the app's subscription store says:
/// iCloud sync is part of PaperTack Pro (owner, 2026-12-12). The app gives
/// it to `CloudSyncController.setEntitlement(_:)` whenever it changes.
public enum SyncEntitlement: Sendable, Equatable {
    /// Pro, or a build that does not sell it.
    case entitled
    /// Pro has ended, as far as the subscription store can tell: sync
    /// pauses until it is back. Nothing is turned off or deleted.
    case notEntitled(SyncPauseReason)
    /// Not known yet (the store has not answered since launch). Changes
    /// nothing: a paused library stays paused, a syncing one syncs.
    case unknown

    /// The answer for a subscription store in the state given.
    /// - Parameters:
    ///   - sellsPro: the build has product IDs; without them sync is free.
    ///   - hasAnswered: the store has finished a refresh since launch.
    ///   - hasPro: the store's answer, with its hold while the App Store
    ///     cannot be asked already applied.
    ///   - billingProblem: the subscription is in Apple's billing retry.
    public static func forSubscription(sellsPro: Bool, hasAnswered: Bool, hasPro: Bool, billingProblem: Bool) -> SyncEntitlement {
        guard sellsPro else { return .entitled }
        guard hasAnswered else { return .unknown }
        if hasPro { return .entitled }
        return .notEntitled(billingProblem ? .billingProblem : .proEnded)
    }
}

/// Why sync is paused.
public enum SyncPauseReason: String, Sendable, Equatable {
    /// PaperTack Pro, or its free trial, has ended.
    case proEnded
    /// Apple could not take the payment and its grace period is over.
    case billingProblem
}

/// Why sync stopped making progress, in terms a person can act on.
public enum SyncFailure: Sendable, Equatable {
    case quotaExceeded
    /// PaperTack's data was deleted from iCloud, here or on another device.
    case cloudDataDeleted
    case other(String)
}

public enum SyncBackendEvent: Sendable {
    /// A fetch or send started or stopped.
    case activity(isTransferring: Bool)
    /// Changes from the server were written to the library.
    case applied(SyncApplyReport)
    /// The server answered a send; the pending count has moved.
    case sent
    /// A fetch ran to the end: what the server had is now here.
    case fetchCompleted
    case accountChanged
    case failure(SyncFailure)
    /// The cause of an earlier failure is gone (a send went through).
    case recovered
}

/// Doing what stops or restarts the sync engine when the engine itself asked
/// for it.
///
/// CKSyncEngine reports through delegate callbacks and waits for each one to
/// return. CloudKit ends the app when one of the engine's own async calls
/// (`cancelOperations`, `sendChanges`, `fetchChanges`) is awaited from a task
/// that is inside a callback: "Cannot await a call into CKSyncEngine from
/// within a delegate callback" (met against real iCloud on 2026-12-11). It
/// tells by a mark on the task, a task-local, and a plain `Task` started
/// inside the callback carries the mark along. Only a detached task is
/// outside.
enum SyncEngineCallback {
    /// Starts `work` outside the callback this is called from, and returns
    /// at once.
    @discardableResult
    static func handOver(_ work: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        Task.detached { await work() }
    }
}

/// What a missing library zone means to a device: not made yet, or
/// PaperTack's data was removed from iCloud. Said once, here.
///
/// A device finds the zone missing in two ways, and each has its own fact:
///
/// - **iCloud reports the zone deleted.** Against real iCloud on 2026-12-11
///   a brand-new engine was told of a deletion made up to 21 minutes before
///   sync was turned on, and sync turned itself off again. So a report
///   counts as news only once the first read after a start with no saved
///   place in iCloud's changes has finished. Before that it is about
///   something that happened before the reader turned sync on.
/// - **A save is answered "zone not found".** A device with edits waiting
///   sends before it reads. This is decided by what iCloud has confirmed
///   for the library (`LibraryStore.syncHasConfirmedRecords`), which is
///   kept with the library and is the same after the app is opened again:
///   nothing confirmed, and the zone is simply not made yet and is this
///   device's to make; anything confirmed, and the zone those records
///   were in is gone: making it again would put a part of the library
///   back after Delete iCloud Data.
///
/// The two cannot end differently for one device. A report wrongly taken
/// for old news is followed by a save, and a save that finds no zone on a
/// library with confirmed records stops it.
public struct JustTurnedOn: Sendable, Equatable {
    public enum MissingZone: Sendable, Equatable {
        /// Not made yet: make it and carry on.
        case notMadeYet
        /// PaperTack's data was removed from iCloud: stop, say so, keep
        /// everything.
        case iCloudDataWasDeleted
    }

    private var firstReadIsDone: Bool

    /// True from a start with no saved place in iCloud's changes until the
    /// first read after it has finished.
    var isUnderWay: Bool { !firstReadIsDone }

    init(startedWithASavedPosition: Bool) {
        firstReadIsDone = startedWithASavedPosition
    }

    mutating func firstReadFinished() {
        firstReadIsDone = true
    }

    /// iCloud reports that the library zone was deleted.
    var whenTheZoneIsReportedDeleted: MissingZone { isUnderWay ? .notMadeYet : .iCloudDataWasDeleted }

    /// A save was answered "zone not found" (or "deleted by the user").
    static func whenASaveFindsNoZone(somethingWasConfirmed: Bool) -> MissingZone {
        somethingWasConfirmed ? .iCloudDataWasDeleted : .notMadeYet
    }
}

extension JustTurnedOn.MissingZone {
    /// The zone for original files is not there when one is to be uploaded.
    ///
    /// That zone is made by the first upload into it. So for a device that
    /// has just turned sync on, and for a library that has had no file
    /// before, "not there" is "not made yet". For a device that has synced
    /// it can also mean that PaperTack's data was removed from iCloud: then
    /// the library zone is gone as well, and the file must not be put back.
    /// `libraryZoneExists` is asked only when the answer depends on it.
    static func whenTheZoneForOriginalsIsMissing(for device: JustTurnedOn.MissingZone,
                                                 libraryZoneExists: @Sendable () async throws -> Bool) async rethrows -> JustTurnedOn.MissingZone {
        guard device == .iCloudDataWasDeleted else { return .notMadeYet }
        return try await libraryZoneExists() ? .notMadeYet : .iCloudDataWasDeleted
    }
}

/// Moves original files to and from iCloud, one at a time, by their SHA-256.
public protocol BlobTransport: Sendable {
    func exists(_ sha256: String) async throws -> Bool
    /// `ifTheZoneIsMissing` is what a missing zone means for this device now
    /// (`SyncBackend.whenASaveFindsNoZone`). Throws `cloudDataDeleted`
    /// rather than make the zone again after iCloud's data was removed.
    func upload(_ sha256: String, from fileURL: URL, byteCount: Int64, ifTheZoneIsMissing: JustTurnedOn.MissingZone) async throws
    /// A temporary file holding the bytes, or nil if iCloud does not have
    /// them. The caller verifies the hash; this only fetches.
    func download(_ sha256: String) async throws -> URL?
    /// Deleting something already absent is success.
    func delete(_ sha256: String) async throws
}

public enum BlobTransportError: Error, Equatable, Sendable {
    case quotaExceeded
    /// Network, account or service trouble: stop this pass and try later.
    case unavailable
    /// PaperTack's data was removed from iCloud; nothing was uploaded.
    case cloudDataDeleted
    case other(String)
}

/// One iCloud account's records and files, however they are reached. The
/// real one is CloudKit; tests use a pretend server, so everything above
/// this line — the controller, the status, account switching — and
/// everything below it in the store is exercised by the same code paths
/// either way.
public protocol SyncBackend: Sendable {
    var blobs: any BlobTransport { get }
    func accountState() async -> CloudAccountState
    /// Begins syncing and keeps going until `stop`. Remote changes are
    /// written to the store before the matching event is delivered.
    func start(events: @escaping @Sendable (SyncBackendEvent) async -> Void) async throws
    func stop() async
    /// New entries are in the outbox, or held-back records may now go.
    func localChangesQueued() async
    /// Send and fetch now, and return when both have finished.
    func syncNow() async throws
    /// What it means for this device, now, that a save finds no zone
    /// (`JustTurnedOn`). The backend reads its own saves this way; this is
    /// for the original files, which it does not send itself.
    func whenASaveFindsNoZone() async -> JustTurnedOn.MissingZone
    /// Whether the library zone is in iCloud now: a direct question to the
    /// database, not the sync engine's, so it can be asked before syncing
    /// starts. Throws when iCloud cannot be asked.
    func libraryZoneExists() async throws -> Bool
    /// Everything iCloud holds of this library, read with direct questions
    /// from the start: no sync engine, no saved position changed, nothing
    /// sent. Empty when there is no library zone. The recovery route when
    /// sync is paused (`CloudSyncController.downloadEverythingFromICloud`).
    func readEverything() async throws -> [SyncIncoming]
    /// Forget how far fetching had got and read everything again.
    func refetchEverything() async throws
    /// Removes PaperTack's records and files from iCloud. Local documents
    /// are untouched.
    func deleteAllCloudData() async throws
}
