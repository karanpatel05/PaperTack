import SwiftUI

/// The one list of what PaperTack Pro unlocks. Everything not named here is
/// free. A screen asks `SubscriptionStore.allows(_:)` with the feature it is
/// about to use, and the paywall is built from this same list, so what is
/// blocked and what is advertised cannot drift apart.
enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    /// More than `freeNotebookAllowance` notebooks.
    case notebooks
    /// Reading the text in a scan, which is also what makes it searchable.
    case textRecognition
    /// Searchable PDF, plain text and Word export.
    case textExport
    case passwordExport
    /// Merge, split and extract.
    case pageTools
    /// Shapes, stamps and highlight / underline / strikethrough on text.
    case markup
    case signature
    /// Saving a filled PDF form.
    case forms
    /// Making a smaller copy of a document (Document Tools → Compress).
    case compress
    /// Redacting a page (Document Tools → Redact).
    case redact
    /// Exporting without the small PaperTack mark free exports carry.
    case removeWatermark
    /// A receipt's, an invoice's or a card's details read by the on-device
    /// model (`KeyDetails`). Advertised only where that model can run.
    case keyDetails
    /// Summaries of documents and recordings by the on-device model
    /// (`DocumentAIModel`, `TranscriptSummaryModel`).
    case summarize
    /// Questions answered from the document's own words (`DocumentAIModel`).
    case askDocument

    static let freeNotebookAllowance = 3

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notebooks: L10n.proNotebooks
        case .textRecognition: L10n.proFeatureRecognition
        case .textExport: L10n.proFeatureTextExport
        case .passwordExport: L10n.proFeaturePassword
        case .pageTools: L10n.proFeaturePageTools
        case .markup: L10n.proFeatureMarkup
        case .signature: L10n.proFeatureSignature
        case .forms: L10n.proFeatureForms
        case .compress: L10n.proFeatureCompress
        case .redact: L10n.proFeatureRedact
        case .removeWatermark: L10n.proFeatureRemoveWatermark
        case .keyDetails: L10n.proFeatureKeyDetails
        case .summarize: L10n.proFeatureSummarize
        case .askDocument: L10n.proFeatureAsk
        }
    }

    var symbol: String {
        switch self {
        case .notebooks: "books.vertical"
        case .textRecognition: "text.viewfinder"
        case .textExport: "doc.text"
        case .passwordExport: "lock.doc"
        case .pageTools: "doc.on.doc"
        case .markup: "highlighter"
        case .signature: "signature"
        case .forms: "list.bullet.rectangle"
        case .compress: "arrow.down.right.and.arrow.up.left"
        case .redact: "xmark.rectangle"
        case .removeWatermark: "eye.slash"
        case .keyDetails: "doc.text.magnifyingglass"
        case .summarize: "text.append"
        case .askDocument: "questionmark.bubble"
        }
    }

    /// Whether the paywall lists it here: the on-device AI features only
    /// where on-device AI can run, so a device without it is not sold them.
    var isOffered: Bool {
        switch self {
        case .keyDetails, .summarize, .askDocument: KeyDetailsModel.isOffered
        default: true
        }
    }
}

extension View {
    /// Presents the paywall for the feature that was just refused. Attach it
    /// to the screen the refusal happened on: a sheet cannot be presented
    /// from underneath another one.
    func proPaywall(_ feature: Binding<ProFeature?>) -> some View {
        sheet(item: feature) { ProPaywallView(store: .shared, feature: $0) }
    }
}
