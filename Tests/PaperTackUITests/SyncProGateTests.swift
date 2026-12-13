import Testing
import Foundation
import PaperTackSync
@testable import PaperTackUI

/// The sync card's side of "iCloud sync is Pro" (owner, 2026-12-12): what
/// turning sync on shows when it is refused, why a pause happened, when
/// Download from iCloud is offered and what it reports. No simulator build
/// has iCloud, so the card cannot be reached by a UI test: these are its
/// rules (PM).
@MainActor @Suite struct SyncProGateTests {
    @Test func turningSyncOnWithoutProOpensThePaywallNamingSync() {
        #expect(CloudSyncSettingsSections.turnOnRefusal(CloudSyncController.EnableError.proRequired) == .paywall(.sync))
    }

    @Test func whileTheSubscriptionIsNotKnownTheCardSaysSoInsteadOfThePaywall() {
        #expect(CloudSyncSettingsSections.turnOnRefusal(CloudSyncController.EnableError.proNotYetKnown)
                == .message(L10n.syncEnableChecking))
    }

    @Test func otherFailuresKeepTheirLine() {
        #expect(CloudSyncSettingsSections.turnOnRefusal(CloudSyncController.EnableError.accountUnavailable)
                == .message(L10n.syncEnableFailed))
    }

    @Test func aPauseSaysWhyAndThatNothingIsLost() {
        #expect(CloudSyncSettingsSections.pausedText(.proEnded) == L10n.syncPausedProEnded)
        #expect(CloudSyncSettingsSections.pausedText(.billingProblem) == L10n.syncPausedBilling)
        #expect(L10n.syncPausedProEnded.contains("still on this device"))
        #expect(L10n.syncPausedBilling.contains("still on this device"))
    }

    /// Paused, or off with the account ready: offered. On and running, or
    /// with no account to read: not.
    @Test(arguments: [
        (true, true, CloudSyncController.Availability.ready, true),      // paused
        (true, true, CloudSyncController.Availability.noAccount, true),  // paused: the button says to sign in
        (false, false, CloudSyncController.Availability.ready, true),    // off, account ready
        (true, false, CloudSyncController.Availability.ready, false),    // on and running
        (false, false, CloudSyncController.Availability.noAccount, false),
        (false, false, CloudSyncController.Availability.checking, false),
    ])
    func downloadIsOfferedOnlyWhereItHelps(enabled: Bool, paused: Bool, availability: CloudSyncController.Availability, offered: Bool) {
        #expect(CloudSyncSettingsSections.showsDownload(enabled: enabled, paused: paused, availability: availability) == offered)
    }

    /// After Delete iCloud Data sync is off and the account is ready: the
    /// button is offered (it would find nothing) and sits below Dismiss.
    @Test func afterICloudDataWasRemovedDownloadIsStillOffered() {
        #expect(CloudSyncSettingsSections.showsDownload(enabled: false, paused: false, availability: .ready))
    }

    @Test func aDownloadSaysWhatArrivedInWordsAReaderKnows() {
        func text(_ documents: Int, _ notebooks: Int, _ files: Int, failed: Int = 0) -> String {
            CloudSyncSettingsSections.downloadText(newDocuments: documents, newNotebooks: notebooks, newFiles: files, filesFailed: failed)
        }
        #expect(text(12, 0, 0) == "Downloaded 12 documents.")
        #expect(text(1, 0, 0) == "Downloaded 1 document.")
        #expect(text(2, 3, 0) == "Downloaded 2 documents and 3 notebooks.")
        // Recordings and other files are counted too (QA 3).
        #expect(text(0, 0, 1) == "Downloaded 1 file.")
        #expect(text(2, 3, 4) == "Downloaded 2 documents, 3 notebooks and 4 files.")
        #expect(text(0, 0, 0) == "Download complete.")
        // A failure in the same sentence, not beside "complete" (QA 3).
        #expect(text(0, 1, 0, failed: 1) == "Downloaded 1 notebook, but 1 file could not be downloaded. Try again later.")
        #expect(text(0, 0, 0, failed: 2) == "Download finished, but 2 files could not be downloaded. Try again later.")
    }

    @Test(arguments: [("fr", "fichier", "fichiers"), ("es", "archivo", "archivos")])
    func fileCountsUseTheLanguagesPlurals(language: String, file: String, files: String) throws {
        let bundle = try LocalizationTests.bundle(language)
        let format = bundle.localizedString(forKey: "sync.download.fileCount", value: nil, table: nil)
        #expect(String(format: format, locale: Locale(identifier: language), 1) == "1 \(file)")
        #expect(String(format: format, locale: Locale(identifier: language), 3) == "3 \(files)")
    }

    /// No "1 documents" in any language.
    @Test(arguments: [("fr", "document", "documents", "carnet", "carnets"), ("es", "documento", "documentos", "cuaderno", "cuadernos")])
    func countsUseTheLanguagesPlurals(language: String, document: String, documents: String, notebook: String, notebooks: String) throws {
        let bundle = try LocalizationTests.bundle(language)
        func count(_ key: String, _ n: Int) -> String {
            String(format: bundle.localizedString(forKey: key, value: nil, table: nil), locale: Locale(identifier: language), n)
        }
        #expect(count("sync.download.documentCount", 1) == "1 \(document)")
        #expect(count("sync.download.documentCount", 2) == "2 \(documents)")
        #expect(count("sync.download.notebookCount", 1) == "1 \(notebook)")
        #expect(count("sync.download.notebookCount", 5) == "5 \(notebooks)")
    }

    @Test func aFailedDownloadSaysWhatToDo() {
        #expect(CloudSyncSettingsSections.downloadErrorText(CloudSyncController.DownloadError.accountUnavailable) == L10n.syncDownloadSignIn)
        #expect(CloudSyncSettingsSections.downloadErrorText(CloudSyncController.DownloadError.accountDiffers) == L10n.syncDownloadOtherAccount)
        #expect(CloudSyncSettingsSections.downloadErrorText(CloudSyncController.DownloadError.couldNotReach) == L10n.syncDownloadUnreachable)
    }
}
