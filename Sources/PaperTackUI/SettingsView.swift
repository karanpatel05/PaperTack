import Foundation
import Observation
import PaperTackCore
import PaperTackExport
import PaperTackRender
import PaperTackStore
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

/// Storage figures and the export-all backup for the Settings screen.
@MainActor @Observable
final class SettingsModel {
    enum BackupPhase {
        case idle
        case exporting(ExportProgress)
        case ready(ExportOutput)
        /// What went wrong, as a sentence (`ExportSheet.message(forFailure:)`).
        case failed(String)
    }

    let session: LibrarySession
    private(set) var usage: LibraryStore.StorageUsage?
    private(set) var backup: BackupPhase = .idle
    private var backupTask: Task<Void, Never>?

    init(session: LibrarySession) {
        self.session = session
    }

    func refresh() async {
        usage = try? await session.environment?.store.storageUsage()
    }

    /// Exports every document (not Recently Deleted) as a PDF into one ZIP.
    func startBackup() {
        guard let env = session.environment, case .idle = backup else { return }
        let date = Date().formatted(.iso8601.year().month().day())
        let archiveName = L10n.backupArchiveName(date)
        backup = .exporting(ExportProgress(completedPages: 0, totalPages: usage?.pages ?? 0))
        backupTask = Task {
            do {
                let entries = try await LibraryBackupEntries.entries(in: env)
                let output = try await env.exporter.exportArchive(entries, archiveName: archiveName) { progress in
                    Task { @MainActor in
                        if case .exporting = self.backup { self.backup = .exporting(progress) }
                    }
                }
                if Task.isCancelled {
                    output.removeTemporaryFiles()
                } else {
                    backup = .ready(output)
                }
            } catch is CancellationError {
                backup = .idle
            } catch {
                backup = .failed(ExportSheet.message(forFailure: error))
            }
        }
    }

    func cancelBackup() {
        backupTask?.cancel()
        backup = .idle
    }

    /// Removes the temporary archive once it has been saved or shared.
    func finishBackup() {
        if case .ready(let output) = backup { output.removeTemporaryFiles() }
        backup = .idle
    }
}

/// App settings. iPhone and iPad present it as a sheet from the library;
/// the Mac shows it in the standard Settings window (⌘,), in tabs
/// (`SettingsTab`). iCloud Sync shows
/// its real state, including "not available in this build"; the Pro section
/// arrives with milestone M5 and nothing here pretends to offer it.
public struct SettingsView: View {
    @State private var model: SettingsModel
    @State private var isShowingSaver = false
    @State private var isChoosingBackupFolder = false
    @AppStorage(RecognitionLanguagePreference.key) private var recognitionLanguageCodes = ""
    @Environment(\.dismiss) private var dismiss
    /// Present wherever the library is behind the app lock (iPhone, iPad,
    /// and the Mac's Settings window).
    @Environment(AppLock.self) private var appLock: AppLock?
    #if os(iOS)
    @Environment(\.openURL) private var openURL
    #else
    /// The Mac's Settings tab, kept between openings (`SettingsTab.select`).
    @AppStorage(SettingsTab.storageKey) private var macTab: SettingsTab = .general
    #endif

    public init(session: LibrarySession) {
        _model = State(initialValue: SettingsModel(session: session))
    }

    public var body: some View {
        #if os(iOS)
        NavigationStack {
            withEffects(form)
                .navigationTitle(L10n.settingsTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.done) { dismiss() }
                    }
                }
        }
        #else
        // One column of every section was taller than the screen (1,579
        // points, 2026-12-12): the Mac's window has the system's tabs, each
        // as tall as its own sections up to `SettingsTab.maxHeight`.
        withEffects(TabView(selection: $macTab) {
            ForEach(SettingsTab.allCases) { tab in
                SettingsTabPage { sections(tab) }
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        })
        // The Mac's Settings window is a scene of its own, outside RootView.
        .modifier(AppTypography())
        #endif
    }

    /// Which languages text recognition reads in.
    ///
    /// Only what this device's Vision actually supports is offered — the set
    /// differs by OS version, and a row that cannot work is a promise that
    /// cannot be kept. A choice already stored that this device cannot read
    /// is still called out, because it may have been made on another Mac.
    @ViewBuilder private var recognitionLanguages: some View {
        let available = TextRecognizer.availableLanguages()
        let chosen = RecognitionLanguagePreference.codes(from: recognitionLanguageCodes)
        Section {
            // Vision reads close to thirty languages, and on macOS this Form
            // sizes itself to its content — a row each made the Settings
            // window 1834 points tall, well past any screen. The list gets a
            // height of its own and scrolls inside it.
            let rows = ForEach(available, id: \.self) { code in
                Toggle(isOn: Binding(
                    get: { chosen.contains(code) },
                    set: { wanted in
                        var next = chosen.filter { $0 != code }
                        if wanted { next.append(code) }
                        recognitionLanguageCodes = RecognitionLanguagePreference.stored(from: next)
                    })) {
                        Text(RecognitionLanguagePreference.name(of: code))
                    }
                    .accessibilityIdentifier("recognition-language-\(code)")
            }
            #if os(macOS)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { rows }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 4)
            }
            .frame(height: 190)
            #else
            rows
            #endif
            let unavailable = chosen.filter { !available.contains($0) }
            if !unavailable.isEmpty {
                Text(L10n.settingsRecognitionUnavailable(
                    unavailable.map(RecognitionLanguagePreference.name(of:))
                        .formatted(.list(type: .and))))
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("recognition-language-unavailable")
            }
        } header: {
            Text(L10n.settingsRecognitionLanguages).foregroundStyle(Color.primary)
        } footer: {
            Text(L10n.settingsRecognitionLanguagesFooter).foregroundStyle(Color.primary).settingsFooter()
        }
    }

    #if os(iOS)
    /// PaperTack's folder in the Files app, and the way to it.
    private var filesFolderSection: some View {
        Section {
            Text(L10n.filesFolderExplain)
                .font(.app(.footnote))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("settings-files-folder-explain")
            if let folder = ReceivedFiles.filesFolder, let url = URL(string: "shareddocuments://" + folder.path) {
                Button(L10n.filesFolderShow) { openURL(url) }
                    .accessibilityIdentifier("settings-files-folder-show")
            }
        } header: {
            Text(L10n.filesFolderTitle)
        }
    }
    #endif

    #if os(iOS)
    /// iPhone and iPad: every section in one form.
    private var form: some View {
        Form {
            storageSection
            exportAllSection
            if let appLock { AppLockSettingsSection(lock: appLock) }
            filesFolderSection
            // After the rows above, so they keep their place on screen.
            autoBackupSection
            CloudSyncSettingsSections(session: model.session)
            languageSection
            recognitionLanguages
            aboutSection
        }
        .formStyle(.grouped)
    }
    #else
    /// The Mac: one tab's sections, in the order the one column had them.
    @ViewBuilder private func sections(_ tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            storageSection
            languageSection
            recognitionLanguages
        case .backups:
            exportAllSection
            autoBackupSection
        case .sync:
            CloudSyncSettingsSections(session: model.session)
        case .privacy:
            if let appLock { AppLockSettingsSection(lock: appLock) }
        case .about:
            aboutSection
        }
    }
    #endif

    /// What the whole window needs once, whichever tab is showing: switching
    /// tabs must not cancel a backup or drop the save panel.
    private func withEffects(_ content: some View) -> some View {
        content
            // Refresh whenever the library changes (the Mac window stays open).
            .task(id: model.session.changeToken) { await model.refresh() }
            .onDisappear { model.cancelBackup() }
            .modifier(SaveExportedFiles(isPresented: $isShowingSaver, output: readyOutput, format: .pdf) {
                model.finishBackup()
            })
            .fileImporter(isPresented: $isChoosingBackupFolder, allowedContentTypes: [.folder]) { result in
                guard case .success(let url) = result else { return }
                try? AutoBackup.shared.chooseFolder(url)
                AutoBackup.shared.runIfDue(model.session)
            }
    }

    private var storageSection: some View {
        Section {
            LabeledContent(L10n.settingsDocuments) { Text(verbatim: model.usage.map { $0.documents.formatted() } ?? "—").macSecondaryText() }
            LabeledContent(L10n.pages) { Text(verbatim: model.usage.map { $0.pages.formatted() } ?? "—").macSecondaryText() }
            LabeledContent(L10n.settingsSpaceUsed) {
                           Text(verbatim: model.usage.map { ByteCountFormatter.string(fromByteCount: $0.bytes, countStyle: .file) } ?? "—").macSecondaryText()
            }
        } header: {
            Text(L10n.settingsStorage)
        } footer: {
            Text(L10n.settingsStorageFooter(days: RetentionPolicy.recentlyDeletedDays)).settingsFooter()
        }
    }

    private var exportAllSection: some View {
        Section {
            backupRow
        } footer: {
            Text(L10n.settingsExportAllFooter).settingsFooter()
        }
    }

    private var languageSection: some View {
        Section {
            LabeledContent(L10n.settingsLanguage) { Text(verbatim: Self.currentLanguageName).macSecondaryText() }
            #if os(iOS)
            Button(L10n.settingsChangeLanguage) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            #endif
        } footer: {
            #if os(macOS)
            Text(L10n.settingsLanguageMac).settingsFooter()
            #endif
        }
    }

    private var aboutSection: some View {
        Section(L10n.settingsAbout) {
            LabeledContent(L10n.settingsVersion) { Text(verbatim: Self.version).macSecondaryText() }
            Text(L10n.settingsPrivacy)
                .font(.app(.footnote))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    /// Automatic backup: how often, into which folder, and how the last went.
    private var autoBackupSection: some View {
        let auto = AutoBackup.shared
        let frequency = Binding(get: { auto.frequency }, set: { frequency in
            auto.frequency = frequency
            auto.runIfDue(model.session)
        })
        return Section {
            // Inline rows, not a pop-up menu: menus truncate French and Spanish.
            Picker(L10n.autoBackupTitle, selection: frequency) {
                ForEach(AutoBackupFrequency.allCases) { option in
                    Text(option.title).tag(option).accessibilityIdentifier("auto-backup-\(option.rawValue)")
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            LabeledContent(L10n.autoBackupFolder) { Text(verbatim: auto.folderName ?? L10n.autoBackupNoFolder).macSecondaryText() }
                .accessibilityIdentifier("auto-backup-folder")
            Button(L10n.autoBackupChooseFolder) { isChoosingBackupFolder = true }
                .accessibilityIdentifier("auto-backup-choose-folder")
            Button(L10n.autoBackupNow) { auto.runNow(model.session) }
                .disabled(!auto.hasFolder || auto.state == .running || (model.usage?.documents ?? 0) == 0)
                .accessibilityIdentifier("auto-backup-now")
            autoBackupStatus(auto)
        } header: {
            Text(L10n.autoBackupTitle)
        } footer: {
            Text(L10n.autoBackupFooter).settingsFooter()
        }
    }

    @ViewBuilder
    private func autoBackupStatus(_ auto: AutoBackup) -> some View {
        Group {
            switch auto.state {
            case .running:
                HStack(spacing: Theme.Space.xs) {
                    ProgressView()
                    Text(L10n.autoBackupRunning)
                }
            case .failed(let message):
                Text(message).foregroundStyle(Theme.danger)
            case .idle:
                Text(auto.lastSuccess.map { L10n.autoBackupLast($0.formatted(date: .abbreviated, time: .shortened)) }
                     ?? L10n.autoBackupNever)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .font(.app(.footnote))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("auto-backup-status")
    }

    @ViewBuilder
    private var backupRow: some View {
        switch model.backup {
        case .idle:
            Button(L10n.settingsExportAll) { model.startBackup() }
                .disabled((model.usage?.documents ?? 0) == 0)
        case .exporting(let progress):
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: progress.fraction) {
                    Text(L10n.exportProgress(min(progress.completedPages + 1, max(progress.totalPages, 1)), max(progress.totalPages, 1)))
                        .font(.app(.caption))
                }
                Button(L10n.cancel, role: .cancel) { model.cancelBackup() }
            }
        case .ready(let output):
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.exportReady(ByteCountFormatter.string(fromByteCount: output.totalByteCount, countStyle: .file)))
                HStack {
                    ShareLink(items: output.files) {
                        Label(L10n.exportShare, systemImage: "square.and.arrow.up")
                    }
                    Spacer()
                    Button(L10n.exportSave) { isShowingSaver = true }
                    Button(L10n.done) { model.finishBackup() }
                }
                .buttonStyle(.borderless)
            }
        case .failed(let message):
            HStack {
                Text(message).foregroundStyle(Theme.danger)
                Spacer()
                Button(L10n.ok) { model.finishBackup() }
            }
        }
    }

    private var readyOutput: ExportOutput? {
        if case .ready(let output) = model.backup { return output }
        return nil
    }

    /// The language the app is showing, named in that language.
    private static var currentLanguageName: String {
        let code = ResourceBundle.ui.preferredLocalizations.first ?? "en"
        let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    private static var version: String { versionText(info: Bundle.main.infoDictionary) }

    /// The version people know, "1.0.0", without the build number after it
    /// (owner, 2026-12-14: "i want remove (1) from verion numbering"). The
    /// build number stays in each app's Info.plist for App Store Connect.
    nonisolated static func versionText(info: [String: Any]?) -> String {
        info?["CFBundleShortVersionString"] as? String ?? "—"
    }
}

extension View {
    /// A Settings section's footer paragraph. On the Mac a grouped form
    /// centres it, which reads oddly under a section in a Settings window
    /// (the PM, 2026-12-12): there it sits at the leading edge. iPhone and
    /// iPad forms already place it the system's way, so they are left alone.
    func settingsFooter() -> some View {
        #if os(macOS)
        multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .macSecondaryText()
        #else
        self
        #endif
    }
}

#if os(macOS)
/// The Mac Settings window's tabs (owner, 2026-12-12: the one column was
/// "too big"; the PM approved these five). Every section the column had is
/// in exactly one of them. There is no Pro tab: Pro is under Profile.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general, backups, sync, privacy, about

    var id: String { rawValue }

    /// Where the window's last tab is kept.
    static let storageKey = "settings.mac.tab"
    /// The window's width, as the one column had it.
    static let width: CGFloat = 480
    /// The tallest a tab gets; its sections scroll past it. Well inside the
    /// visible height of a 1080-point screen (941 points with menu bar and Dock).
    static let maxHeight: CGFloat = 600

    var title: String {
        switch self {
        case .general: L10n.settingsTabGeneral
        case .backups: L10n.settingsTabBackups
        // The tab's own short names in French and Spanish: the row of five
        // must fit the 480-point window ("Synchronisation iCloud" and
        // "Confidentialité et sécurité" pushed About behind »).
        case .sync: L10n.settingsTabSync
        case .privacy: L10n.settingsTabPrivacy
        case .about: L10n.settingsAbout
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .backups: "externaldrive"
        case .sync: "icloud"
        case .privacy: "lock"
        case .about: "info.circle"
        }
    }

    /// The window opens on `tab` next time, or switches to it if it is open:
    /// the sync card's way in lands on iCloud Sync, not the last tab used.
    static func select(_ tab: SettingsTab, in defaults: UserDefaults = .standard) {
        defaults.set(tab.rawValue, forKey: storageKey)
    }

    /// How tall a tab is for sections `content` points tall.
    static func height(forContent content: CGFloat) -> CGFloat {
        min(content, maxHeight)
    }
}

/// One tab of the Mac's Settings window: its sections at their own height,
/// up to `SettingsTab.maxHeight`, past which they scroll inside the tab.
struct SettingsTabPage<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var contentHeight: CGFloat?

    var body: some View {
        ScrollView {
            Form { content }
                .formStyle(.grouped)
                .scrollDisabled(true)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .frame(width: SettingsTab.width, height: contentHeight.map(SettingsTab.height(forContent:)))
    }
}
#endif
