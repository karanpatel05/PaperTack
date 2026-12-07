import SwiftUI
import Translation
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Translate Page's state: the languages, and the translation as it comes.
/// Every translation is Apple's `TranslationSession`, on the device.
@available(iOS 18, macOS 15, *)
@MainActor @Observable final class PageTranslationModel {
    enum State: Equatable {
        case checking
        /// The page's language could not be told: the reader picks it.
        case chooseSource
        /// The pair is offered but not on the device yet.
        case needsDownload
        case unsupported
        case translating
        case translated([String])
        case failed
    }

    let paragraphs: [String]
    let detected: Locale.Language?
    var source: Locale.Language?
    var target: Locale.Language
    private(set) var languages: [Locale.Language] = []
    private(set) var state: State = .checking
    /// Set to run a translation: the sheet hands it to `translationTask`.
    var configuration: TranslationSession.Configuration?
    private var downloadsFirst = false

    init(text: String) {
        paragraphs = PageTranslation.paragraphs(text)
        detected = PageTranslation.detectedLanguage(of: text)
        source = detected
        target = PageTranslation.defaultTarget(source: detected, interface: Locale.current.language)
    }

    func start() async {
        languages = PageTranslation.ordered(await Self.supportedLanguages(), names: PageTranslation.name(of:))
        // The detected language, as the system names it, so the picker shows it.
        if let source, let offered = languages.first(where: { PageTranslation.sameLanguage($0, source) }) { self.source = offered }
        if let offered = languages.first(where: { PageTranslation.sameLanguage($0, target) }) { target = offered }
        await check()
    }

    /// Whether the chosen pair can be translated here now, and if so does it.
    func check() async {
        guard let source else { state = .chooseSource; return }
        if PageTranslation.sameLanguage(source, target) { state = .translated(paragraphs); return }
        state = .checking
        switch await Self.status(from: source, to: target) {
        case .installed:
            downloadsFirst = false
            run()
        case .supported:
            state = .needsDownload
        case .unsupported:
            state = .unsupported
        @unknown default:
            state = .unsupported
        }
    }

    /// Downloads the languages through the system's own prompt, then translates.
    func download() {
        downloadsFirst = true
        run()
    }

    private func run() {
        state = .translating
        if configuration?.source == source, configuration?.target == target {
            configuration?.invalidate()
        } else {
            configuration = PageTranslation.configuration(source: source, target: target)
        }
    }

    /// What the translation task needs: the paragraphs, and whether to
    /// download the languages first.
    func work() -> (paragraphs: [String], downloadsFirst: Bool) { (paragraphs, downloadsFirst) }

    func finish(_ translated: [String]) { state = .translated(translated) }

    /// Declining the download leaves it to be asked again.
    func fail() { state = downloadsFirst ? .needsDownload : .failed }

    /// Translates on the device with `session`, off the main actor: the
    /// session is not Sendable, so it never leaves this function.
    nonisolated static func translate(_ paragraphs: [String], downloadingFirst: Bool,
                                      with session: TranslationSession) async throws -> [String] {
        if downloadingFirst { try await session.prepareTranslation() }
        let responses = try await session.translations(from: paragraphs.map { TranslationSession.Request(sourceText: $0) })
        return responses.map(\.targetText)
    }

    nonisolated private static func supportedLanguages() async -> [Locale.Language] {
        await PageTranslation.availability().supportedLanguages
    }

    nonisolated private static func status(from source: Locale.Language, to target: Locale.Language) async -> LanguageAvailability.Status {
        await PageTranslation.availability().status(from: source, to: target)
    }
}

/// Translate Page asks for the translation models downloaded to the device
/// (`.lowLatency`), to keep the promise that text is translated by language
/// models on the device. Since iOS and macOS 26.4 a session can instead use
/// Apple Intelligence (`.highFidelity`), the default where Apple Intelligence
/// is on, and Apple doesn't say whether that text stays on the device.
/// Before 26.4 there is no choice to make, and nothing is set.
///
/// The language checks use the same strategy as the session, so a pair
/// counts as downloaded only when this session has it.
@available(iOS 18, macOS 15, *)
extension PageTranslation {
    static func configuration(source: Locale.Language?, target: Locale.Language) -> TranslationSession.Configuration {
        // The strategy is in the 26.4 SDK and later; Command Line Tools'
        // 26.2 SDK (Translation 355.5.2) doesn't have it.
        #if canImport(Translation, _version: 356)
        if #available(iOS 26.4, macOS 26.4, *) {
            return TranslationSession.Configuration(source: source, target: target, preferredStrategy: .lowLatency)
        }
        #endif
        return TranslationSession.Configuration(source: source, target: target)
    }

    static func availability() -> LanguageAvailability {
        #if canImport(Translation, _version: 356)
        if #available(iOS 26.4, macOS 26.4, *) {
            return LanguageAvailability(preferredStrategy: .lowLatency)
        }
        #endif
        return LanguageAvailability()
    }
}

/// Translate Page's screen: the page's language and the one to translate it
/// into, and the page's words translated on the device, to read and copy.
@available(iOS 18, macOS 15, *)
struct PageTranslationSheet: View {
    @State private var model: PageTranslationModel
    @Environment(\.dismiss) private var dismiss

    init(text: String) {
        _model = State(initialValue: PageTranslationModel(text: text))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    languagePicker(L10n.translateFrom, selection: Binding(get: { model.source }, set: { model.source = $0; recheck() }),
                                   includesChoose: model.source == nil, id: "translate-source")
                    languagePicker(L10n.translateTo, selection: Binding(get: { Optional(model.target) },
                                                                        set: { if let value = $0 { model.target = value; recheck() } }),
                                   includesChoose: false, id: "translate-target")
                }
                Section {
                    result
                } footer: {
                    Text(L10n.translateOnDevice).sheetFooter()
                }
            }
            // As Summarize and Key Details are. The Mac's own column style cut
            // "From" to "rom" and ran the pickers past the sheet's edge
            // (2026-12-07); iPhone and iPad already show it grouped.
            .formStyle(.grouped)
            .navigationTitle(L10n.translatePage)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.done) { dismiss() }.accessibilityIdentifier("translate-done")
                }
            }
        }
        .tint(Theme.accent)
        .translationTask(model.configuration) { @Sendable [model] session in
            let (paragraphs, downloadsFirst) = await model.work()
            do {
                let translated = try await PageTranslationModel.translate(paragraphs, downloadingFirst: downloadsFirst, with: session)
                await model.finish(translated)
            } catch {
                await model.fail()
            }
        }
        .task { await model.start() }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 540, minHeight: 420, idealHeight: 560)
        #endif
    }

    private func recheck() { Task { await model.check() } }

    private func label(_ language: Locale.Language) -> String {
        let name = PageTranslation.name(of: language)
        return PageTranslation.sameLanguage(language, model.detected) ? L10n.translateDetected(name) : name
    }

    private func languagePicker(_ title: String, selection: Binding<Locale.Language?>, includesChoose: Bool, id: String) -> some View {
        Picker(title, selection: selection) {
            if includesChoose { Text(L10n.translateChoose).tag(Locale.Language?.none) }
            ForEach(model.languages, id: \.self) { language in
                Text(label(language)).tag(Optional(language))
            }
        }
        #if os(iOS)
        .pickerStyle(.navigationLink)
        #endif
        .accessibilityIdentifier(id)
        .accessibilityValue(selection.wrappedValue.map(label) ?? L10n.translateChoose)
    }

    @ViewBuilder private var result: some View {
        switch model.state {
        case .checking:
            ProgressView().accessibilityIdentifier("translate-checking")
        case .translating:
            HStack(spacing: Theme.Space.sm) {
                ProgressView()
                Text(L10n.translateTranslating)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("translate-translating")
        case .chooseSource:
            Text(L10n.translateChooseSource).accessibilityIdentifier("translate-choose-source")
        case .needsDownload:
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                Text(L10n.translateNeedsDownload).accessibilityIdentifier("translate-needs-download")
                Button(L10n.translateDownload) { model.download() }
                    .accessibilityIdentifier("translate-download")
            }
        case .unsupported:
            Text(L10n.translateUnsupported).accessibilityIdentifier("translate-unsupported")
        case .failed:
            Text(L10n.translateFailed).accessibilityIdentifier("translate-failed")
        case .translated(let paragraphs):
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph).font(.app(.body)).foregroundStyle(Theme.primaryText)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("translate-result")
            Button(L10n.selectionCopy) { copy(paragraphs.joined(separator: "\n\n")) }
                .accessibilityIdentifier("translate-copy")
        }
    }

    private func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
