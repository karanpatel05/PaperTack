#if os(macOS)
// THE SYNC LAB TALKS TO REAL iCLOUD. Three things keep it from doing so by
// accident or to the wrong data, and none of them may be removed:
// 1. Every test is skipped unless PAPERTACK_REAL_ICLOUD=1 is set (with
//    xcodebuild: TEST_RUNNER_PAPERTACK_REAL_ICLOUD=1), so no routine test
//    run reaches iCloud.
// 2. It refuses to run when the app's signature names iCloud's Production
//    environment.
// 3. It refuses to turn sync on or to delete anything when iCloud holds
//    PaperTack data it did not make (`Lab.claimCloud`), and before each
//    deletion it counts what it did not make and stops if there is any
//    (`Lab.stopIfSomethingIsNotTheLabs`).
// What it prints is counts, record and zone NAMES, clock times and the
// app's status words. No name a person typed and no other content of a
// record is printed: where two libraries are compared, names go through
// `Lab.mark`, which keeps only a short digest.
import CloudKit
import CoreGraphics
import CryptoKit
import Foundation
import Security
import Testing
import PaperTackCore
import PaperTackStore
import PaperTackSync
// In the package the fixtures come from the test-support module; in the Mac
// app's sync-lab target Tests/Support/SyntheticDocuments.swift is compiled in.
#if canImport(PaperTackTestSupport)
import PaperTackTestSupport
#endif

// Run one check at a time:
//   xcodebuild test-without-building … -only-testing:"PaperTack-MacSyncLabTests/RealCloudSyncTests/test01c_syncTurnedOnAtIntervalsAfterADeletion()"
// (PAPERTACK_SYNC_LAB_ONLY=<prefix> does the same from inside, should that
// ever stop working.) Built and run against real iCloud on 2026-12-11.
// UNSURE: several engines live in one process, so they share its CloudKit
// caches. An original "downloaded in B" may be helped by what A's upload
// left in that cache; a second real device has no such help.

/// The sync lab: two throwaway libraries, A and B, each with the sync
/// controller the app builds, against real iCloud (CloudKit, Development).
///
/// Hosted in the signed Mac app (scheme `PaperTack-MacSyncLab`), so it runs
/// with the app's iCloud entitlement. Everything is skipped unless
/// `PAPERTACK_REAL_ICLOUD=1` (with xcodebuild:
/// `TEST_RUNNER_PAPERTACK_REAL_ICLOUD=1`), so a routine test run never
/// reaches iCloud. One test per check; each makes what it needs under a name
/// with a random tag, so the order does not matter. A and B stay on disk
/// between launches, in the app's temporary folder, `PaperTackSyncLab`.
///
/// The store calls are the ones `SyncScenarioTests` uses against the pretend
/// cloud (`TestDevice` in FakeCloud.swift); only the backend is real here.
///
/// What this cannot show: both "devices" are one process on one Mac, with one
/// clock and one iCloud sign-in. Apple allows two sync engines on one
/// database for testing in Development only (CKSyncEngineConfiguration.h,
/// `database`). Pushes, a second device's clock, and Production are not
/// covered.
///
/// **And, found on 2026-12-11: nothing a library learns from a saved
/// position.** A library that has already synced is not given what another
/// library on this Mac then does, neither a change nor a deletion. It is
/// Apple's engine and not the app: a bare engine with a few-line delegate
/// behaves the same (`test23`), while CloudKit's own calls return those
/// changes from a saved position (`test22`). So one Mac can judge what a
/// library does when it turns sync on (making the zones, sending, a first
/// full read, what it is told on that read) and what a save is answered
/// (`test01`, `test01b`, `test01c`, `test20`, `test21`). The checks that wait
/// for a library that has already synced to receive something (`test02` to
/// `test17`, `test19`, `test21b`) cannot pass here; they are kept as written
/// for the day two engines on one Mac can stand for two devices.
///
/// `test00_reset` and `test99_cleanUp` delete PaperTack's data from iCloud
/// (Development) for the signed-in account. Never run the lab while a real
/// library on this account has sync turned on in a development build.
@Suite(.serialized,
       .enabled(if: LabGate.isRequested,
                "Real iCloud is off. Set PAPERTACK_REAL_ICLOUD=1 (TEST_RUNNER_PAPERTACK_REAL_ICLOUD=1 with xcodebuild)."),
       .enabled(if: LabGate.isSignedForICloud,
                "This build is not signed with the iCloud entitlement: CloudSyncConfiguration.fromBundle() is nil."),
       .enabled(if: LabGate.isNotProduction,
                "The app's signature names iCloud's Production environment. The lab runs in Development only."),
       .timeLimit(.minutes(30)))
@MainActor struct RealCloudSyncTests {
    // MARK: Reset and clean-up

    /// What iCloud holds now, by counting only: the zones' names, how many
    /// records of each type, how many subscriptions. It asks for no field,
    /// changes nothing, and does not claim the data for the lab.
    @Test func test000_whatICloudHolds() async throws {
        let lab = try Lab()
        let all = try await lab.cloud.allZoneNames()
        print("SYNC LAB | look | zones in the private database: \(all)")
        for zone in [CloudSchema.libraryZone, CloudSchema.originalsZone] where all.contains(zone.zoneName) {
            let types = try await lab.cloud.recordTypes(in: zone)
            let line = types.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", ")
            print("SYNC LAB | look | \(zone.zoneName): \(types.values.reduce(0, +)) records: \(line)")
        }
        print("SYNC LAB | look | database subscriptions: \(try await lab.cloud.subscriptionCount())")
    }

    /// Start of a session: no lab libraries, nothing of PaperTack's in iCloud.
    @Test func test00_reset() async throws {
        try await resetEverything("reset")
    }

    /// End of every session: the same, and the log says whether the zones went.
    @Test func test99_cleanUp() async throws {
        try await resetEverything("clean up")
    }

    // MARK: A fresh start

    /// Resets by itself, because a fresh state is the point of it. A is
    /// given a document, then sync is turned on once. iCloud was emptied by
    /// Delete iCloud Data a moment ago, and a device that turns sync on may
    /// be told so: the log says whether sync stayed on or turned itself off
    /// again. A is left as it ended, for `test21` (the app opened again) and
    /// `test01b` (sync turned on again).
    @Test func test01_zoneCreationOnAFreshState() async throws {
        let check = "zone creation"
        try await resetEverything(check)
        try await withLab { lab in
            let a = try await lab.open("A", syncOn: false)
            // PAPERTACK_SYNC_LAB_NO_DOCUMENT=1: A stays empty, so that this
            // check can put no document of the lab's into iCloud.
            let empty = ProcessInfo.processInfo.environment["PAPERTACK_SYNC_LAB_NO_DOCUMENT"] == "1"
            let kept = empty ? nil : try await a.makeNotebook("Lab made before sync was on \(Lab.tag())")
            try await lab.claimCloud()
            print("SYNC LAB | \(check) | \(Lab.clock()) turning sync on in A, which has \(empty ? "no document" : "one document")")
            let stayedOn = try await turnSyncOnOnce(a, lab: lab, check: check, attempt: 1)
            if let kept {
                #expect(try await a.store.item(kept.id) != nil, "A must keep its document whatever iCloud said")
            }
            if stayedOn {
                let zones = try await lab.cloud.zones()
                #expect(zones.contains { $0.name == CloudSchema.libraryZone.zoneName },
                        "turning sync on did not make the zone \(CloudSchema.libraryZone.zoneName)")
            }
        }
    }

    /// The app opened again on library A exactly as the last check left it:
    /// nothing reset, the switch not touched. On 2026-12-11 the first check
    /// ended the app when A learned that iCloud's data had been deleted,
    /// with sync still switched on in the library: does opening it end the
    /// app again? With the fix it must stay up, and a switch that went off
    /// must stay off. Twenty seconds as launched, then Sync Now (what
    /// bringing the app to the front does) every fifteen; ninety in all.
    @Test func test21_relaunchOfTheLibraryThatMetTheDeletion() async throws {
        let check = "relaunch"
        try await withLab { lab in
            try await lab.claimCloud()
            let exists = FileManager.default.fileExists(atPath: Lab.root.appendingPathComponent("A", isDirectory: true).path)
            try #require(exists, "there is no library A to open again: run test01 first")
            print("SYNC LAB | \(check) | \(Lab.clock()) opening library A as it was left")
            let a = try await lab.open("A", syncOn: false)
            let wasOn = a.sync.isEnabled
            let documents = try await a.store.items(in: .all).count
            print("SYNC LAB | \(check) | \(Lab.clock()) opened: sync \(wasOn ? "ON" : "off"), \(documents) document(s). \(a.state)")
            for second in stride(from: 5, through: 90, by: 5) {
                try await Task.sleep(for: .seconds(5))
                if second >= 20, second % 15 == 5 { await a.sync.syncNow() }
                await a.sync.refresh()
                print("SYNC LAB | \(check) | \(Lab.clock()) still up after \(second) s: sync \(a.sync.isEnabled ? "ON" : "off"). \(a.state)")
            }
            let zones = try await lab.cloud.zones()
            print("SYNC LAB | \(check) | SURVIVED 90 s. Sync was \(wasOn ? "ON" : "off") at launch and is \(a.sync.isEnabled ? "ON" : "off") now. In iCloud: \(zones)")
            #expect(try await a.store.items(in: .all).count == documents, "A lost or gained a document while it was only open")
            if !wasOn { #expect(!a.sync.isEnabled, "sync was off at launch and turned itself on") }
        }
    }

    /// The owner's iPad on 2026-12-11: a device that has synced, so it has
    /// a saved fetch position; it is closed while iCloud's data is deleted
    /// from another device, and nobody turns sync on again. Then it is
    /// opened. With the fix it must be told, turn its sync off and keep its
    /// document, and iCloud must stay empty. A is left as it ended, so
    /// `test21` can open it once more. (On the code before the fix this is
    /// where the app ended; `test21` then says whether it ends again.)
    @Test func test21b_aDeviceWithASavedPositionOpenedAfterADeletion() async throws {
        let check = "opened after a deletion"
        try await withLab { lab in
            try await lab.claimCloud()
            let a = try await lab.open("A", fresh: true, syncOn: false)
            let kept = try await a.makeNotebook("Lab kept while iCloud was emptied \(Lab.tag())")
            let stayedAt = try await turnSyncOn(a, lab: lab, check: check)
            try #require(stayedAt > 0, "sync would not stay on in A in three tries, so there is nothing to delete")
            let before = try await lab.cloud.zones()
            print("SYNC LAB | \(check) | A synced (sync stayed on at try \(stayedAt)). In iCloud: \(before)")
            await a.stopSyncing()

            // Delete iCloud Data on "another device", while A is closed.
            let other = try await lab.open("Deleter", fresh: true, syncOn: false)
            try await other.sync.deleteCloudData()
            await other.stopSyncing()
            let deletedAt = Date()
            let emptied = try await lab.cloud.zones()
            print("SYNC LAB | \(check) | \(Lab.clock()) Delete iCloud Data done from another library. In iCloud: \(emptied)")

            // A is opened again, as at its next launch.
            print("SYNC LAB | \(check) | \(Lab.clock()) opening A again")
            await a.startSyncingAgain()
            var seconds = 0
            while a.sync.isEnabled, seconds < 120 {
                await a.sync.syncNow()
                await a.sync.refresh()
                if !a.sync.isEnabled { break }
                try await Task.sleep(for: .seconds(4))
                seconds = Int(Date().timeIntervalSince(deletedAt).rounded())
            }
            // A little longer, in case a send was on its way when sync turned off.
            try await Task.sleep(for: .seconds(10))
            let after = try await lab.cloud.zones()
            let told = a.sync.failure == .cloudDataDeleted
            let saved = try await a.store.syncIsEnabled()
            let outcome: String
            if !a.sync.isEnabled {
                outcome = "A turned its sync OFF. Reader told that iCloud's data was deleted: \(told). Saved switch: \(saved ? "ON" : "off")."
            } else if after.contains(where: { $0.records > 0 }) {
                outcome = "PUT BACK: A still has sync on and iCloud holds records again."
            } else {
                outcome = "SILENT: A still has sync on, was told nothing, and iCloud does not have its document."
            }
            print("SYNC LAB | \(check) | \(Lab.clock()) \(outcome) In iCloud: \(after). \(a.state)")
            #expect(try await a.store.item(kept.id) != nil, "A must keep its document whatever iCloud said")
            #expect(!a.sync.isEnabled, "A should stop syncing when it learns iCloud's data was deleted")
            #expect(told, "A's reader was not told why sync is off")
            #expect(!saved, "the library still has sync switched on: the next launch would start it again")
            #expect(!after.contains { $0.records > 0 }, "iCloud holds records again after Delete iCloud Data")
        }
    }

    /// The reader's next move after `test01`: turn sync on again, up to
    /// three times; the log says at which try it stayed on. Then B, a second
    /// fresh library, the same way, and A's document must reach it.
    @Test func test01b_syncTurnedOnAgainAfterTheDeletion() async throws {
        let check = "sync on again"
        try await withLab { lab in
            try await lab.claimCloud()
            let a = try await lab.open("A", syncOn: false)
            let document = try #require(try await a.store.items(in: .all).first, "library A has no document: run test01 first")
            let aStayedAt = try await turnSyncOn(a, lab: lab, check: check)
            let b = try await lab.open("B", fresh: true, syncOn: false)
            let bStayedAt = try await turnSyncOn(b, lab: lab, check: check)
            print("SYNC LAB | \(check) | A stayed on at try \(aStayedAt), B at try \(bStayedAt) (0 = not in three tries)")
            #expect(aStayedAt == 1, "A: the reader had to turn sync on more than once (stayed on at try \(aStayedAt); 0 = never)")
            #expect(bStayedAt == 1, "B: the reader had to turn sync on more than once (stayed on at try \(bStayedAt); 0 = never)")
            if aStayedAt > 0, bStayedAt > 0 {
                try await lab.wait(check, "A's document arrived in B") { try await b.whyMissing(document.id) }
            }
        }
    }

    /// How long after Delete iCloud Data does turning sync on stay on?
    ///
    /// On 2026-12-11 iCloud told a brand-new engine "the zone was deleted"
    /// when sync was turned on seconds after a deletion, and did not when
    /// the last deletion was 42 minutes old. For each wait in
    /// PAPERTACK_SYNC_LAB_WAITS (seconds; "2,20,60,180" if not given): a
    /// library turns sync on so that the zone exists; another chooses
    /// Delete iCloud Data; the wait; then a fresh, empty library turns sync
    /// on, up to three times. One RESULT line for each wait. It measures:
    /// the only thing it expects is what `turnSyncOnOnce` expects of a
    /// switch that went off (the reader told, the saved switch off).
    @Test func test01c_syncTurnedOnAtIntervalsAfterADeletion() async throws {
        let check = "sync on after a deletion"
        let asked = ProcessInfo.processInfo.environment["PAPERTACK_SYNC_LAB_WAITS"] ?? "2,20,60,180"
        let waits = asked.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        try await withLab { lab in
            try await lab.claimCloud()
            var results: [String] = []
            for wait in waits {
                // The zone must be there, so that deleting it is a real deletion.
                let maker = try await lab.open("W\(wait)-maker", fresh: true, syncOn: false)
                let made = try await turnSyncOn(maker, lab: lab, check: check)
                await lab.closeAll()
                guard made > 0 else {
                    results.append("\(wait) s: the zone could not be made to begin with (sync would not stay on in three tries)")
                    continue
                }

                // Settings → Delete iCloud Data, from another empty library.
                let deleter = try await lab.open("W\(wait)-deleter", fresh: true, syncOn: false)
                try await deleter.sync.deleteCloudData()
                let deletedAt = Date()
                await lab.closeAll()
                print("SYNC LAB | \(check) | \(Lab.clock()) Delete iCloud Data done (the zone was made at try \(made)); waiting \(wait) s")
                try await Task.sleep(for: .seconds(wait))

                let fresh = try await lab.open("W\(wait)-fresh", fresh: true, syncOn: false)
                let notebook = try await fresh.makeNotebook("Lab turned on \(wait) s after a deletion \(Lab.tag())")
                let itsName = CloudSchema.recordID(SyncRecordKey(.item, notebook.id.rawValue)).recordName
                var tries: [String] = []
                for attempt in 1...3 {
                    let after = Int(Date().timeIntervalSince(deletedAt).rounded())
                    let stayedOn = try await turnSyncOnOnce(fresh, lab: lab, check: check, attempt: attempt)
                    // Not only "stayed on": iCloud must hold this library's notebook.
                    var holds = false
                    if try await lab.cloud.allZoneNames().contains(CloudSchema.libraryZone.zoneName) {
                        holds = try await lab.cloud.recordNames(in: CloudSchema.libraryZone).contains(itsName)
                    }
                    tries.append("try \(attempt), \(after) s after the deletion: \(stayedOn ? "STAYED ON" : "turned itself OFF"), "
                                 + "iCloud \(holds ? "HOLDS" : "does NOT hold") its notebook")
                    #expect(stayedOn, "sync turned itself off \(after) s after an earlier deletion (try \(attempt))")
                    if stayedOn {
                        #expect(holds, "sync stayed on but iCloud does not hold the library's notebook")
                        break
                    }
                }
                await lab.closeAll()
                results.append("wait \(wait) s: " + tries.joined(separator: "; "))
            }
            for line in results { print("SYNC LAB | \(check) | RESULT \(line)") }
        }
    }

    /// CloudKit by itself, with no sync engine and none of the app's
    /// syncing code: is the deletion of the library zone reported to a
    /// fetch that starts from a saved position?
    ///
    /// On 2026-12-11 a lab library with a saved position was told nothing
    /// for five minutes after another lab library chose Delete iCloud
    /// Data, while a brand-new engine was told within a second. Both
    /// libraries are one Mac and one account. This asks the database
    /// itself: a position is taken while the zone exists; the zone is
    /// deleted with the app's own Delete iCloud Data; then the database's
    /// changes are asked for from that position, and from no position,
    /// at once and after 20 and 60 s. Zone names only.
    @Test func test22_whatCloudKitReportsToASavedPositionAfterADeletion() async throws {
        let check = "CloudKit and a saved position"
        try await withLab { lab in
            try await lab.claimCloud()
            let maker = try await lab.open("P-maker", fresh: true, syncOn: false)
            let made = try await turnSyncOn(maker, lab: lab, check: check)
            await lab.closeAll()
            let zones = try await lab.cloud.allZoneNames()
            try #require(zones.contains(CloudSchema.libraryZone.zoneName), "the zone could not be made (sync stayed on at try \(made))")

            let before = try await lab.cloud.databaseChanges(since: nil)
            print("SYNC LAB | \(check) | \(Lab.clock()) the zone exists. From no position: \(before.summary)")

            // First an ordinary change: a library on this Mac makes a folder
            // and sends it. Is it among the zone's changes since a position
            // taken just before?
            let zoneBefore = try await lab.cloud.zoneChanges(in: CloudSchema.libraryZone, since: nil)
            let writer = try await lab.open("P-maker", syncOn: false)
            let folder = try await writer.store.createFolder(named: "Lab probe folder \(Lab.tag())")
            writer.changed()
            try await lab.wait(check, "the folder was sent") { writer.hasNothingToSend ? nil : writer.state }
            await lab.closeAll()
            let folderName = CloudSchema.recordID(SyncRecordKey(.folder, folder.id.rawValue)).recordName
            let zoneFromSaved = try await lab.cloud.zoneChanges(in: CloudSchema.libraryZone, since: zoneBefore.token)
            let zoneFromNone = try await lab.cloud.zoneChanges(in: CloudSchema.libraryZone, since: nil)
            let databaseFromSaved = try await lab.cloud.databaseChanges(since: before.token)
            print("SYNC LAB | \(check) | RESULT a folder made and sent by a library on this Mac. Records changed since the saved zone position: "
                  + "\(zoneFromSaved.names.count), the folder among them: \(zoneFromSaved.names.contains(folderName)). From no position: "
                  + "\(zoneFromNone.names.count), the folder among them: \(zoneFromNone.names.contains(folderName)). "
                  + "The database since its saved position: \(databaseFromSaved.summary)")

            let deleter = try await lab.open("P-deleter", fresh: true, syncOn: false)
            try await deleter.sync.deleteCloudData()
            await lab.closeAll()
            let deletedAt = Date()
            print("SYNC LAB | \(check) | \(Lab.clock()) Delete iCloud Data done")

            for wait in [0, 20, 60] {
                let already = Date().timeIntervalSince(deletedAt)
                if Double(wait) > already { try await Task.sleep(for: .seconds(Double(wait) - already)) }
                let fromSaved = try await lab.cloud.databaseChanges(since: before.token)
                let fromNone = try await lab.cloud.databaseChanges(since: nil)
                let after = Int(Date().timeIntervalSince(deletedAt).rounded())
                print("SYNC LAB | \(check) | RESULT \(after) s after the deletion. From the saved position: \(fromSaved.summary). From no position: \(fromNone.summary)")
            }
        }
    }

    /// Apple's sync engine by itself, with none of the app's syncing code
    /// around it: is an engine that is made again from its saved state
    /// given what another engine on this Mac then sends?
    ///
    /// On 2026-12-11 the app's engine with a saved position was given
    /// neither a folder nor a deletion made by the other lab library, while
    /// CloudKit's own calls returned both from a saved position (`test22`).
    /// So the cause is in Apple's engine on one Mac, or in how the app
    /// restores and drives it. Three bare engines, each with a delegate of
    /// a few lines that only writes down what it is given:
    /// 1. Apple's defaults, the state handed back as it was given;
    /// 2. the app's choice of what to fetch (everything except the zone
    ///    for originals), the state as it was given;
    /// 3. the app's choice, and the state stored and read back as the app
    ///    stores it (JSON).
    /// Each reads once from no position, is made again from its state, a
    /// lab library sends a new folder, and the engine is asked to fetch.
    /// One RESULT line each. At the end the same is asked about a deletion.
    @Test func test23_isABareEngineWithASavedStateGivenAnotherEnginesChanges() async throws {
        let check = "a bare engine with a saved state"
        try await withLab { lab in
            try await lab.claimCloud()
            let maker = try await lab.open("E-maker", fresh: true, syncOn: false)
            _ = try await maker.makeNotebook("Lab for the bare engines \(Lab.tag())")
            let stayedAt = try await turnSyncOn(maker, lab: lab, check: check)
            try #require(stayedAt > 0, "sync would not stay on in the library that sends")
            try await lab.wait(check, "the sending library settled") { maker.hasNothingToSend ? nil : maker.state }

            let variants: [(name: String, appScope: Bool, throughJSON: Bool)] = [
                ("Apple's defaults", false, false),
                ("the app's fetch scope", true, false),
                ("the app's fetch scope and the state stored as the app stores it", true, true),
            ]
            var last: (engine: CKSyncEngine, listener: BareListener)?
            for variant in variants {
                // The first read, from no position.
                let first = BareListener(appScope: variant.appScope)
                let fresh = CKSyncEngine(CKSyncEngine.Configuration(database: lab.cloud.sameDatabase, stateSerialization: nil, delegate: first))
                try await fresh.fetchChanges()
                // The state arrives in an event of its own; a moment for it.
                for _ in 0..<20 where first.state == nil { try await Task.sleep(for: .milliseconds(250)) }
                let firstLook = first.summary
                await fresh.cancelOperations()
                var saved = try #require(first.state, "the bare engine gave no state to save (\(variant.name)): \(firstLook)")
                if variant.throughJSON {
                    saved = try JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: JSONEncoder().encode(saved))
                }

                // Made again from that state, as at the next launch.
                let again = BareListener(appScope: variant.appScope)
                let restored = CKSyncEngine(CKSyncEngine.Configuration(database: lab.cloud.sameDatabase, stateSerialization: saved, delegate: again))

                // The lab library makes a folder and sends it.
                let folder = try await maker.store.createFolder(named: "Lab folder for a bare engine \(Lab.tag())")
                maker.changed()
                try await lab.wait(check, "the folder was sent") { maker.hasNothingToSend ? nil : maker.state }
                let folderName = CloudSchema.recordID(SyncRecordKey(.folder, folder.id.rawValue)).recordName

                var given = false
                var seconds = 0
                let start = Date()
                while !given, seconds < 40 {
                    try await restored.fetchChanges()
                    given = again.recordNames.contains(folderName)
                    if !given { try await Task.sleep(for: .seconds(4)) }
                    seconds = Int(Date().timeIntervalSince(start).rounded())
                }
                print("SYNC LAB | \(check) | RESULT \(variant.name). First read from no position: \(firstLook). "
                      + "Made again from its saved state and asked to fetch for \(seconds) s: the folder another engine sent was "
                      + "\(given ? "GIVEN" : "NOT given"). What it was given: \(again.summary)")
                if let earlier = last { await earlier.engine.cancelOperations() }
                last = (restored, again)
            }

            // The same for a deletion, with the last engine (it has a saved position).
            if let (engine, listener) = last {
                await maker.stopSyncing()
                let deleter = try await lab.open("E-deleter", fresh: true, syncOn: false)
                try await deleter.sync.deleteCloudData()
                await deleter.stopSyncing()
                var told = false
                var seconds = 0
                let start = Date()
                while !told, seconds < 40 {
                    try await engine.fetchChanges()
                    told = listener.deletedZones.contains(CloudSchema.libraryZone.zoneName)
                    if !told { try await Task.sleep(for: .seconds(4)) }
                    seconds = Int(Date().timeIntervalSince(start).rounded())
                }
                print("SYNC LAB | \(check) | RESULT after Delete iCloud Data from another library, asked to fetch for \(seconds) s: "
                      + "the bare engine with a saved position was \(told ? "TOLD" : "NOT told") that the library zone was deleted. "
                      + "What it was given: \(listener.summary)")
                await engine.cancelOperations()
            }
        }
    }

    // MARK: Made in A, arrives in B

    @Test func test02_folder() async throws {
        try await withAAndB { lab, a, b in
            let name = "Lab folder \(Lab.tag())"
            let folder = try await a.store.createFolder(named: name)
            a.changed()
            try await lab.wait("folder", "arrived in B") {
                let names = try await b.store.folders().filter { $0.id == folder.id }.map(\.name)
                return names == [name] ? nil : "B has \(names.count) folder(s) with that id, rightly named: \(names == [name])"
            }
        }
    }

    @Test func test03_notebookWithAStroke() async throws {
        try await withAAndB { lab, a, b in
            let notebook = try await a.makeNotebook("Lab notebook \(Lab.tag())")
            let page = try #require(try await a.store.pages(of: notebook.id).first)
            let stroke = try await a.draw(on: page)
            try await lab.wait("notebook with a stroke", "arrived in B") {
                guard try await b.store.item(notebook.id) != nil else { return "B has no such notebook" }
                let pages = try await b.store.pages(of: notebook.id).map(\.id)
                guard pages == [page.id] else { return "B has \(pages.count) pages of it" }
                let marks = try await b.store.objects(on: page.id).map(\.id)
                return marks == [stroke.id] ? nil : "B has \(marks.count) marks on the page"
            }
            let arrived = try #require(try await b.store.item(notebook.id))
            // Compared before the expectation, so a failure prints no content.
            let asItWasMade = arrived.kind == .notebook && arrived.name == notebook.name
            #expect(asItWasMade, "the notebook arrived as another kind or under another name")
            // A stroke with its points, not a picture of one.
            let mark = try #require(try await b.store.objects(on: page.id).first)
            // Compared before the expectation, so a failure prints no content.
            let sameStroke = mark.payload == stroke.payload
            #expect(sameStroke, "the stroke arrived changed")
        }
    }

    @Test func test04_importedPDF() async throws {
        try await withAAndB { lab, a, b in
            let check = "imported PDF"
            let tag = Lab.tag()
            // The tag is in the text, so the file is new to iCloud on every run.
            let bytes = SyntheticDocuments.textPDF(pages: (1...3).map { "Sync lab \(tag), page \($0)" })
            let pdf = try await a.makePDF("Lab PDF \(tag)", bytes: bytes, pages: 3)
            let original = AssetFileStore.assetID(for: bytes)
            try await lab.wait(check, "arrived in B with its original downloaded") {
                guard try await b.store.item(pdf.id) != nil else { return "B has no such document" }
                let count = try await b.store.pages(of: pdf.id).count
                guard count == 3 else { return "B has \(count) of 3 pages" }
                return try await b.whyNotHere(original)
            }
            try await expectOriginal(original, equals: bytes, kind: .pdf, on: b)

            // The first original made the second zone.
            let zones = try await lab.cloud.zones()
            let originals = zones.first { $0.name == CloudSchema.originalsZone.zoneName }
            print("SYNC LAB | \(check) | in iCloud: \(zones)")
            #expect((originals?.records ?? 0) > 0, "no original in the zone \(CloudSchema.originalsZone.zoneName)")
        }
    }

    @Test func test05_fileItemThatIsNotAPDF() async throws {
        try await withAAndB { lab, a, b in
            let tag = Lab.tag()
            let filename = "lab-\(tag).txt"
            let bytes = Data("Sync lab plain text \(tag)\n".utf8)
            let asset = try a.store.assets.store(bytes, kind: .file, originalFilename: filename)
            let file = try await a.store.createFileItem(named: "Lab file \(tag)", asset: asset, uti: "public.plain-text",
                                                        originalFilename: filename)
            a.changed()
            try await lab.wait("file item", "arrived in B with its bytes downloaded") {
                guard try await b.store.filePayload(file.id) != nil else { return "B has no such file item" }
                return try await b.whyNotHere(asset.id)
            }
            let item = try #require(try await b.store.item(file.id))
            let payload = try #require(try await b.store.filePayload(file.id))
            // Compared before the expectation, so a failure prints no content.
            let sameFileItem = item.kind == .file && item.name == file.name
            #expect(sameFileItem, "the file arrived as another kind or under another name")
            // Compared before the expectation, so a failure prints no content.
            let sameFileDetails = payload.originalFilename == filename && payload.uti == "public.plain-text"
            #expect(sameFileDetails, "the file's own name or type arrived changed")
            try await expectOriginal(asset.id, equals: bytes, kind: .file, on: b)
        }
    }

    @Test func test06_savedSignature() async throws {
        try await withAAndB { lab, a, b in
            let signature = SavedSignature(name: "Lab signature \(Lab.tag())", strokes: [
                InkStroke(tool: .pen, color: .black, width: 2, points: [InkPoint(x: 0, y: 0), InkPoint(x: 1, y: 0.5)]),
            ])
            try await a.store.saveSignature(signature)
            a.changed()
            try await lab.wait("saved signature", "arrived in B") {
                let found = try await b.store.signatures().contains { $0.id == signature.id }
                return found ? nil : "B has no such signature"
            }
            let arrived = try #require(try await b.store.signatures().first { $0.id == signature.id })
            // Compared before the expectation, so a failure prints no content.
            let sameSignature = arrived.name == signature.name && arrived.kind == .signature
            #expect(sameSignature, "the signature arrived under another name or kind")
            // Compared before the expectation, so a failure prints no content.
            let sameSignatureStrokes = arrived.strokes == signature.strokes
            #expect(sameSignatureStrokes, "the signature's strokes arrived changed")
        }
    }

    @Test func test07_recordingInANotebook() async throws {
        try await withAAndB { lab, a, b in
            let tag = Lab.tag()
            let notebook = try await a.makeNotebook("Lab lecture \(tag)")
            // Synthetic sound. The tag on the end makes the bytes new to iCloud on every run.
            let audio = SyntheticDocuments.wavAudio(seconds: 1) + Data(tag.utf8)
            let recording = try await a.store.addRecording(audio, duration: 1, named: "Recording \(tag)", to: notebook.id)
            a.changed()
            try await lab.wait("recording", "arrived in B with its audio downloaded") {
                let found = try await b.store.recordings(of: notebook.id).contains { $0.id == recording.id }
                guard found else { return "B has no such recording" }
                return try await b.whyNotHere(recording.assetID)
            }
            let arrived = try #require(try await b.store.recordings(of: notebook.id).first { $0.id == recording.id })
            // Compared before the expectation, so a failure prints no content.
            let sameRecording = arrived.name == recording.name && arrived.duration == 1 && arrived.assetID == recording.assetID
            #expect(sameRecording, "the recording arrived changed")
            try await expectOriginal(recording.assetID, equals: audio, kind: .file, on: b)
        }
    }

    @Test func test08_webBookmark() async throws {
        try await withAAndB { lab, a, b in
            let tag = Lab.tag()
            let url = try #require(URL(string: "https://example.com/sync-lab/bookmark-\(tag)"))
            let bookmark = try #require(try await a.store.addWebBookmark(url, title: "Lab bookmark \(tag)"))
            a.changed()
            try await lab.wait("web bookmark", "arrived in B") {
                let found = try await b.store.webBookmarks().contains { $0.id == bookmark.id }
                return found ? nil : "B has no such bookmark"
            }
            let arrived = try #require(try await b.store.webBookmarks().first { $0.id == bookmark.id })
            // Compared before the expectation, so a failure prints no content.
            let sameBookmark = arrived.url == url && arrived.title == bookmark.title
            #expect(sameBookmark, "the bookmark arrived with another address or title")
        }
    }

    /// A web visit: one line of the browser's History.
    @Test func test09_pageOpenedInTheBrowser() async throws {
        try await withAAndB { lab, a, b in
            let tag = Lab.tag()
            let url = try #require(URL(string: "https://example.com/sync-lab/visit-\(tag)"))
            try await a.store.recordWebVisit(url, title: "Lab visit \(tag)")
            a.changed()
            let visit = try #require(try await a.store.webVisits().first { $0.url == url })
            try await lab.wait("page opened in the browser", "arrived in B's History") {
                let found = try await b.store.webVisits().contains { $0.id == visit.id }
                return found ? nil : "B's History has no such visit"
            }
            let arrived = try #require(try await b.store.webVisits().first { $0.id == visit.id })
            // Compared before the expectation, so a failure prints no content.
            let sameVisit = arrived.url == url && arrived.title == visit.title
            #expect(sameVisit, "the visit arrived with another address or title")
        }
    }

    // MARK: Changes

    /// A stroke added in B to a notebook made in A is seen in A.
    @Test func test10_editArrives() async throws {
        try await withAAndB { lab, a, b in
            let check = "edit"
            let notebook = try await a.makeNotebook("Lab edited \(Lab.tag())")
            let page = try #require(try await a.store.pages(of: notebook.id).first)
            let first = try await a.draw(on: page)
            try await lab.wait(check, "notebook made in A arrived in B") {
                let marks = try await b.store.objects(on: page.id).map(\.id)
                return marks == [first.id] ? nil : "B has \(marks.count) marks on the page"
            }
            let pageInB = try #require(try await b.store.page(page.id))
            let second = try await b.draw(on: pageInB, x: 200, color: RGBAColor(red: 1, green: 0, blue: 0))
            try await lab.wait(check, "stroke added in B arrived in A") {
                let marks = Set(try await a.store.objects(on: page.id).map(\.id))
                let wanted: Set<PageObjectID> = [first.id, second.id]
                return marks == wanted ? nil : "A has \(marks.count) marks on the page"
            }
            let inA = try await a.store.objects(on: page.id).first { $0.id == second.id }
            // Compared before the expectation, so a failure prints no content.
            let sameEdit = inA?.payload == second.payload
            #expect(sameEdit, "the edit did not arrive as it was made")
        }
    }

    @Test func test11_renameArrives() async throws {
        try await withAAndB { lab, a, b in
            let check = "rename"
            let tag = Lab.tag()
            let notebook = try await a.makeNotebook("Lab before rename \(tag)")
            try await lab.wait(check, "document made in A arrived in B") { try await b.whyMissing(notebook.id) }
            let renamed = try await a.store.rename(notebook.id, to: "Lab after rename \(tag)")
            a.changed()
            try await lab.wait(check, "new name arrived in B") {
                let name = try await b.store.item(notebook.id)?.name
                return name == renamed.name ? nil : "B calls it \(name ?? "nothing")"
            }
        }
    }

    /// Deleted in A: in Recently Deleted in B. Recovered in B: back in A.
    @Test func test12_recentlyDeletedThenRecovered() async throws {
        try await withAAndB { lab, a, b in
            let check = "recently deleted"
            let notebook = try await a.makeNotebook("Lab binned \(Lab.tag())")
            try await lab.wait(check, "document made in A arrived in B") { try await b.whyMissing(notebook.id) }

            try await a.store.moveToRecentlyDeleted([notebook.id])
            a.changed()
            try await lab.wait(check, "in Recently Deleted in B") { try await b.whyNotBinned(notebook.id) }

            try await b.store.restore([notebook.id])
            b.changed()
            try await lab.wait(check, "recovered in B, back in A") {
                guard let item = try await a.store.item(notebook.id) else { return "A has no such document" }
                return item.isDeleted ? "it is still in Recently Deleted in A" : nil
            }
            let pages = try await a.store.pages(of: notebook.id).count
            #expect(pages == 1, "it came back with \(pages) pages")
        }
    }

    /// What the code says should happen (SyncApply.swift, rule 3, and
    /// `syncApplyDeletion`, case `.item`): a deletion from another device
    /// erases a document here only if it is already in Recently Deleted here.
    /// So B is first allowed to see it in the bin; then deleting it for good
    /// in A removes it from B. Had B never seen it in the bin, it would have
    /// gone to B's Recently Deleted instead, whole and restorable
    /// (SyncScenarioTests, aDocumentDeletedForGoodElsewhereGoesToTheBinHereAndCanBeRestored).
    @Test func test13_deletedForGood() async throws {
        try await withAAndB { lab, a, b in
            let check = "deleted for good"
            let notebook = try await a.makeNotebook("Lab deleted for good \(Lab.tag())")
            try await lab.wait(check, "document made in A arrived in B") { try await b.whyMissing(notebook.id) }

            try await a.store.moveToRecentlyDeleted([notebook.id])
            a.changed()
            try await lab.wait(check, "in Recently Deleted in B") { try await b.whyNotBinned(notebook.id) }

            try await a.store.deletePermanently([notebook.id])
            a.changed()
            try await lab.wait(check, "gone from B") {
                guard let item = try await b.store.item(notebook.id) else { return nil }
                return item.isDeleted ? "B still has it in Recently Deleted" : "B still has it, live"
            }
            let leftInA = try await a.store.item(notebook.id)
            #expect(leftInA == nil)
        }
    }

    // MARK: The same thing changed on both sides

    /// Both rename one document differently while B is offline.
    ///
    /// The rule (SyncMerge.resolve, case `.folder, .item`): of two different
    /// names the one whose document has the later `modifiedAt` stands,
    /// everywhere. A name is one small fact, so the other name is not kept
    /// and no conflict is noted; that is the rule, not a loss this test
    /// should catch. B renames second here, so B's name should win. Both
    /// devices are this Mac, so the two clocks agree, which two real devices'
    /// clocks may not.
    @Test func test14_sameEditOnBothSidesWhileOneIsOffline() async throws {
        try await withAAndB { lab, a, b in
            let check = "same edit on both sides"
            let tag = Lab.tag()
            let notebook = try await a.makeNotebook("Lab two names \(tag)")
            try await lab.wait(check, "document made in A arrived in B") { try await b.whyMissing(notebook.id) }
            try await lab.wait(check, "both settled before the edits") { lab.whatIsWaiting() }

            await b.stopSyncing()
            let inA = try await a.store.rename(notebook.id, to: "Lab named in A \(tag)")
            a.changed()
            try await Task.sleep(for: .seconds(2))
            let inB = try await b.store.rename(notebook.id, to: "Lab named in B \(tag)")
            try await lab.wait(check, "A's name sent while B is offline") { a.hasNothingToSend ? nil : a.state }
            await b.startSyncingAgain()

            try await lab.wait(check, "both agree on one name") {
                let nameA = try await a.store.item(notebook.id)?.name
                let nameB = try await b.store.item(notebook.id)?.name
                if nameA == nameB, a.hasNothingToSend, b.hasNothingToSend { return nil }
                return "A calls it \(nameA.map(Lab.mark) ?? "nothing"), B calls it \(nameB.map(Lab.mark) ?? "nothing")"
            }
            let settled = try #require(try await a.store.item(notebook.id)).name
            let expected = inB.modifiedAt > inA.modifiedAt ? inB.name : inA.name
            let winner = settled == inB.name ? "B, the later rename," : settled == inA.name ? "A, the earlier rename," : "neither side"
            print("SYNC LAB | \(check) | \(winner) won: both now have the same name")
            #expect(settled == expected, "the later rename should stand (SyncMerge): expected \(Lab.mark(expected)), got \(Lab.mark(settled))")
            let noted = (a.sync.conflicts + b.sync.conflicts).filter { $0.itemID == notebook.id }
            #expect(noted.isEmpty, "a rename is settled by the later edit, with nothing to review")
        }
    }

    /// Both add different ink to one page while B is offline.
    ///
    /// The rule (SyncMerge.resolve, case `.object`): a mark clashes only when
    /// the same mark was changed on both sides. Two new strokes are two
    /// records, so both are kept on the one page and there is no conflict
    /// copy and nothing to review (SyncScenarioTests,
    /// independentStrokesOnTheSamePageBothSurvive). A copy is what
    /// test15b is for.
    @Test func test15_samePageChangedOnBothSides() async throws {
        try await withAAndB { lab, a, b in
            let check = "same page changed on both sides"
            let notebook = try await a.makeNotebook("Lab shared page \(Lab.tag())")
            let page = try #require(try await a.store.pages(of: notebook.id).first)
            try await lab.wait(check, "notebook made in A arrived in B") {
                try await b.store.page(page.id) == nil ? "B has no such page" : nil
            }
            try await lab.wait(check, "both settled before the edits") { lab.whatIsWaiting() }

            await b.stopSyncing()
            let fromA = try await a.draw(on: page, x: 10)
            let pageInB = try #require(try await b.store.page(page.id))
            let fromB = try await b.draw(on: pageInB, x: 300, color: RGBAColor(red: 1, green: 0, blue: 0))
            try await lab.wait(check, "A's ink sent while B is offline") { a.hasNothingToSend ? nil : a.state }
            await b.startSyncingAgain()

            let both: Set<PageObjectID> = [fromA.id, fromB.id]
            try await lab.wait(check, "both strokes on both sides") {
                let inA = Set(try await a.store.objects(on: page.id).map(\.id))
                let inB = Set(try await b.store.objects(on: page.id).map(\.id))
                if inA == inB, inA.isSuperset(of: both), a.hasNothingToSend, b.hasNothingToSend { return nil }
                return "A has \(inA.count) marks on the page, B has \(inB.count)"
            }
            let marks = try await a.store.objects(on: page.id).count
            let pages = try await a.store.pages(of: notebook.id).count
            let noted = (a.sync.conflicts + b.sync.conflicts).filter { $0.itemID == notebook.id }
            print("SYNC LAB | \(check) | \(marks) marks on \(pages) page, conflicts to review: \(noted.count)")
            #expect(marks == 2 && pages == 1, "both strokes on the one page, and no copy of either")
            #expect(noted.isEmpty, "different strokes do not clash (SyncMerge, case .object)")
        }
    }

    /// Not in the list asked for; added because test15 cannot produce a
    /// conflict copy. Here the SAME stroke is changed two ways while B is
    /// offline: A recolours it, B moves it.
    ///
    /// The rule (SyncMerge.resolve, case `.object`, and
    /// SyncApply.syncKeepConflictCopy): the version that reached iCloud first
    /// keeps the mark's place, and the device that came second keeps its own
    /// version beside it as a new mark and notes a conflict to review
    /// ("Review changes"). B comes second.
    @Test func test15b_sameStrokeChangedOnBothSides() async throws {
        try await withAAndB { lab, a, b in
            let check = "same stroke changed on both sides"
            let notebook = try await a.makeNotebook("Lab one stroke \(Lab.tag())")
            let page = try #require(try await a.store.pages(of: notebook.id).first)
            let stroke = try await a.draw(on: page)
            try await lab.wait(check, "notebook made in A arrived in B") {
                let marks = try await b.store.objects(on: page.id).map(\.id)
                return marks == [stroke.id] ? nil : "B has \(marks.count) marks on the page"
            }
            try await lab.wait(check, "both settled before the edits") { lab.whatIsWaiting() }

            await b.stopSyncing()
            var recoloured = stroke
            var moved = try #require(try await b.store.objects(on: page.id).first)
            guard case .ink(var inkA) = recoloured.payload, case .ink(var inkB) = moved.payload else {
                Issue.record("the mark is not ink")
                return
            }
            inkA.color = RGBAColor(red: 0, green: 0, blue: 1)
            recoloured.payload = .ink(inkA)
            try await a.store.saveObject(recoloured)
            a.changed()
            inkB.points = inkB.points.map { InkPoint(x: $0.x + 100, y: $0.y + 50) }
            moved.payload = .ink(inkB)
            try await b.store.saveObject(moved)
            try await lab.wait(check, "A's change sent while B is offline") { a.hasNothingToSend ? nil : a.state }
            await b.startSyncingAgain()

            let both: Set<PageObject.Payload> = [recoloured.payload, moved.payload]
            try await lab.wait(check, "both versions on both sides") {
                let inA = try await a.store.objects(on: page.id).map(\.payload)
                let inB = try await b.store.objects(on: page.id).map(\.payload)
                if Set(inA) == both, Set(inB) == both, a.hasNothingToSend, b.hasNothingToSend { return nil }
                return "A has \(inA.count) marks on the page, B has \(inB.count)"
            }
            let marks = try await b.store.objects(on: page.id)
            let noted = b.sync.conflicts.filter { $0.pageID == page.id }
            print("SYNC LAB | \(check) | \(marks.count) marks on the page, B notes \(noted.count) to review, B's status \(b.sync.status.rawValue)")
            #expect(marks.count == 2, "one mark for each version, no more")
            let keptAsVersion = marks.first { $0.id == stroke.id }?.payload == recoloured.payload
            #expect(keptAsVersion, "A's version keeps the mark's place")
            #expect(noted.count == 1 && noted.first?.kind == .objectVersion)
            // Looked at, keeping both, so a later launch does not start at "Review changes".
            for conflict in noted { await b.sync.resolveConflict(conflict.id, keepingCopy: true) }
        }
    }

    // MARK: Big, and from nothing

    @Test func test16_hundredPagePDF() async throws {
        try await withAAndB { lab, a, b in
            let check = "100-page PDF"
            let tag = Lab.tag()
            let bytes = SyntheticDocuments.textPDF(pages: (1...100).map { "Sync lab \(tag), page \($0) of 100" })
            let pdf = try await a.makePDF("Lab manual \(tag)", bytes: bytes, pages: 100)
            let original = AssetFileStore.assetID(for: bytes)
            print("SYNC LAB | \(check) | made in A: 100 pages, \(bytes.count) bytes")
            try await lab.wait(check, "arrived whole in B", timeout: 600) {
                let count = try await b.store.pages(of: pdf.id).count
                guard count == 100 else { return "B has \(count) of 100 pages" }
                return try await b.whyNotHere(original)
            }
            let pagesA = try await a.store.pages(of: pdf.id)
            let pagesB = try await b.store.pages(of: pdf.id)
            #expect(pagesB.map(\.id) == pagesA.map(\.id), "not the same pages in the same order")
            let allFromTheFile = pagesB.allSatisfy { $0.content.assetID == original }
            #expect(allFromTheFile)
            try await expectOriginal(original, equals: bytes, kind: .pdf, on: b)
            let problems = try await b.store.integrityCheck()
            #expect(problems.isEmpty, "B's library: \(problems)")
        }
    }

    /// A third library, C, made empty here: no documents and no saved place
    /// in iCloud's list of changes, as after the app's data is cleared. It
    /// must end with what A has, each thing once.
    @Test func test17_freshLibraryCatchesUp() async throws {
        try await withAAndB { lab, a, _ in
            let check = "fresh library"
            // Something of this test's own, so A is not empty right after a reset.
            let notebook = try await a.makeNotebook("Lab catch-up \(Lab.tag())")
            let page = try #require(try await a.store.pages(of: notebook.id).first)
            try await a.draw(on: page)
            try await lab.wait(check, "A has sent everything") { a.hasNothingToSend ? nil : a.state }

            let c = try await lab.open("C", fresh: true)
            try await lab.wait(check, "C holds what A holds", timeout: 600) {
                guard a.hasNothingToSend, c.hasEverything else { return "still moving" }
                let inA = try await a.inventory()
                let inC = try await c.inventory()
                if inA == inC { return nil }
                let onlyA = Array(Set(inA).subtracting(inC).sorted().prefix(3))
                let onlyC = Array(Set(inC).subtracting(inA).sorted().prefix(3))
                return "A has \(inA.count) lines, C has \(inC.count); only in A: \(onlyA); only in C: \(onlyC)"
            }
            // Each once: a document that came twice would be two documents with one name.
            let names = try await c.store.items(in: .all).map { "\($0.item.kind.rawValue) \($0.item.name)" }
            #expect(Set(names).count == names.count, "C holds something twice")
            // An empty library has nothing of its own to send or to disagree about.
            #expect(c.sync.conflicts.isEmpty)
            print("SYNC LAB | \(check) | C ended with \(names.count) documents, the same as A, each once")
        }
    }

    /// The pretend cloud covers it: SyncScenarioTests, aFullICloudKeepsEverythingQueuedAndSaysSo.
    /// A device that was away while iCloud's data was deleted and another,
    /// empty library was then synced.
    ///
    /// A and B share a document. B goes away. A chooses Delete iCloud Data.
    /// A fresh library, C, turns sync on: the zone exists again, empty. B
    /// comes back. From reading (CloudKitSyncBackend's two signals that
    /// iCloud's data was removed; SyncOutbox's rule that a confirmed record
    /// is not sent again unless edited), B might get neither signal now
    /// that the zone exists again, and go on saying "Up to date" for a
    /// document iCloud no longer has. Three things can happen, and the log
    /// says which: B is told and its sync turns off (as designed); B sends
    /// the document again; or B stays silent, which fails the test.
    @Test func test19_awayWhileICloudDataWasDeletedAndMadeAgain() async throws {
        try await withAAndB { lab, a, b in
            let check = "away while iCloud data was deleted"
            let tag = Lab.tag()
            let kept = try await a.makeNotebook("Lab kept through a delete \(tag)")
            try await lab.wait(check, "document made in A arrived in B") { try await b.whyMissing(kept.id) }
            try await lab.wait(check, "both settled") { lab.whatIsWaiting() }

            // B goes away. A deletes iCloud's data, which turns sync off in A.
            await b.stopSyncing()
            try await a.sync.deleteCloudData()
            await a.stopSyncing()

            // A fresh, empty library turns sync on: the zone is there again with nothing in it.
            let c = try await lab.open("C", fresh: true)
            try await lab.wait(check, "the fresh library settled on an empty iCloud") { c.hasNothingToSend ? nil : c.state }
            #expect(try await c.store.item(kept.id) == nil, "the fresh library must not have the document yet")

            // B comes back. Two minutes to notice, to send, or to do neither.
            await b.startSyncingAgain()
            var outcome = "nothing happened in two minutes"
            let deadline = Date().addingTimeInterval(120)
            while Date() < deadline {
                await b.sync.syncNow()
                await c.sync.syncNow()
                await b.sync.refresh()
                await c.sync.refresh()
                if !b.sync.isEnabled {
                    outcome = "B was told iCloud's data was removed: sync is off in B (\(b.state))"
                    break
                }
                if try await c.store.item(kept.id) != nil {
                    outcome = "B sent its document again: it reached the fresh library"
                    break
                }
                try await Task.sleep(for: .seconds(4))
            }
            #expect(try await b.store.item(kept.id) != nil, "the document must still be on B whatever happened")
            let reached = try await c.store.item(kept.id) != nil
            let stranded = b.sync.isEnabled && !reached
            if stranded {
                outcome = "STRANDED: B has sync on and says \(b.sync.status.rawValue), and iCloud does not have its document (\(b.state))"
            }
            print("SYNC LAB | \(check) | \(outcome)")
            #expect(!stranded, "B believes its document is in iCloud and it is not")
        }
    }

    /// Delete iCloud Data on one device while another has edits waiting.
    ///
    /// One library is enough, and one Mac can judge it, because what
    /// matters is the answer to a save and not something read from a saved
    /// position. B syncs a document and settles. B goes away, makes a
    /// notebook and renames the document: both wait in its outbox. Another
    /// library chooses Delete iCloud Data, and nobody turns sync on again.
    /// B comes back and sends. Wanted (PM, 2026-12-11): iCloud stays empty
    /// until the reader turns sync on again; B stops syncing, keeps
    /// everything and says so. Before the fix B made the zone again and
    /// put its waiting changes back.
    @Test func test20_unsentEditsAfterICloudDataWasDeletedElsewhere() async throws {
        try await withLab { lab in
            let check = "unsent edits after Delete iCloud Data elsewhere"
            try await lab.claimCloud()
            let tag = Lab.tag()
            let b = try await lab.open("B", fresh: true, syncOn: false)
            let shared = try await b.makeNotebook("Lab synced before the delete \(tag)")
            let stayedAt = try await turnSyncOn(b, lab: lab, check: check)
            try #require(stayedAt > 0, "sync would not stay on in B in three tries")
            let before = try await lab.cloud.zones()
            print("SYNC LAB | \(check) | B synced (sync stayed on at try \(stayedAt)). In iCloud: \(before)")

            // B goes away and works there: a new notebook and a rename wait in its outbox.
            await b.stopSyncing()
            let waiting = try await b.makeNotebook("Lab made offline in B \(tag)")
            _ = try await b.store.rename(shared.id, to: "Lab renamed offline in B \(tag)")
            // And a document with a file of its own: the file must not go up either.
            let file = SyntheticDocuments.textPDF(pages: ["Sync lab \(tag), made offline"])
            let imported = try await b.makePDF("Lab PDF made offline in B \(tag)", bytes: file, pages: 1)

            // Delete iCloud Data on "another device". Nobody turns sync on again.
            let other = try await lab.open("Deleter", fresh: true, syncOn: false)
            try await other.sync.deleteCloudData()
            await other.stopSyncing()
            let emptied = try await lab.cloud.zones()
            print("SYNC LAB | \(check) | \(Lab.clock()) Delete iCloud Data done from another library. In iCloud: \(emptied)")
            #expect(emptied.isEmpty, "iCloud should hold nothing after Delete iCloud Data: \(emptied)")

            // B comes back with its edits waiting. Two minutes to see what it does.
            print("SYNC LAB | \(check) | \(Lab.clock()) opening B again with two changes waiting")
            await b.startSyncingAgain()
            var holding: [CloudLook.Zone] = []
            let deadline = Date().addingTimeInterval(120)
            while Date() < deadline {
                await b.sync.syncNow()
                await b.sync.refresh()
                holding = try await lab.cloud.zones()
                if !holding.isEmpty || !b.sync.isEnabled { break }
                try await Task.sleep(for: .seconds(4))
            }
            // A little longer, in case a send was already on its way when sync turned off.
            try await Task.sleep(for: .seconds(10))
            holding = try await lab.cloud.zones()

            let told = b.sync.failure == .cloudDataDeleted
            let saved = try await b.store.syncIsEnabled()
            let outcome: String
            if !holding.isEmpty {
                outcome = "PUT BACK: iCloud holds \(holding) again after Delete iCloud Data. B's sync is \(b.sync.isEnabled ? "ON" : "off")."
            } else if !b.sync.isEnabled {
                outcome = "B turned its sync OFF and iCloud is still empty. Reader told that iCloud's data was deleted: \(told). Saved switch: \(saved ? "ON" : "off")."
            } else {
                outcome = "iCloud is empty and B still has sync on, its edits waiting."
            }
            print("SYNC LAB | \(check) | \(Lab.clock()) \(outcome) \(b.state)")
            #expect(try await b.store.item(waiting.id) != nil, "B must keep the notebook it made offline")
            #expect(try await b.store.item(imported.id) != nil, "B must keep the document it imported offline")
            #expect(try await b.store.item(shared.id) != nil, "B must keep the document it had synced")
            #expect(holding.isEmpty, "a device with edits waiting made a zone again after Delete iCloud Data: \(holding)")
            #expect(!b.sync.isEnabled, "B should stop syncing and say iCloud's data was removed")
            #expect(told, "B's reader was not told why sync is off")
            #expect(!saved, "the library still has sync switched on")
        }
    }

    /// Sync is turned off on a device that has synced; iCloud's data is
    /// deleted from another; the reader turns sync on again. That deletion
    /// came before they turned it on, so sync stays on at the first try and
    /// the library goes up again. One Mac can judge this: the device asks
    /// iCloud directly whether its zone is still there.
    @Test func test24_turnedOffAndOnAgainAfterADeletionElsewhere() async throws {
        try await withLab { lab in
            let check = "off, deleted elsewhere, on again"
            try await lab.claimCloud()
            let b = try await lab.open("B", fresh: true, syncOn: false)
            let notebook = try await b.makeNotebook("Lab synced, then sync turned off \(Lab.tag())")
            let itsName = CloudSchema.recordID(SyncRecordKey(.item, notebook.id.rawValue)).recordName
            let stayedAt = try await turnSyncOn(b, lab: lab, check: check)
            try #require(stayedAt > 0, "sync would not stay on in B in three tries")

            // The switch in Settings, off. Nothing is deleted anywhere by that.
            try await b.sync.setEnabled(false)
            let other = try await lab.open("Deleter", fresh: true, syncOn: false)
            try await other.sync.deleteCloudData()
            await other.stopSyncing()
            let emptied = try await lab.cloud.zones()
            print("SYNC LAB | \(check) | \(Lab.clock()) sync off in B, then Delete iCloud Data from another library. In iCloud: \(emptied)")

            // The switch in Settings, on again.
            let stayedOn = try await turnSyncOnOnce(b, lab: lab, check: check, attempt: 1)
            var holds = false
            if try await lab.cloud.allZoneNames().contains(CloudSchema.libraryZone.zoneName) {
                holds = try await lab.cloud.recordNames(in: CloudSchema.libraryZone).contains(itsName)
            }
            print("SYNC LAB | \(check) | \(Lab.clock()) turned on again: sync \(stayedOn ? "STAYED ON" : "turned itself OFF"); "
                  + "iCloud \(holds ? "HOLDS" : "does NOT hold") its notebook. \(b.state)")
            #expect(stayedOn, "sync turned itself off at the first try")
            #expect(holds, "sync is on and iCloud does not hold the library's notebook")
            #expect(try await b.store.item(notebook.id) != nil, "B must keep its notebook")
        }
    }

    /// iCloud sync is Pro (2026-12-12). Pro ends: sync pauses, edits and a
    /// deletion wait, iCloud is not touched. Pro back: they go up. One Mac can
    /// judge it, by looking at iCloud directly before and after.
    @Test func test25_pausedWhileProHasEndedThenResumed() async throws {
        try await withLab { lab in
            let check = "paused, then resumed"
            try await lab.claimCloud()
            let a = try await lab.open("A", fresh: true, syncOn: false)
            let kept = try await a.makeNotebook("Lab kept \(Lab.tag())")
            let doomed = try await a.makeNotebook("Lab deleted while paused \(Lab.tag())")
            let stayedAt = try await turnSyncOn(a, lab: lab, check: check)
            try #require(stayedAt > 0, "sync would not stay on in A")
            let before = Set(try await lab.cloud.recordNames(in: CloudSchema.libraryZone))
            let doomedName = CloudSchema.recordID(SyncRecordKey(.item, doomed.id.rawValue)).recordName
            try #require(before.contains(doomedName), "the notebook to delete never reached iCloud")

            await a.sync.setEntitlement(.notEntitled(.proEnded))
            print("SYNC LAB | \(check) | \(Lab.clock()) paused: status \(a.sync.status.rawValue), switch \(a.sync.isEnabled ? "on" : "off")")
            let written = try await a.makeNotebook("Lab written while paused \(Lab.tag())")
            _ = try await a.store.rename(kept.id, to: "Lab renamed while paused \(Lab.tag())")
            try await a.store.moveToRecentlyDeleted([doomed.id])
            _ = try await a.store.deletePermanently([doomed.id])
            a.changed()
            for _ in 0..<5 {
                await a.sync.syncNow()
                try await Task.sleep(for: .seconds(3))
            }
            let whilePaused = Set(try await lab.cloud.recordNames(in: CloudSchema.libraryZone))
            await a.sync.refresh()
            print("SYNC LAB | \(check) | \(Lab.clock()) after 15 s paused: iCloud \(whilePaused == before ? "UNCHANGED" : "CHANGED") (\(whilePaused.count) records); waiting here \(a.sync.counts.pendingChanges)")
            #expect(whilePaused == before, "iCloud changed while sync was paused")
            #expect(a.sync.status == .paused && a.sync.isEnabled)

            await a.sync.setEntitlement(.entitled)
            try await lab.wait(check, "A resumed and sent what waited") { a.hasNothingToSend && a.sync.status == .upToDate ? nil : a.state }
            let after = Set(try await lab.cloud.recordNames(in: CloudSchema.libraryZone))
            let writtenName = CloudSchema.recordID(SyncRecordKey(.item, written.id.rawValue)).recordName
            print("SYNC LAB | \(check) | \(Lab.clock()) resumed: the new notebook \(after.contains(writtenName) ? "IS" : "is NOT") in iCloud; the deleted one \(after.contains(doomedName) ? "is STILL" : "is no longer") there")
            #expect(after.contains(writtenName))
            #expect(!after.contains(doomedName), "the deletion made while paused did not go up")
        }
    }

    /// The recovery route: a paused library brings home, once, what another
    /// library put in iCloud after it last read, files included, and sends
    /// nothing. Judgeable on one Mac: it reads with direct questions.
    @Test func test26_downloadFromICloudWhilePaused() async throws {
        try await withLab { lab in
            let check = "Download from iCloud"
            try await lab.claimCloud()
            let a = try await lab.open("A", fresh: true, syncOn: false)
            _ = try await a.makeNotebook("Lab first \(Lab.tag())")
            try #require(try await turnSyncOn(a, lab: lab, check: check) > 0, "sync would not stay on in A")
            let b = try await lab.open("B", fresh: true, syncOn: false)
            try #require(try await turnSyncOn(b, lab: lab, check: check) > 0, "sync would not stay on in B")
            await b.sync.setEntitlement(.notEntitled(.proEnded))
            let waiting = try await b.makeNotebook("Lab written in B while paused \(Lab.tag())")

            let tag = Lab.tag()
            let bytes = SyntheticDocuments.textPDF(pages: ["Sync lab \(tag), made in A after B paused"])
            let later = try await a.makePDF("Lab made in A after B paused \(tag)", bytes: bytes, pages: 1)
            try await lab.wait(check, "A sent its PDF") { a.hasEverything ? nil : a.state }
            let before = Set(try await lab.cloud.recordNames(in: CloudSchema.libraryZone))

            let report = try await b.sync.downloadEverythingFromICloud()
            let after = Set(try await lab.cloud.recordNames(in: CloudSchema.libraryZone))
            let has = try await b.store.item(later.id) != nil
            let fileHere = try await b.whyNotHere(AssetFileStore.assetID(for: bytes)) == nil
            print("SYNC LAB | \(check) | \(Lab.clock()) records \(report.records), files \(report.files) (failed \(report.filesFailed)); A's PDF in B: \(has), its file here: \(fileHere); iCloud \(after == before ? "UNCHANGED" : "CHANGED"); B \(b.sync.status.rawValue)")
            #expect(has && fileHere)
            #expect(after == before, "Download from iCloud sent something")
            #expect(try await b.store.item(waiting.id) != nil)
            #expect(b.sync.status == .paused)
        }
    }

    // MARK: The schema, before it is deployed to Production

    /// Makes Development's schema hold every record type and every field the
    /// app saves, each of the kind and with the encryption the app writes
    /// (`CloudSchemaSeed`), before the schema is deployed to Production,
    /// where no save ever makes one. One record of each type (two of a mark
    /// and of a signature, one with text past the size limit) goes into a
    /// throwaway zone, `PaperTackSchemaSeed`, which is then deleted: types
    /// and fields stay in the schema after their records go.
    ///
    /// PaperTack's own two zones are not written to. A library syncing in
    /// Development fetches the seed's zone and skips its records and its
    /// deletion (`CloudSchema.key` is nil outside the library zone). A
    /// refusal means Development already holds a field of another kind:
    /// stop and look before any deploy.
    ///
    /// Run only on the owner's word (PM, 2026-12-12): after Reset Environment
    /// in CloudKit Console, with sync off on every device.
    @Test func test27_schemaSeed() async throws {
        let lab = try Lab()
        let check = "schema seed"
        let zone = CKRecordZone.ID(zoneName: "PaperTackSchemaSeed", ownerName: CKCurrentUserDefaultName)
        let before = try await lab.cloud.allZoneNames()
        print("SYNC LAB | \(check) | \(Lab.clock()) zones before: \(before)")
        let (answers, gone) = try await lab.cloud.saveSchemaSeed(in: zone)
        for answer in answers { print("SYNC LAB | \(check) | \(answer)") }
        let after = try await lab.cloud.allZoneNames()
        print("SYNC LAB | \(check) | \(Lab.clock()) the seed's zone \(gone ? "GONE" : "STILL THERE"); zones after: \(after)")
        #expect(!answers.isEmpty && answers.allSatisfy { $0.hasSuffix(": saved") }, "not every record was saved: see the lines above")
        #expect(gone, "the seed's zone was not deleted")
        #expect(after == before.filter { $0 != zone.zoneName }, "the zones are not as they were")
    }

    @Test(.disabled("A full iCloud cannot be provoked safely on the owner's account."))
    func test18_quota() {}

    // MARK: Helpers

    /// Opens the lab, runs the check, and always stops the devices again, so
    /// the next launch can open their libraries.
    private func withLab(_ body: @MainActor (Lab) async throws -> Void) async throws {
        let lab = try Lab()
        do {
            try await body(lab)
        } catch {
            await lab.closeAll()
            throw error
        }
        await lab.lookForStrangers(Test.current?.name ?? "check", "end of the check", always: true)
        await lab.closeAll()
    }

    /// The switch in Settings, until sync stays on or `tries` are used up.
    /// The try at which it stayed on; 0 if it never did.
    private func turnSyncOn(_ device: LabDevice, lab: Lab, check: String, tries: Int = 3) async throws -> Int {
        for attempt in 1...tries {
            if try await turnSyncOnOnce(device, lab: lab, check: check, attempt: attempt) { return attempt }
        }
        return 0
    }

    /// The switch in Settings, once. True when sync stayed on and the device
    /// settled. False when it turned itself off again because iCloud said
    /// its data had been deleted: then the reader must have been told and
    /// the saved switch must be off. The log says what iCloud holds.
    private func turnSyncOnOnce(_ device: LabDevice, lab: Lab, check: String, attempt: Int) async throws -> Bool {
        try await device.turnSyncOnIfOff()
        try await lab.wait(check, "\(device.name), try \(attempt): up to date, or sync off again") {
            let settled = !device.sync.isEnabled || (device.sync.status == .upToDate && device.hasNothingToSend)
            return settled ? nil : device.state
        }
        let zones = try await lab.cloud.zones()
        if device.sync.isEnabled {
            print("SYNC LAB | \(check) | \(device.name), try \(attempt): sync STAYED ON and is up to date. In iCloud: \(zones)")
            return true
        }
        let saved = try await device.store.syncIsEnabled()
        let told = device.sync.failure == .cloudDataDeleted
        print("SYNC LAB | \(check) | \(device.name), try \(attempt): sync turned itself OFF. "
              + "Reader told that iCloud's data was deleted: \(told). Saved switch: \(saved ? "ON" : "off"). "
              + "In iCloud: \(zones). \(device.state)")
        #expect(told, "sync went off without the reader being told why: \(device.state)")
        #expect(!saved, "the library still has sync switched on: the next launch would start it again")
        return false
    }

    /// The usual start: A and B open, sync on in both.
    private func withAAndB(_ body: @MainActor (Lab, LabDevice, LabDevice) async throws -> Void) async throws {
        try await withLab { lab in
            let a = try await lab.open("A")
            let b = try await lab.open("B")
            try await body(lab, a, b)
        }
    }

    /// The bytes are on the device and are the ones that were made: read
    /// back, compared, and hashed again.
    private func expectOriginal(_ id: AssetID, equals bytes: Data, kind: AssetKind, on device: LabDevice,
                                sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let (data, storedKind) = try await device.store.assetData(id)
        #expect(data == bytes, "\(device.name) has other bytes: \(data.count) against \(bytes.count)", sourceLocation: sourceLocation)
        #expect(AssetFileStore.assetID(for: data) == id, sourceLocation: sourceLocation)
        #expect(storedKind == kind, sourceLocation: sourceLocation)
        try device.store.assets.verify(id, kind: storedKind)
    }

    /// Deletes the lab's libraries on this Mac and PaperTack's data in iCloud
    /// (Development) for the signed-in account, with the app's own "Delete
    /// iCloud Data", then asks iCloud itself whether the two zones are gone.
    private func resetEverything(_ check: String) async throws {
        let lab = try Lab()
        // UNSURE: a development signature may not state the environment; iCloud then uses Development.
        print("SYNC LAB | \(check) | iCloud environment in the app's signature: \(LabGate.cloudEnvironment ?? "not stated")")
        try await lab.claimCloud()
        // Before anything is deleted, here or in iCloud.
        try await lab.stopIfSomethingIsNotTheLabs(check)
        for name in ["A", "B", "C", "Reset"] {
            try? FileManager.default.removeItem(at: Lab.root.appendingPathComponent(name, isDirectory: true))
        }
        try await deleteICloudDataFromAnEmptyLibrary(lab, check)

        // UNSURE: how soon iCloud stops listing a zone that was just deleted; asked for up to a minute.
        var left: [CloudLook.Zone] = []
        for _ in 0..<30 {
            left = try await lab.cloud.zones()
            if left.isEmpty { break }
            try await Task.sleep(for: .seconds(2))
        }
        let holding = left.filter { $0.records > 0 }
        guard holding.isEmpty else {
            // The marker stays, so the reset can be run again.
            throw LabFailure("SYNC LAB | \(check) | iCloud zones NOT gone: \(holding)")
        }
        if left.isEmpty {
            print("SYNC LAB | \(check) | iCloud zones GONE: \(CloudSchema.libraryZone.zoneName) and \(CloudSchema.originalsZone.zoneName)")
        } else {
            print("SYNC LAB | \(check) | iCloud zones still listed but EMPTY: \(left)")
        }
        // Delete iCloud Data does not remove the sync engine's subscription; said here so "clean" is not overstated.
        if let subscriptions = try? await lab.cloud.subscriptionCount() {
            print("SYNC LAB | \(check) | database subscriptions left in iCloud: \(subscriptions)")
        }
        // The Reset library was let go of when its function returned; a moment for its files to close.
        try? await Task.sleep(for: .milliseconds(300))
        try? FileManager.default.removeItem(at: Lab.root)
        print("SYNC LAB | \(check) | lab libraries deleted from this Mac")
    }

    /// Settings → Delete iCloud Data (CloudSyncController.deleteCloudData),
    /// from an empty library. A function of its own, so that the library is
    /// let go of before the lab's folder is deleted under it.
    private func deleteICloudDataFromAnEmptyLibrary(_ lab: Lab, _ check: String) async throws {
        let empty = try await lab.open("Reset", fresh: true, syncOn: false)
        do {
            try await empty.sync.deleteCloudData()
        } catch {
            await lab.closeAll()
            throw LabFailure("SYNC LAB | \(check) | Delete iCloud Data failed: \(error)")
        }
        await lab.closeAll()
    }
}

/// The smallest delegate a sync engine can have: it sends nothing and writes
/// down what it is given, by name only (record names, zone names, the kinds
/// of event). For `test23`.
final class BareListener: CKSyncEngineDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let appScope: Bool
    private var savedState: CKSyncEngine.State.Serialization?
    private var names: [String] = []
    private var changed: [String] = []
    private var deleted: [String] = []
    private var kinds: [String: Int] = [:]

    /// `appScope`: fetch everything except the zone for originals, as the
    /// app does (CloudKitSyncBackend.nextFetchChangesOptions); otherwise
    /// Apple's default.
    init(appScope: Bool) { self.appScope = appScope }

    var state: CKSyncEngine.State.Serialization? { lock.withLock { savedState } }
    var recordNames: [String] { lock.withLock { names } }
    var deletedZones: [String] { lock.withLock { deleted } }
    var summary: String {
        lock.withLock {
            let events = kinds.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", ")
            return "\(names.count) record(s); zones changed \(changed.isEmpty ? "none" : changed.joined(separator: ", ")); "
                + "zones deleted \(deleted.isEmpty ? "none" : deleted.joined(separator: ", ")); events: \(events.isEmpty ? "none" : events)"
        }
    }

    private func note(_ kind: String) { lock.withLock { kinds[kind, default: 0] += 1 } }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            lock.withLock { savedState = update.stateSerialization }
            note("stateUpdate")
        case .fetchedDatabaseChanges(let changes):
            lock.withLock {
                changed += changes.modifications.map { $0.zoneID.zoneName }
                deleted += changes.deletions.map { $0.zoneID.zoneName }
            }
            note("fetchedDatabaseChanges")
        case .fetchedRecordZoneChanges(let changes):
            lock.withLock { names += changes.modifications.map { $0.record.recordID.recordName } }
            note("fetchedRecordZoneChanges")
        case .willFetchChanges: note("willFetchChanges")
        case .didFetchChanges: note("didFetchChanges")
        case .willFetchRecordZoneChanges: note("willFetchRecordZoneChanges")
        case .didFetchRecordZoneChanges(let done): note(done.error == nil ? "didFetchRecordZoneChanges" : "didFetchRecordZoneChanges with an error")
        case .accountChange: note("accountChange")
        default: note("other")
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext,
                                   syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        nil
    }

    func nextFetchChangesOptions(_ context: CKSyncEngine.FetchChangesContext,
                                 syncEngine: CKSyncEngine) async -> CKSyncEngine.FetchChangesOptions {
        var options = context.options
        if appScope, case .all = options.scope { options.scope = .allExcluding([CloudSchema.originalsZone]) }
        return options
    }
}

/// When the lab may run at all.
enum LabGate {
    /// Off unless asked for, so a routine test run never reaches iCloud.
    static var isRequested: Bool { ProcessInfo.processInfo.environment["PAPERTACK_REAL_ICLOUD"] == "1" }

    /// The host app is signed with the iCloud entitlement for its container.
    static var isSignedForICloud: Bool { CloudSyncConfiguration.fromBundle() != nil }

    /// "Development" or "Production" as the app's signature states it, or nil
    /// when it does not say.
    static var cloudEnvironment: String? {
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        return SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-environment" as CFString, nil) as? String
    }

    /// Two sync engines on one database are for Development only.
    static var isNotProduction: Bool { cloudEnvironment?.lowercased() != "production" }
}

/// A failure with its whole story in one line, as printed in the log.
struct LabFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Looks straight at iCloud, past the app's code, to see what is there.
struct CloudLook: Sendable {
    struct Zone: Sendable, CustomStringConvertible {
        let name: String
        let records: Int
        var description: String { "\(name) with \(records) record\(records == 1 ? "" : "s")" }
    }

    private let database: CKDatabase

    /// The database the backend opens (CloudKitSyncBackend.init).
    init(_ configuration: CloudSyncConfiguration) {
        database = CKContainer(identifier: configuration.containerIdentifier).privateCloudDatabase
    }

    /// The same database, for a sync engine the lab makes itself (`test23`).
    var sameDatabase: CKDatabase { database }

    /// Which of PaperTack's two zones exist now, and how many records each holds.
    func zones() async throws -> [Zone] {
        // UNSURE: whether the owner part of a zone's id comes back spelled as
        // CloudSchema spells it, so zones are matched by name.
        let existing = Set(try await database.allRecordZones().map(\.zoneID.zoneName))
        var found: [Zone] = []
        for zone in [CloudSchema.libraryZone, CloudSchema.originalsZone] where existing.contains(zone.zoneName) {
            found.append(Zone(name: zone.zoneName, records: try await recordCount(in: zone)))
        }
        return found
    }

    /// Counted without asking for any field, so no original is downloaded.
    private func recordCount(in zone: CKRecordZone.ID) async throws -> Int {
        var count = 0
        var token: CKServerChangeToken?
        while true {
            let page = try await database.recordZoneChanges(inZoneWith: zone, since: token, desiredKeys: [])
            count += page.modificationResultsByID.count
            token = page.changeToken
            if !page.moreComing { return count }
        }
    }

    func subscriptionCount() async throws -> Int {
        try await database.allSubscriptions().count
    }

    /// Every zone's name in the private database.
    func allZoneNames() async throws -> [String] {
        try await database.allRecordZones().map(\.zoneID.zoneName).sorted()
    }

    /// What the database says changed since a position (nil: from the
    /// start): the names of the zones changed and of the zones deleted, and
    /// the new position. Zone names only.
    struct DatabaseLook: Sendable {
        let changed: [String]
        let deleted: [String]
        let token: CKServerChangeToken
        var summary: String {
            "changed \(changed.isEmpty ? "none" : changed.joined(separator: ", ")); deleted \(deleted.isEmpty ? "none" : deleted.joined(separator: ", "))"
        }
    }

    /// The names of the records a zone says changed since a position (nil:
    /// from the start), and the new position. No field is asked for.
    func zoneChanges(in zone: CKRecordZone.ID, since position: CKServerChangeToken?) async throws -> (names: [String], token: CKServerChangeToken) {
        var names: [String] = []
        var token = position
        while true {
            let page = try await database.recordZoneChanges(inZoneWith: zone, since: token, desiredKeys: [])
            names += page.modificationResultsByID.keys.map(\.recordName)
            token = page.changeToken
            if !page.moreComing { return (names, page.changeToken) }
        }
    }

    func databaseChanges(since position: CKServerChangeToken?) async throws -> DatabaseLook {
        var changed: [String] = []
        var deleted: [String] = []
        var token = position
        while true {
            let page = try await database.databaseChanges(since: token)
            changed += page.modifications.map { $0.zoneID.zoneName }
            deleted += page.deletions.map { "\($0.zoneID.zoneName) (owner \($0.zoneID.ownerName == CKCurrentUserDefaultName ? "default" : "named"), reason \($0.reason))" }
            token = page.changeToken
            if !page.moreComing {
                return DatabaseLook(changed: changed.sorted(), deleted: deleted.sorted(), token: page.changeToken)
            }
        }
    }

    /// The names of a zone's records (their ids), with no field asked for.
    func recordNames(in zone: CKRecordZone.ID) async throws -> [String] {
        var names: [String] = []
        var token: CKServerChangeToken?
        while true {
            let page = try await database.recordZoneChanges(inZoneWith: zone, since: token, desiredKeys: [])
            names += page.modificationResultsByID.keys.map(\.recordName)
            token = page.changeToken
            if !page.moreComing { return names }
        }
    }

    /// How many records of each type a zone holds: the type's name only,
    /// with no field asked for.
    func recordTypes(in zone: CKRecordZone.ID) async throws -> [String: Int] {
        var counts: [String: Int] = [:]
        var token: CKServerChangeToken?
        while true {
            let page = try await database.recordZoneChanges(inZoneWith: zone, since: token, desiredKeys: [])
            for (_, result) in page.modificationResultsByID {
                if case .success(let modification) = result { counts[modification.record.recordType, default: 0] += 1 }
            }
            token = page.changeToken
            if !page.moreComing { return counts }
        }
    }

    /// Saves the schema seed (`CloudSchemaSeed`) into `zone`, made for it,
    /// then deletes the zone, whatever the saves did. Each record's type,
    /// how many fields it fills and the server's answer ("saved", or the
    /// refusal), and whether the zone is gone. Built here, so no record
    /// crosses from the test's actor; no field's value is printed.
    func saveSchemaSeed(in zone: CKRecordZone.ID) async throws -> (answers: [String], zoneGone: Bool) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PaperTackSchemaSeed-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let records = try CloudSchemaSeed.records(in: zone, temporaryDirectory: directory)
        var answers: [String] = []
        var failure: (any Error)?
        do {
            let (zones, _) = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: zone)], deleting: [])
            if case .failure(let error)? = zones[zone] { throw error }
            let (saved, _) = try await database.modifyRecords(saving: records, deleting: [], savePolicy: .allKeys, atomically: false)
            for record in records {
                let fields = Set(record.allKeys()).union(record.encryptedValues.allKeys()).count
                switch saved[record.recordID] {
                case .success?: answers.append("\(record.recordType) (\(fields) fields): saved")
                case .failure(let error)?:
                    answers.append("\(record.recordType) (\(fields) fields): REFUSED, code \((error as? CKError)?.code.rawValue ?? -1): \(error.localizedDescription)")
                case nil: answers.append("\(record.recordType) (\(fields) fields): NO ANSWER")
                }
            }
        } catch {
            failure = error
        }
        _ = try? await database.modifyRecordZones(saving: [], deleting: [zone])
        // UNSURE: how soon a deleted zone stops being listed; asked for up to a minute, as the reset does.
        var gone = false
        for _ in 0..<30 {
            if !(try await allZoneNames()).contains(zone.zoneName) { gone = true; break }
            try await Task.sleep(for: .seconds(2))
        }
        if let failure {
            throw LabFailure("SYNC LAB | schema seed | could not save: \(failure). The seed's zone \(gone ? "GONE" : "STILL THERE").")
        }
        return (answers, gone)
    }
}

/// One "device": a library at a path that survives launches, and the sync
/// controller the app would build for it.
///
/// Every backend in a process shares one scratch folder for fields too big
/// to send inline, and empties it when it starts and after each send
/// (CloudKitSyncBackend: `scratch`). Nothing here is big enough to use it
/// (200,000 bytes, CloudSchema.spillThreshold); a test that is would have
/// two backends deleting each other's files.
@MainActor final class LabDevice {
    let name: String
    let store: LibraryStore
    private let configuration: CloudSyncConfiguration
    private(set) var backend: CloudKitSyncBackend
    private(set) var sync: CloudSyncController
    /// False while "offline", and once the device is closed.
    private(set) var isSyncing = false
    /// How often the controller said another device changed the library.
    private(set) var remoteChanges = 0

    /// Opens the library as the app does at launch (LibrarySession.open in
    /// AppEnvironment.swift): the store, its housekeeping, then the controller.
    static func open(_ name: String, at directory: URL, configuration: CloudSyncConfiguration) async throws -> LabDevice {
        let store = try LibraryStore(directory: directory)
        try await store.purgeDeletedPages()
        try await store.purgeReplacedPageContent()
        try await store.purgeExpiredDeletions()
        try await store.sweepOrphanAssets()
        let device = LabDevice(name: name, store: store, configuration: configuration)
        await device.start()
        return device
    }

    /// The two lines of `CloudSyncController.forApp`, with the backend kept
    /// so the lab can stop it.
    private init(name: String, store: LibraryStore, configuration: CloudSyncConfiguration) {
        self.name = name
        self.store = store
        self.configuration = configuration
        let backend = CloudKitSyncBackend(store: store, configuration: configuration)
        self.backend = backend
        sync = CloudSyncController(store: store, backend: backend)
    }

    /// What the app does with its controller at launch. Asking for remote
    /// notifications is the app's part; the host app does that for itself.
    private func start() async {
        sync.onLibraryChanged = { [weak self] _ in self?.remoteChanges += 1 }
        await sync.start()
        isSyncing = true
    }

    /// The switch in Settings, if it is not on already.
    func turnSyncOnIfOff() async throws {
        guard !sync.isEnabled else { return }
        do {
            try await sync.setEnabled(true)
        } catch {
            throw LabFailure("\(name): could not turn sync on (\(error)); iCloud here is \(sync.availability)")
        }
    }

    /// What the app does after every saved edit (LibrarySession.didChange).
    func changed() {
        if isSyncing { sync.localDidChange() }
    }

    /// "Offline", and the end of a test: the engine stops, as when the app
    /// quits. Sync stays switched on in the library, so edits made meanwhile
    /// wait in its outbox.
    func stopSyncing() async {
        // UNSURE: CloudSyncController has no public stop (`stopBackend` is
        // private), so this is the backend's own `stop()`. The controller
        // still believes it is running; if the network changes it may move
        // originals (not records) for this library until it is replaced or
        // released.
        guard isSyncing else { return }
        isSyncing = false
        // Let it finish what it is in the middle of, within reason.
        let deadline = Date().addingTimeInterval(30)
        while sync.snapshot.isTransferring, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(250))
        }
        await backend.stop()
    }

    /// Back again: a new backend and controller over the same library, as at
    /// the next launch (`TestDevice.relaunch` does the same with the pretend cloud).
    func startSyncingAgain() async {
        let backend = CloudKitSyncBackend(store: store, configuration: configuration)
        self.backend = backend
        sync = CloudSyncController(store: store, backend: backend)
        await start()
    }

    // MARK: What the lab reads

    /// For the log when something does not arrive. Counts and codes only.
    var state: String {
        let c = sync.counts
        let failure = sync.failure.map { "\($0)" } ?? "none"
        let parts = [
            "\(name): \(sync.status.rawValue)", "to send \(c.pendingChanges)", "to upload \(c.pendingUploads)",
            "to download \(c.pendingDownloads)", "failed \(c.failedChanges)", "set aside \(c.deferred)",
            "conflicts \(c.unresolvedConflicts)", "failure \(failure)", "last error \(c.lastError ?? "none")",
        ]
        return parts.joined(separator: ", ")
    }

    /// Sync is on and nothing of this device's is waiting to go to iCloud,
    /// as of the last look at the library (`Lab.wait` looks before every probe).
    var hasNothingToSend: Bool {
        let c = sync.counts
        return sync.isEnabled && c.pendingChanges == 0 && c.pendingUploads == 0
    }

    /// And no original is still only in iCloud.
    var hasEverything: Bool { hasNothingToSend && sync.counts.pendingDownloads == 0 }

    func whyMissing(_ id: ItemID) async throws -> String? {
        try await store.item(id) == nil ? "\(name) has no such document" : nil
    }

    func whyNotBinned(_ id: ItemID) async throws -> String? {
        let binned = try await store.items(in: .recentlyDeleted).contains { $0.id == id }
        let live = try await store.items(in: .all).contains { $0.id == id }
        return binned && !live ? nil : "in \(name): in Recently Deleted \(binned), live \(live)"
    }

    /// Nil when the original's bytes are on this device.
    func whyNotHere(_ id: AssetID) async throws -> String? {
        guard let record = try await store.assetRecord(id) else { return "\(name) does not know the original" }
        return record.availability == .local ? nil : "the original is only in iCloud for \(name)"
    }

    /// (Names and addresses appear as `Lab.mark` digests, never as text.)
    /// What the library holds, one line each, by the ids that travel with
    /// sync: folders, live documents with their pages and marks, recordings,
    /// files, signatures, bookmarks and History.
    func inventory() async throws -> [String] {
        var lines: [String] = []
        for folder in try await store.folders() {
            lines.append("folder \(folder.id) \(Lab.mark(folder.name)) in \(folder.parentID?.rawValue ?? "-")")
        }
        for summary in try await store.items(in: .all) {
            let item = summary.item
            lines.append("item \(item.id) \(item.kind.rawValue) \(Lab.mark(item.name)) in \(item.folderID?.rawValue ?? "-")")
            for page in try await store.pages(of: item.id) {
                let marks = try await store.objects(on: page.id).map(\.id.rawValue).sorted()
                lines.append("page \(page.id) of \(item.id) at \(page.sortKey) marks \(marks.joined(separator: ","))")
            }
            for recording in try await store.recordings(of: item.id) {
                lines.append("recording \(recording.id) of \(item.id) \(Lab.mark(recording.name)) audio \(recording.assetID)")
            }
            if let file = try await store.filePayload(item.id) {
                lines.append("file of \(item.id) \(Lab.mark(file.originalFilename)) \(file.assetID)")
            }
        }
        for signature in try await store.signatures() {
            lines.append("signature \(signature.id) \(Lab.mark(signature.name))")
        }
        for bookmark in try await store.webBookmarks() {
            lines.append("bookmark \(bookmark.id) \(Lab.mark(bookmark.title)) \(Lab.mark(bookmark.url.absoluteString))")
        }
        for visit in try await store.webVisits() {
            lines.append("visit \(visit.id) \(Lab.mark(visit.url.absoluteString))")
        }
        return lines.sorted()
    }

    /// How many documents and folders in a library the lab did not make.
    /// Everything the lab makes is named "Lab …"; anything else got there
    /// from another device syncing into the same zones. A count: no name
    /// leaves this function.
    static func notTheLabs(in store: LibraryStore) async throws -> Int {
        let documents = try await store.items(in: .all) + (try await store.items(in: .recentlyDeleted))
        let folders = try await store.folders()
        return documents.filter { !$0.item.name.hasPrefix("Lab ") }.count + folders.filter { !$0.name.hasPrefix("Lab ") }.count
    }

    // MARK: Making things, with the calls TestDevice uses

    @discardableResult
    func makeNotebook(_ name: String) async throws -> PaperTackCore.LibraryItem {
        let page = LibraryStore.NewPage(sourceSize: CGSize(width: 595, height: 842), content: .template(.lined))
        let item = try await store.createItem(kind: .notebook, name: name, pages: [page], assets: [])
        changed()
        return item
    }

    /// A PDF's bytes kept as an original, and one page for each of its pages.
    @discardableResult
    func makePDF(_ name: String, bytes: Data, pages: Int) async throws -> PaperTackCore.LibraryItem {
        let asset = try store.assets.store(bytes, kind: .pdf, originalFilename: "\(name).pdf")
        let newPages = (0..<pages).map {
            LibraryStore.NewPage(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }
        let item = try await store.createItem(kind: .document, name: name, pages: newPages, assets: [asset])
        changed()
        return item
    }

    @discardableResult
    func draw(on page: Page, x: Double = 10, color: RGBAColor = .black) async throws -> PageObject {
        let stroke = InkStroke(tool: .pen, color: color, width: 2,
                               points: [InkPoint(x: x, y: 10), InkPoint(x: x + 40, y: 60), InkPoint(x: x + 80, y: 20)])
        let last = try await store.objects(on: page.id).last?.zKey
        let object = PageObject(pageID: page.id, zKey: try SortKey.between(last, nil), payload: .ink(stroke), modifiedAt: Date())
        try await store.saveObject(object)
        changed()
        return object
    }
}

/// The lab's folder, its open devices, and the waiting.
@MainActor final class Lab {
    // UNSURE: assumed to be the same folder at every launch of the host app.
    /// Stable across launches. The host app is sandboxed, so this is inside
    /// its container.
    static let root = FileManager.default.temporaryDirectory.appendingPathComponent("PaperTackSyncLab", isDirectory: true)

    /// A short digest of a name or an address, for comparing two libraries
    /// and for a failure's message, so that no text a person typed is ever
    /// printed: equal texts give equal marks.
    static func mark(_ text: String) -> String {
        "#" + SHA256.hash(data: Data(text.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    /// The time of day to the millisecond, for lines whose moment matters.
    static func clock() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }

    /// A short random part for a name, so no test relies on another's things.
    static func tag() -> String { String(UUID().uuidString.prefix(6)).lowercased() }

    let cloud: CloudLook
    private let configuration: CloudSyncConfiguration
    private(set) var devices: [LabDevice] = []

    init() throws {
        // A second way to run one check, should -only-testing not take a function's name.
        if let only = ProcessInfo.processInfo.environment["PAPERTACK_SYNC_LAB_ONLY"], !only.isEmpty,
           let name = Test.current?.name, !name.hasPrefix(only) {
            try Test.cancel("PAPERTACK_SYNC_LAB_ONLY asks for \(only)")
        }
        guard let configuration = CloudSyncConfiguration.fromBundle() else {
            throw LabFailure("This build is not signed with the iCloud entitlement.")
        }
        self.configuration = configuration
        cloud = CloudLook(configuration)
    }

    /// Opens a device's library and turns sync on in it. `fresh` deletes the
    /// library first.
    func open(_ name: String, fresh: Bool = false, syncOn: Bool = true) async throws -> LabDevice {
        let directory = Self.root.appendingPathComponent(name, isDirectory: true)
        if fresh { try? FileManager.default.removeItem(at: directory) }
        let device = try await LabDevice.open(name, at: directory, configuration: configuration)
        devices.append(device)
        if syncOn {
            try await claimCloud()
            try await device.turnSyncOnIfOff()
        }
        return device
    }

    func closeAll() async {
        for device in devices { await device.stopSyncing() }
        devices.removeAll()
    }

    /// The lab works only on iCloud data it made itself. Before it first
    /// turns sync on or deletes anything, iCloud must hold none of
    /// PaperTack's records; from then on a marker beside the lab's libraries
    /// says what is there is the lab's. Not in the list asked for: it is
    /// here so that a real library syncing in Development is never mixed
    /// with the lab's documents or deleted by its reset.
    /// PAPERTACK_SYNC_LAB_TAKE_OVER=1 overrides it.
    func claimCloud() async throws {
        let marker = Self.root.appendingPathComponent("the-lab-made-the-icloud-data")
        if FileManager.default.fileExists(atPath: marker.path) { return }
        let holding: [CloudLook.Zone]
        do {
            holding = try await cloud.zones().filter { $0.records > 0 }
        } catch {
            throw LabFailure("Could not look at iCloud (signed out, or the container not set up?): \(error)")
        }
        if !holding.isEmpty, ProcessInfo.processInfo.environment["PAPERTACK_SYNC_LAB_TAKE_OVER"] != "1" {
            throw LabFailure("""
                iCloud (Development) already holds PaperTack data the lab did not make: \(holding). \
                Refusing to sync with it or delete it. If it is a lab's leftovers, run again with \
                PAPERTACK_SYNC_LAB_TAKE_OVER=1 (TEST_RUNNER_PAPERTACK_SYNC_LAB_TAKE_OVER=1).
                """)
        }
        try FileManager.default.createDirectory(at: Self.root, withIntermediateDirectories: true)
        try Data().write(to: marker)
    }

    /// Looks in every open library for documents and folders the lab did
    /// not make (another device syncing into the same zones would put them
    /// there). Loud when there are any; one quiet line when `always`.
    func lookForStrangers(_ check: String, _ step: String, always: Bool = false) async {
        var found: [String] = []
        var total = 0
        for device in devices {
            if let count = try? await LabDevice.notTheLabs(in: device.store) {
                total += count
                found.append("\(device.name) \(count)")
            } else {
                found.append("\(device.name) could not be read")
            }
        }
        let by = found.joined(separator: ", ")
        if total > 0 {
            let line = "SYNC LAB | \(check) | STRANGERS at \"\(step)\": documents or folders the lab did not make, by library: \(by). "
                + "Another device is syncing into these zones."
            print(line)
            Issue.record("\(line)")
        } else if always {
            print("SYNC LAB | \(check) | \(step): nothing in the lab's libraries that the lab did not make (\(by))")
        }
    }

    /// Before a reset or a clean-up deletes anything: is there a document in
    /// iCloud that no lab library on this Mac has (by the record's name,
    /// which is the document's id; no field is asked for), or something in a
    /// lab library that the lab did not make? Then another device has been
    /// syncing into these zones, what is there is not the lab's to delete,
    /// and this stops. PAPERTACK_SYNC_LAB_TAKE_OVER=1 overrides it.
    func stopIfSomethingIsNotTheLabs(_ check: String) async throws {
        var known = Set<String>()
        var notMadeHere = 0
        var libraries: [String] = []
        // Every library the lab has on disk, whatever a check called it:
        // the timing check and the probes use names of their own.
        let onDisk = ((try? FileManager.default.contentsOfDirectory(atPath: Self.root.path)) ?? []).sorted()
        for name in onDisk {
            let directory = Self.root.appendingPathComponent(name, isDirectory: true)
            guard FileManager.default.fileExists(atPath: directory.appendingPathComponent("Library.sqlite").path) else { continue }
            let store = try LibraryStore(directory: directory)
            let documents = try await store.items(in: .all) + (try await store.items(in: .recentlyDeleted))
            for document in documents {
                known.insert(CloudSchema.recordID(SyncRecordKey(.item, document.item.id.rawValue)).recordName)
            }
            notMadeHere += try await LabDevice.notTheLabs(in: store)
            libraries.append("\(name) \(documents.count)")
        }
        var holds = "no library zone"
        var unknown = 0
        if try await cloud.allZoneNames().contains(CloudSchema.libraryZone.zoneName) {
            let names = try await cloud.recordNames(in: CloudSchema.libraryZone)
            let documents = names.filter { $0.hasPrefix(SyncRecordType.item.rawValue + ".") }
            unknown = documents.filter { !known.contains($0) }.count
            holds = "a library zone with \(names.count) records, \(documents.count) of them documents"
        }
        print("SYNC LAB | \(check) | before anything is deleted: iCloud has \(holds); documents in iCloud that no lab library here has: \(unknown); "
              + "documents in the lab's libraries: \(libraries.isEmpty ? "no library" : libraries.joined(separator: ", ")); "
              + "in them, not made by the lab: \(notMadeHere)")
        guard unknown > 0 || notMadeHere > 0 else { return }
        if ProcessInfo.processInfo.environment["PAPERTACK_SYNC_LAB_TAKE_OVER"] == "1" {
            print("SYNC LAB | \(check) | STRANGERS, deleted all the same: PAPERTACK_SYNC_LAB_TAKE_OVER=1")
            return
        }
        throw LabFailure("SYNC LAB | \(check) | STRANGERS: \(unknown) document(s) in iCloud that no lab library has, \(notMadeHere) thing(s) in the "
                         + "lab's libraries that the lab did not make. Another device has been syncing into these zones. NOTHING WAS DELETED.")
    }

    /// Nil when no syncing device has anything waiting to go to iCloud.
    func whatIsWaiting() -> String? {
        let busy = devices.filter { $0.isSyncing && !$0.hasNothingToSend }
        return busy.isEmpty ? nil : busy.map { $0.state }.joined(separator: "; ")
    }

    /// Syncs every device that is syncing, then asks `probe`: nil means the
    /// thing waited for is true, anything else says what was found instead.
    /// Every 2 s until it is true or `timeout` has passed; then it fails
    /// with what was found. One line in the log either way.
    func wait(_ check: String, _ what: String, timeout: TimeInterval = 180,
              until probe: @MainActor () async throws -> String?) async throws {
        let start = Date()
        while true {
            for device in devices where device.isSyncing { await device.sync.syncNow() }
            // `syncNow` returns early when iCloud is not ready; the counts are read again either way.
            for device in devices { await device.sync.refresh() }
            let found = try await probe()
            let seconds = Int(Date().timeIntervalSince(start).rounded())
            guard let found else {
                print("SYNC LAB | \(check) | \(what) after \(seconds) s")
                await lookForStrangers(check, what)
                return
            }
            if Date().timeIntervalSince(start) >= timeout {
                let states = devices.map { $0.state }.joined(separator: "; ")
                let line = "SYNC LAB | \(check) | NOT \(what) after \(seconds) s. Found: \(found). \(states)"
                print(line)
                throw LabFailure(line)
            }
            try await Task.sleep(for: .seconds(2))
        }
    }
}
#endif
