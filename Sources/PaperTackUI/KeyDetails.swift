import Foundation
import PaperTackAI
import PaperTackCore
import SwiftUI

/// Key details (PM, 2026-12-04: Pro): a receipt's, an invoice's or a business
/// card's details read by the on-device model (core's `KeyDetailReader`),
/// each one found in the document's own text. Tapping one shows it on its
/// page, highlighted; an invoice's due date can go to Calendar and a card to
/// Contacts (`KeyDetailActions`). Offered only where on-device AI can run,
/// from the title menu; nothing is changed in the document.
@MainActor @Observable final class KeyDetailsModel {
    enum State: Equatable {
        case idle
        case reading
        case found(KeyDetails)
        /// Not a receipt, an invoice or a card, or nothing the model gave was
        /// in the text.
        case none
        /// An answer with no detail to show, for a receipt or an invoice
        /// that seems not to be in English, French or Spanish
        /// (`KeyDetails.seemsToBeInAnotherLanguage`).
        case noneInAnotherLanguage
        case noText
        case unsupportedLanguage
        case refused
        case failed

        /// What the sheet shows for the reader's answer. A paper that seems
        /// to be in another language keeps every row it has; with none, it
        /// is "nothing found" and never an empty list.
        static func showing(_ details: KeyDetails?) -> State {
            guard let details else { return .none }
            guard details.values.isEmpty else { return .found(details) }
            return details.seemsToBeInAnotherLanguage ? .noneInAnotherLanguage : .none
        }

        /// Whether the sheet adds that Key Details is checked for English,
        /// French and Spanish (PM, 2026-12-10). The reader's flag is a hint
        /// and can be wrong, so this is information, not an error.
        var notesOtherLanguages: Bool {
            switch self {
            case .found(let details): details.seemsToBeInAnotherLanguage
            case .noneInAnotherLanguage: true
            default: false
            }
        }
    }

    /// A value shown on its page.
    struct Highlight: Equatable {
        let field: DetailField
        let value: KeyDetails.Value
        var pageID: PageID { value.citation.pageID }
        var boxes: [NormalizedRect] { value.boxes }
    }

    /// Whether on-device AI can run here now: the menu item, and the paywall's
    /// line for it, are shown only then. Asked each time, since it changes
    /// while the app runs.
    nonisolated static var isOffered: Bool { OnDeviceAI.availability().isAvailable }

    private(set) var state: State = .idle
    var isPresented = false
    private(set) var highlight: Highlight?
    /// The system's editor for a contact or an event, on iPhone and iPad.
    var action: KeyDetailAction?
    /// A file Calendar or Contacts could not be handed (the Mac).
    var actionFailed = false
    private var reading: Task<Void, Never>?

    /// The pages read: the engine reads the first two with words.
    static let pagesRead = 4

    /// The details in the app's language.
    static var language: Locale { Locale(identifier: ResourceBundle.ui.preferredLocalizations.first ?? "en") }

    /// Opens the sheet and reads the document again: it may have changed.
    func present(for document: DocumentModel) {
        highlight = nil
        isPresented = true
        reading?.cancel()
        state = .reading
        reading = Task { await read(document) }
    }

    /// Back to the details from a highlight, without reading again.
    func reopen() {
        highlight = nil
        isPresented = true
    }

    private func read(_ document: DocumentModel) async {
        guard let env = document.session.environment, let model = OnDeviceAI.model() else {
            state = .failed
            return
        }
        do {
            let text = try await DocumentText.read(Array(document.pages.prefix(Self.pagesRead)), renderer: env.renderer)
            guard !Task.isCancelled else { return }
            guard !text.isEmpty else {
                state = .noText
                return
            }
            let details = try await KeyDetailReader(model: model).read(text, language: Self.language)
            guard !Task.isCancelled else { return }
            state = .showing(details)
        } catch is CancellationError {
            return
        } catch AIError.noText {
            state = .noText
        } catch AIError.unsupportedLanguage {
            state = .unsupportedLanguage
        } catch AIError.refused {
            state = .refused
        } catch {
            state = .failed
        }
    }

    /// Closing the sheet while it reads stops the reading.
    func sheetClosed() {
        guard state == .reading else { return }
        reading?.cancel()
        reading = nil
        state = .idle
    }

    /// Shows `value` on its page, highlighted, and closes the sheet.
    func show(_ field: DetailField, _ value: KeyDetails.Value, in document: DocumentModel) {
        highlight = Highlight(field: field, value: value)
        document.selectedPageID = value.citation.pageID
        isPresented = false
    }

    func clearHighlight() { highlight = nil }

    /// A contact or an event: the system's own editor on iPhone and iPad,
    /// asking nothing until it is used; on the Mac a file handed to Contacts
    /// or Calendar, which asks the person (release engineer, 2026-12-04).
    func add(_ action: KeyDetailAction) {
        #if os(iOS)
        self.action = action
        #else
        actionFailed = !KeyDetailActions.open(action)
        #endif
    }
}

extension DetailKind {
    var keyDetailsTitle: String {
        switch self {
        case .receipt: L10n.keyDetailsReceipt
        case .invoice: L10n.keyDetailsInvoice
        case .businessCard: L10n.keyDetailsBusinessCard
        }
    }
}

extension DetailField {
    /// The field's name, as the Details screen calls it.
    var title: String {
        switch self {
        case .merchant: L10n.detailsFieldMerchant
        case .date: L10n.detailsFieldDate
        case .total: L10n.detailsFieldTotal
        case .tax: L10n.detailsFieldTax
        case .currency: L10n.detailsFieldCurrency
        case .name: L10n.detailsFieldName
        case .company: L10n.detailsFieldCompany
        case .phone: L10n.detailsFieldPhone
        case .email: L10n.detailsFieldEmail
        case .address: L10n.detailsFieldAddress
        case .website: L10n.detailsFieldWebsite
        case .supplier: L10n.detailsFieldSupplier
        case .invoiceNumber: L10n.detailsFieldInvoiceNumber
        case .dueDate: L10n.detailsFieldDueDate
        }
    }
}

/// Presents the Key Details sheet over the document.
struct KeyDetailsPresenter: ViewModifier {
    let document: DocumentModel

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { document.keyDetails.isPresented },
                                           set: { document.keyDetails.isPresented = $0 }),
                      onDismiss: { document.keyDetails.sheetClosed() }) {
            KeyDetailsSheet(document: document)
        }
    }
}

/// The details found, each a button that shows it on its page, and what can
/// be done with them.
struct KeyDetailsSheet: View {
    let document: DocumentModel
    @Environment(\.dismiss) private var dismiss

    private var details: KeyDetailsModel { document.keyDetails }

    var body: some View {
        NavigationStack {
            Form { content }
                .formStyle(.grouped)
                .navigationTitle(L10n.keyDetailsTitle)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.done) { dismiss() }.accessibilityIdentifier("key-details-done")
                    }
                }
        }
        .tint(Theme.accent)
        .modifier(KeyDetailEditors(details: details))
        .alert(L10n.keyDetailsOpenFailed, isPresented: Binding(get: { details.actionFailed },
                                                                set: { details.actionFailed = $0 })) {
            Button(L10n.ok, role: .cancel) {}
        }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 520, minHeight: 420, idealHeight: 560)
        #endif
    }

    @ViewBuilder private var content: some View {
        switch details.state {
        case .idle, .reading:
            Section {
                HStack(spacing: Theme.Space.sm) {
                    ProgressView()
                    Text(L10n.keyDetailsReading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("key-details-reading")
            }
        case .found(let found):
            foundSections(found)
        case .none:
            message(L10n.keyDetailsNone, id: "key-details-none")
        case .noneInAnotherLanguage:
            message(L10n.keyDetailsNone, id: "key-details-none")
            message(L10n.keyDetailsOtherLanguages, id: "key-details-other-languages")
        case .noText:
            message(L10n.keyDetailsNoText, id: "key-details-no-text")
        case .unsupportedLanguage:
            message(L10n.keyDetailsUnsupportedLanguage, id: "key-details-unsupported-language")
        case .refused:
            message(L10n.keyDetailsRefused, id: "key-details-refused")
        case .failed:
            message(L10n.keyDetailsFailed, id: "key-details-failed")
        }
    }

    private func message(_ text: String, id: String) -> some View {
        Section { Text(text).accessibilityIdentifier(id) }
    }

    @ViewBuilder private func foundSections(_ found: KeyDetails) -> some View {
        Section {
            ForEach(found.kind.fields.filter { found.values[$0] != nil }, id: \.self) { field in
                if let value = found.values[field] { row(field, value) }
            }
        } header: {
            Text(found.kind.keyDetailsTitle).accessibilityIdentifier("key-details-kind")
        } footer: {
            Text(L10n.keyDetailsFooter).sheetFooter()
        }
        // Information, not an error: the reader's mark is a hint and can be
        // wrong, and no row was held back because of it.
        if details.state.notesOtherLanguages {
            message(L10n.keyDetailsOtherLanguages, id: "key-details-other-languages")
        }
        let contact = KeyDetailActions.contact(from: found)
        let event = KeyDetailActions.event(from: found, documentName: document.item?.name ?? "")
        if contact != nil || event != nil {
            Section {
                if let contact {
                    Button { details.add(.contact(contact)) } label: {
                        Label(L10n.keyDetailsAddContact, systemImage: "person.crop.circle.badge.plus")
                    }
                    .accessibilityIdentifier("key-details-add-contact")
                }
                if let event {
                    Button { details.add(.event(event)) } label: {
                        Label(L10n.keyDetailsAddEvent, systemImage: "calendar.badge.plus")
                    }
                    .accessibilityIdentifier("key-details-add-event")
                }
            }
        }
    }

    private func row(_ field: DetailField, _ value: KeyDetails.Value) -> some View {
        Button { details.show(field, value, in: document) } label: {
            Group {
                #if os(macOS)
                // The Mac: no ViewThatFits in a sheet with a toolbar (MacSheetViewThatFitsTests).
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.sm) {
                    words(field, value)
                    Spacer(minLength: Theme.Space.sm)
                    page(value)
                }
                #else
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.sm) {
                        words(field, value)
                        Spacer(minLength: Theme.Space.sm)
                        page(value)
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        words(field, value)
                        page(value)
                    }
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(field.title), \(value.text)"))
        .accessibilityHint(L10n.keyDetailsShowHint(value.citation.number))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("key-detail-\(field.rawValue)")
    }

    private func words(_ field: DetailField, _ value: KeyDetails.Value) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            Text(field.title).font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
            Text(verbatim: value.text).font(.app(.body)).foregroundStyle(Theme.primaryText)
        }
    }

    private func page(_ value: KeyDetails.Value) -> some View {
        Text(L10n.readingViewPage(value.citation.number)).font(.app(.footnote)).foregroundStyle(Theme.accent)
    }
}

/// While a value is shown on its page: which one, the way back to all the
/// details, and Done.
struct KeyDetailHighlightBar: View {
    let document: DocumentModel
    var isHidden = false

    var body: some View {
        if let highlight = document.keyDetails.highlight, !isHidden {
            Group {
                #if os(macOS)
                // The Mac: no ViewThatFits in a sheet with a toolbar (MacSheetViewThatFitsTests).
                HStack(spacing: Theme.Space.md) {
                    words(highlight)
                    Spacer(minLength: Theme.Space.sm)
                    buttons
                }
                #else
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.md) {
                        words(highlight)
                        Spacer(minLength: Theme.Space.sm)
                        buttons
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.sm) {
                        words(highlight)
                        // Side by side only when both fit: at the largest sizes
                        // "Terminé" broke in the middle (2026-12-04).
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Theme.Space.md) { buttons }
                            VStack(alignment: .leading, spacing: Theme.Space.sm) { buttons }
                        }
                    }
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .editorFloatingSurface(radius: 22)
            .frame(maxWidth: 620)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .tint(Theme.accent)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("key-detail-bar")
        }
    }

    private func words(_ highlight: KeyDetailsModel.Highlight) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            Label(highlight.field.title, systemImage: "sparkles")
                .font(.app(.footnote, weight: .semibold)).foregroundStyle(Theme.secondaryText)
            Text(verbatim: highlight.value.text).font(.app(.body, weight: .semibold)).foregroundStyle(Theme.primaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("key-detail-bar-value")
    }

    @ViewBuilder private var buttons: some View {
        Button { document.keyDetails.reopen() } label: {
            Text(L10n.keyDetailsAll).font(.app(.subheadline, weight: .semibold)).frame(minHeight: 32)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("key-detail-bar-all")
        Button { document.keyDetails.clearHighlight() } label: {
            Text(L10n.done).font(.app(.subheadline, weight: .semibold)).frame(minHeight: 32)
        }
        .buttonStyle(.filledAccent)
        .accessibilityIdentifier("key-detail-bar-done")
    }
}

/// The value's words on its page, outlined: boxes in the page's upright,
/// uncropped source space, drawn through the mapping every other layer over
/// the page is given. It takes no touches.
struct KeyDetailHighlightOverlay: View {
    let boxes: [NormalizedRect]
    let page: Page
    let sourceToView: CGAffineTransform

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(boxes.enumerated()), id: \.offset) { _, box in
                let rect = box.denormalized(in: page.sourceSize).applying(sourceToView).insetBy(dx: -2, dy: -2)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Theme.accent.opacity(0.18))
                    .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(Theme.accent, lineWidth: 2))
                    .frame(width: max(rect.width, 4), height: max(rect.height, 4))
                    .padding(.leading, max(rect.minX, 0))
                    .padding(.top, max(rect.minY, 0))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(L10n.keyDetailsHighlighted)
        .accessibilityIdentifier("key-detail-highlight")
    }
}
