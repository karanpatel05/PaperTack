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

/// "This device has just turned sync on", said once, here.
///
/// From the moment syncing starts with no saved place in iCloud's changes
/// (sync was just turned on, or everything the server had confirmed was
/// forgotten) until the first read after that has finished and the library
/// zone has been seen in iCloud, made by this device or found there. Such a
/// device has nothing in iCloud that it believes in. So when it finds the
/// library zone missing, the zone is simply not made yet and is this
/// device's to make. A device past that point has synced: for it a missing
/// zone means someone removed PaperTack's data from iCloud, and it stops,
/// says so and keeps everything.
///
/// Both halves are needed. The engine's first read can finish before its
/// own "make the zone" has gone out (they race; seen 2026-12-11), and a
/// save sent in that gap finds no zone although nothing was deleted.
///
/// The zone can be found missing in two ways, and both are read from this
/// one fact so they cannot disagree about the same device:
/// - iCloud reports the zone deleted. Against real iCloud on 2026-12-11 a
///   brand-new engine was told of a deletion made up to 21 minutes before
///   sync was turned on, and sync turned itself off again.
/// - A save is answered "zone not found". A device with edits waiting sends
///   before it reads; making the zone again there would put part of a
///   library back into iCloud after Delete iCloud Data.
public struct JustTurnedOn: Sendable, Equatable {
    public enum MissingZone: Sendable, Equatable {
        /// Not made yet: make it and carry on.
        case notMadeYet
        /// PaperTack's data was removed from iCloud.
        case iCloudDataWasDeleted
    }

    private var firstReadIsDone: Bool
    private var zoneWasSeen: Bool

    var isUnderWay: Bool { !(firstReadIsDone && zoneWasSeen) }

    init(startedWithASavedPosition: Bool) {
        firstReadIsDone = startedWithASavedPosition
        zoneWasSeen = startedWithASavedPosition
    }

    mutating func firstReadFinished() {
        firstReadIsDone = true
    }

    /// The library zone is in iCloud: this device made it, saved into it or
    /// read from it.
    mutating func theZoneIsThere() {
        zoneWasSeen = true
    }

    private var missingZone: MissingZone { isUnderWay ? .notMadeYet : .iCloudDataWasDeleted }

    /// iCloud reports that the library zone was deleted.
    var whenTheZoneIsReportedDeleted: MissingZone { missingZone }

    /// A save was answered "zone not found".
    var whenASaveFindsNoZone: MissingZone { missingZone }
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
    /// Forget how far fetching had got and read everything again.
    func refetchEverything() async throws
    /// Removes PaperTack's records and files from iCloud. Local documents
    /// are untouched.
    func deleteAllCloudData() async throws
}
