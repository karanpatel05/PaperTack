import Foundation
import PaperTackAI
import PaperTackCore
import SwiftUI

/// Smart names (PM, 2026-12-04: free): after an import, a name for the new
/// document drawn from its own words by the on-device model
/// (`NameSuggester`), with the folder and colour label it might go in.
/// Offered, never applied by itself: the person takes it (Use Name) or leaves
/// it (Not Now). Nothing appears where on-device AI is unavailable, where the
/// document has no words (a scan nobody has recognised: nothing is recognised
/// just to name it), while it is read only, or when the engine has nothing to
/// offer. A suggestion nobody asked for says nothing when it cannot be made.
enum NameSuggestions {
    /// What the bar offers: a new name, and a folder or label only where it
    /// would change something.
    struct Offer: Equatable {
        struct Folder: Equatable {
            let id: FolderID
            let name: String
        }

        let title: String
        let folder: Folder?
        let label: ItemColor?
    }

    /// The pages read for a name: the engine reads at most its first three.
    static let pagesRead = 3

    /// The offer for `suggestion` on `item`, or nil when its name is the one
    /// the document already has (case, accents and spacing aside).
    static func offer(for suggestion: NameSuggestion, item: PaperTackCore.LibraryItem, folders: [PaperTackCore.Folder]) -> Offer? {
        guard tidy(suggestion.title).compare(tidy(item.name), options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame
        else { return nil }
        let folder = suggestion.folderID.flatMap { id in
            id == item.folderID ? nil : folders.first { $0.id == id }.map { Offer.Folder(id: id, name: $0.name) }
        }
        let label = suggestion.label == item.colorLabel ? nil : suggestion.label
        return Offer(title: suggestion.title, folder: folder, label: label)
    }

    /// The language the name is written in: the app's.
    static var language: Locale { Locale(identifier: ResourceBundle.ui.preferredLocalizations.first ?? "en") }

    private static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// A document's suggestion, asked for when an import opens it.
@MainActor @Observable final class NameSuggestionModel {
    private(set) var offer: NameSuggestions.Offer?
    var movesToFolder = true
    /// Off until switched on: Apple's model gave a colour every time with
    /// nothing to choose it by (core's first measurement, TEST_MATRIX).
    var addsLabel = false
    private(set) var isApplying = false

    /// Reads the document's first pages and asks for a name. Errors, and a
    /// read-only document, leave nothing to show. False when it was
    /// cancelled before deciding: the view went away (an import's document
    /// view can be replaced as it opens), and the next one asks again.
    func suggest(for document: DocumentModel) async -> Bool {
        guard offer == nil, !document.isReadOnly, let item = document.item, let env = document.session.environment,
              let model = OnDeviceAI.model() else { return true }
        do {
            let pages = Array(document.pages.prefix(NameSuggestions.pagesRead))
            let text = try await DocumentText.read(pages, renderer: env.renderer)
            guard !text.isEmpty else { return !Task.isCancelled }
            let folders = try await env.store.folders()
            let suggestion = try await NameSuggester(model: model).suggest(
                for: text, currentName: item.name, folders: folders.map { FolderChoice(id: $0.id, name: $0.name) },
                language: NameSuggestions.language)
            guard !Task.isCancelled else { return false }
            // Read only, or renamed, while the model was reading.
            guard let suggestion, !document.isReadOnly, let current = document.item,
                  let offer = NameSuggestions.offer(for: suggestion, item: current, folders: folders) else { return true }
            movesToFolder = true
            addsLabel = false
            self.offer = offer
            AccessibilityNotification.Announcement(L10n.nameSuggestionAnnouncement(offer.title)).post()
            return true
        } catch is CancellationError {
            return false
        } catch {
            // Nobody asked: nothing to say (refused, no language, unreadable).
            return !Task.isCancelled
        }
    }

    /// The name, and the folder and label left switched on, through the
    /// store's usual calls: a rename as Rename does it.
    func apply(to document: DocumentModel) async {
        guard let offer, !isApplying, !document.isReadOnly, let store = document.session.environment?.store else { return }
        isApplying = true
        defer { isApplying = false }
        await document.rename(to: offer.title)
        do {
            if movesToFolder, let folder = offer.folder { try await store.move([document.itemID], to: folder.id) }
            if addsLabel, let label = offer.label { try await store.setColorLabel(label, for: [document.itemID]) }
        } catch {
            document.presentedError = .saveFailed()
        }
        document.session.didChange()
        self.offer = nil
    }

    func dismiss() { offer = nil }
}

/// The offer, under the document's tools: the suggested name, the folder and
/// label it would get (each can be switched off), Use Name and Not Now.
struct NameSuggestionBar: View {
    let document: DocumentModel
    /// Out of sight while the toolbars are hidden, and kept.
    var isHidden = false

    @State private var suggestions = NameSuggestionModel()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if let offer = suggestions.offer, !isHidden {
                card(offer)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task(id: document.hasLoaded) {
            let id = document.itemID
            guard document.hasLoaded, document.session.wantsNameSuggestion(for: id) else { return }
            // Kept until decided: cancelled, it is left for the view that
            // replaces this one.
            if await suggestions.suggest(for: document) { document.session.finishNameSuggestion(for: id) }
        }
    }

    private func card(_ offer: NameSuggestions.Offer) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            if dynamicTypeSize.isAccessibilitySize {
                // Tall at these sizes: the words scroll, the buttons stay in
                // sight, and the bar leaves most of the page showing.
                ViewThatFits(in: .vertical) {
                    details(offer)
                    ScrollView { details(offer) }
                }
                .frame(maxHeight: 220)
            } else {
                details(offer)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.md) {
                    Spacer(minLength: 0)
                    buttons
                }
                VStack(alignment: .leading, spacing: Theme.Space.sm) { buttons }
            }
        }
        .tint(Theme.accent)
        .padding(16)
        .editorFloatingSurface(radius: 22)
        .frame(maxWidth: 620)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("name-suggestion")
    }

    private func details(_ offer: NameSuggestions.Offer) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            Label(L10n.nameSuggestionHeader, systemImage: "sparkles")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("name-suggestion-header")
            Text(verbatim: offer.title)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("name-suggestion-title")
            if let folder = offer.folder {
                Toggle(L10n.nameSuggestionMove(folder.name), isOn: $suggestions.movesToFolder)
                    .font(.app(.subheadline))
                    .accessibilityIdentifier("name-suggestion-folder")
            }
            if let label = offer.label {
                Toggle(L10n.nameSuggestionLabel(label.title), isOn: $suggestions.addsLabel)
                    .font(.app(.subheadline))
                    .accessibilityIdentifier("name-suggestion-label")
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        Button { suggestions.dismiss() } label: {
            Text(L10n.nameSuggestionNotNow).font(.app(.subheadline).weight(.semibold)).frame(minHeight: 32)
        }
        .buttonStyle(.bordered)
        .disabled(suggestions.isApplying)
        .accessibilityIdentifier("name-suggestion-dismiss")
        Button { Task { await suggestions.apply(to: document) } } label: {
            Text(L10n.nameSuggestionUse).font(.app(.subheadline).weight(.semibold)).frame(minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .disabled(suggestions.isApplying || document.isReadOnly)
        .accessibilityIdentifier("name-suggestion-apply")
    }
}
