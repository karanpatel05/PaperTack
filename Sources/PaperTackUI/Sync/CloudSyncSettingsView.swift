import PaperTackCore
import PaperTackSync
import SwiftUI

/// Settings → iCloud Sync. Sections for a `Form`.
///
/// Three things here look alike and are not: turning sync off (stops syncing
/// on this device, deletes nothing), removing a download (frees this
/// device's copy of something iCloud holds) and deleting iCloud data
/// (removes iCloud's copies, deletes nothing on any device). Each is its own
/// control, and the only destructive one asks first.
struct CloudSyncSettingsSections: View {
    let session: LibrarySession
    @State private var isConfirmingAccount = false
    @State private var isConfirmingCloudDelete = false
    @State private var isSyncing = false
    @State private var errorMessage: String?
    @State private var proFeature: ProFeature?
    @State private var downloadMessage: String?

    var body: some View {
        if let sync = session.sync {
            if sync.availability == .notConfigured {
                Section {
                    Text(L10n.syncSettingsNotConfigured)
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityIdentifier("sync-not-configured")
                    // A library can carry the reason sync went off into a
                    // build made without iCloud (it came from one that had
                    // it). It is as true here, so it is said here too, beside
                    // the line above and without the advice to turn sync on.
                    if sync.failure == .cloudDataDeleted {
                        Label {
                            Text(Self.cloudDeletedText(canTurnOn: false)).font(.app(.footnote))
                        } icon: {
                            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.warning)
                        }
                        .accessibilityIdentifier("sync-issue")
                        dismissButton(sync)
                    }
                } header: {
                    Text(L10n.syncSettingsTitle)
                }
            } else {
                main(sync)
                if !sync.conflicts.isEmpty { conflicts(sync) }
                if sync.isEnabled || sync.failure == .cloudDataDeleted { troubleshooting(sync) }
            }
        }
    }

    @ViewBuilder
    private func main(_ sync: CloudSyncController) -> some View {
        Section {
            Toggle(L10n.syncSettingsToggle, isOn: Binding(
                get: { sync.isEnabled },
                set: { wanted in setEnabled(wanted, sync) }))
                .disabled(sync.isChangingState || (!sync.isEnabled && sync.availability != .ready))
                .accessibilityIdentifier("sync-toggle")

            LabeledContent(L10n.syncSettingsAccount) { Text(verbatim: accountText(sync.availability)).macSecondaryText() }

            if sync.availability == .accountChanged {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.syncAccountChangedTitle).font(.app(.subheadline, weight: .semibold))
                    Text(L10n.syncAccountChangedMessage).font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
                    HStack {
                        Button(L10n.syncAccountUseCurrent) { isConfirmingAccount = true }
                        Spacer()
                        Button(L10n.syncAccountStop) { resolve(.stopSyncing, sync) }
                    }
                    .buttonStyle(.borderless)
                }
                .accessibilityIdentifier("sync-account-changed")
            }

            if sync.isEnabled {
                LabeledContent(L10n.syncSettingsStatus) {
                    CloudSyncStatusView(session: session)
                }
                LabeledContent(L10n.syncSettingsLastSynced) {
                               Text(verbatim: sync.lastSynced.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? L10n.syncSettingsNever).macSecondaryText()
                }
                LabeledContent(L10n.syncSettingsPending) { Text(verbatim: sync.counts.pendingChanges.formatted()).macSecondaryText() }
                if sync.counts.pendingUploads > 0 {
                    LabeledContent(L10n.syncSettingsPendingUploads) { Text(verbatim: sync.counts.pendingUploads.formatted()).macSecondaryText() }
                }
                if sync.counts.pendingDownloads > 0 {
                    LabeledContent(L10n.syncSettingsPendingDownloads) { Text(verbatim: sync.counts.pendingDownloads.formatted()).macSecondaryText() }
                }
                Button {
                    isSyncing = true
                    Task {
                        await sync.syncNow()
                        isSyncing = false
                    }
                } label: {
                    HStack {
                        Text(L10n.syncSettingsSyncNow)
                        if isSyncing { Spacer(); ProgressView().controlSize(.small) }
                    }
                }
                .disabled(isSyncing || sync.availability != .ready)
                .accessibilityIdentifier("sync-now")
            }

            if let issue = issueText(sync) {
                Label {
                    Text(issue).font(.app(.footnote))
                } icon: {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.warning)
                }
                .accessibilityIdentifier("sync-issue")
                if sync.failure == .cloudDataDeleted { dismissButton(sync) }
            }
            if let errorMessage {
                Text(errorMessage).font(.app(.footnote)).foregroundStyle(Theme.danger)
            }
            if let reason = sync.pausedBecause {
                Label {
                    Text(Self.pausedText(reason)).font(.app(.footnote))
                } icon: {
                    Image(systemName: "pause.circle").foregroundStyle(Theme.secondaryText)
                }
                .accessibilityIdentifier("sync-paused")
                if reason == .proEnded {
                    Button(L10n.syncPausedResume) { proFeature = .sync }
                        .accessibilityIdentifier("sync-resume-pro")
                } else {
                    ManageSubscriptionButton()
                }
            }
            // Below the reason and Dismiss, so it never reads as the answer
            // to "your iCloud data was removed" (PM).
            if Self.showsDownload(enabled: sync.isEnabled, paused: sync.pausedBecause != nil, availability: sync.availability) {
                Button { download(sync) } label: {
                    HStack {
                        Text(L10n.syncDownloadButton)
                        if sync.isDownloadingEverything { Spacer(); ProgressView().controlSize(.small) }
                    }
                }
                .disabled(sync.isDownloadingEverything)
                .accessibilityIdentifier("sync-download-all")
                Text(downloadMessage ?? L10n.syncDownloadFooter)
                    .font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("sync-download-result")
            }
        } header: {
            Text(L10n.syncSettingsTitle)
        } footer: {
            Text(L10n.syncSettingsFooter).settingsFooter()
        }
        .confirmationDialog(L10n.syncAccountChangedTitle, isPresented: $isConfirmingAccount, titleVisibility: .visible) {
            Button(L10n.syncAccountUseCurrent) { resolve(.syncWithCurrentAccount, sync) }
            Button(L10n.cancel, role: .cancel) {}
        } message: {
            Text(L10n.syncAccountUseCurrentConfirm)
        }
        .proPaywall($proFeature)

        if sync.isEnabled {
            Section {
                Toggle(L10n.syncSettingsOnDemand, isOn: Binding(
                    get: { sync.downloadsOnDemand },
                    set: { wanted in Task { await sync.setDownloadsOnDemand(wanted) } }))
                    .accessibilityIdentifier("sync-on-demand")
            } footer: {
                Text(L10n.syncSettingsOnDemandFooter).settingsFooter()
            }
        }
    }

    private func conflicts(_ sync: CloudSyncController) -> some View {
        Section(L10n.syncConflictTitle) {
            ForEach(sync.conflicts) { conflict in
                VStack(alignment: .leading, spacing: 8) {
                    let name = conflict.itemName ?? L10n.syncConflictSomeDocument
                    Text(conflict.kind == .pageVersion ? L10n.syncConflictPage(name) : L10n.syncConflictObject(name))
                        .font(.app(.footnote))
                    HStack {
                        Button(L10n.syncConflictKeepBoth) {
                            Task { await sync.resolveConflict(conflict.id, keepingCopy: true) }
                        }
                        Spacer()
                        Button(L10n.syncConflictRemoveCopy, role: .destructive) {
                            Task { await sync.resolveConflict(conflict.id, keepingCopy: false) }
                        }
                    }
                    .buttonStyle(.borderless)
                }
                .accessibilityIdentifier("sync-conflict")
            }
        }
    }

    private func troubleshooting(_ sync: CloudSyncController) -> some View {
        Section {
            Text(L10n.syncTroubleText).font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
            if sync.isEnabled {
                Button(L10n.syncDeleteCloud, role: .destructive) { isConfirmingCloudDelete = true }
                    .disabled(sync.isChangingState || sync.availability != .ready)
                    .accessibilityIdentifier("sync-delete-cloud")
            }
        } header: {
            Text(L10n.syncTroubleTitle)
        }
        .confirmationDialog(L10n.syncDeleteCloudTitle, isPresented: $isConfirmingCloudDelete, titleVisibility: .visible) {
            Button(L10n.syncDeleteCloudConfirm, role: .destructive) {
                Task {
                    do { try await sync.deleteCloudData() } catch { errorMessage = L10n.syncActionFailed }
                }
            }
            Button(L10n.cancel, role: .cancel) {}
        } message: {
            Text(L10n.syncDeleteCloudMessage)
        }
    }

    private func setEnabled(_ wanted: Bool, _ sync: CloudSyncController) {
        errorMessage = nil
        Task {
            // Attaching this library to a different iCloud account is never
            // done on the strength of a switch alone.
            if wanted, await sync.enablingWouldSwitchAccounts() {
                isConfirmingAccount = true
                return
            }
            do { try await sync.setEnabled(wanted) } catch { refuse(error) }
        }
    }

    private func resolve(_ choice: CloudSyncController.AccountChoice, _ sync: CloudSyncController) {
        errorMessage = nil
        Task {
            do { try await sync.resolveAccountChange(choice) } catch { refuse(error) }
        }
    }

    private func refuse(_ error: Error) {
        switch Self.turnOnRefusal(error) {
        case .paywall(let feature): proFeature = feature
        case .message(let text): errorMessage = text
        }
    }

    private func download(_ sync: CloudSyncController) {
        downloadMessage = nil
        Task {
            let before = await kindCounts()
            do {
                let report = try await sync.downloadEverythingFromICloud()
                let after = await kindCounts()
                downloadMessage = Self.downloadText(newDocuments: max(after.documents - before.documents, 0),
                                                    newNotebooks: max(after.notebooks - before.notebooks, 0),
                                                    newFiles: max(after.files - before.files, 0),
                                                    filesFailed: report.filesFailed)
            } catch {
                downloadMessage = Self.downloadErrorText(error)
            }
        }
    }

    /// The library's documents, notebooks and other files (recordings
    /// among them), to say what a download brought.
    private func kindCounts() async -> (documents: Int, notebooks: Int, files: Int) {
        guard let store = session.environment?.store, let items = try? await store.items(in: .all) else { return (0, 0, 0) }
        func count(_ kind: ItemKind) -> Int { items.filter { $0.item.kind == kind }.count }
        return (count(.document), count(.notebook), count(.file))
    }

    private func accountText(_ availability: CloudSyncController.Availability) -> String {
        switch availability {
        case .ready: L10n.syncAccountReady
        case .checking: L10n.syncAccountChecking
        case .noAccount: L10n.syncAccountNoAccount
        case .restricted: L10n.syncAccountRestricted
        case .temporarilyUnavailable: L10n.syncAccountTemporarilyUnavailable
        case .accountChanged: L10n.syncAccountChangedTitle
        case .unknown, .notConfigured: L10n.syncAccountUnknown
        }
    }

    /// What the card says when PaperTack's data was removed from iCloud on
    /// another device: what happened and that everything is still here, and,
    /// only where sync can be turned on, how to upload it again.
    static func cloudDeletedText(canTurnOn: Bool) -> String {
        canTurnOn ? L10n.syncIssueCloudDeleted + " " + L10n.syncIssueCloudDeletedTurnOn : L10n.syncIssueCloudDeleted
    }

    /// The reader has seen why sync is off and need not be told again:
    /// nothing else changes (`CloudSyncController.dismissCloudDataDeleted`).
    private func dismissButton(_ sync: CloudSyncController) -> some View {
        Button(L10n.syncIssueDismiss) { Task { await sync.dismissCloudDataDeleted() } }
            .accessibilityIdentifier("sync-issue-dismiss")
    }

    private func issueText(_ sync: CloudSyncController) -> String? {
        switch sync.failure {
        case .quotaExceeded: return L10n.syncIssueQuota
        case .cloudDataDeleted: return Self.cloudDeletedText(canTurnOn: true)
        case .other: return L10n.syncIssueGeneral
        case nil: break
        }
        if sync.needsNewerApp { return L10n.syncIssueNewerApp }
        if sync.isEnabled, sync.counts.failedChanges > 0 { return L10n.syncIssueGeneral }
        return nil
    }

    // MARK: - iCloud sync is Pro (owner, 2026-12-12; core engineer 2's gate, pause and download)

    /// What turning sync on shows when the controller refuses: the paywall
    /// naming sync when Pro has ended or was never bought; a line, not the
    /// paywall, while the subscription is not known yet; otherwise the old
    /// failure line.
    enum TurnOnRefusal: Equatable { case paywall(ProFeature), message(String) }

    // Why sync is paused is said with what is kept (PM, 2026-12-12): nothing
    // is lost, and the changes wait on this device. Download from iCloud
    // shows while sync is paused, or while it is off with the iCloud account
    // ready (also after Delete iCloud Data, where it would find nothing, so
    // it sits below the Dismiss row); never while sync is on and running,
    // where it would look like a second way to sync. After a download the
    // card says how many documents and notebooks arrived, counted in the
    // library before and after (the engine's own count is of records:
    // pages, strokes, folders), or "Download complete."

    static func turnOnRefusal(_ error: Error) -> TurnOnRefusal {
        switch error as? CloudSyncController.EnableError {
        case .proRequired?: .paywall(.sync)
        case .proNotYetKnown?: .message(L10n.syncEnableChecking)
        default: .message(L10n.syncEnableFailed)
        }
    }

    static func pausedText(_ reason: SyncPauseReason) -> String {
        switch reason {
        case .proEnded: L10n.syncPausedProEnded
        case .billingProblem: L10n.syncPausedBilling
        }
    }

    static func showsDownload(enabled: Bool, paused: Bool, availability: CloudSyncController.Availability) -> Bool {
        paused || (!enabled && availability == .ready)
    }

    /// "Downloaded 2 documents, 3 notebooks and 1 file." and, when files
    /// failed, one sentence: "Downloaded 2 documents, but 1 file could not be
    /// downloaded…" or "Download finished, but …" (PM, from QA 3's notes:
    /// "Download complete." beside a failure pulled against it; recordings
    /// and other files were not counted).
    static func downloadText(newDocuments: Int, newNotebooks: Int, newFiles: Int, filesFailed: Int) -> String {
        var parts: [String] = []
        if newDocuments > 0 { parts.append(L10n.syncDownloadDocumentCount(newDocuments)) }
        if newNotebooks > 0 { parts.append(L10n.syncDownloadNotebookCount(newNotebooks)) }
        if newFiles > 0 { parts.append(L10n.syncDownloadFileCount(newFiles)) }
        let list: String? = switch parts.count {
        case 0: nil
        case 1: parts[0]
        case 2: L10n.syncDownloadAnd(parts[0], parts[1])
        default: L10n.syncDownloadList3(parts[0], parts[1], parts[2])
        }
        guard filesFailed > 0 else { return list.map(L10n.syncDownloadArrived) ?? L10n.syncDownloadDone }
        let failed = L10n.syncDownloadFilesFailed(filesFailed)
        return list.map { L10n.syncDownloadArrivedBut($0, failed) } ?? L10n.syncDownloadFinishedBut(failed)
    }

    static func downloadErrorText(_ error: Error) -> String {
        switch error as? CloudSyncController.DownloadError {
        case .accountUnavailable?: L10n.syncDownloadSignIn
        case .accountDiffers?: L10n.syncDownloadOtherAccount
        case .couldNotReach?: L10n.syncDownloadUnreachable
        case .notConfigured?, nil: L10n.syncActionFailed
        }
    }
}
