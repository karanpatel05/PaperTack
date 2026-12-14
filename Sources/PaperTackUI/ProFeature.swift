import SwiftUI

/// The one list of what PaperTack Pro unlocks. Everything not named here is
/// free. A screen asks `SubscriptionStore.allows(_:)` with the feature it is
/// about to use, and the paywall is built from this same list, so what is
/// blocked and what is advertised cannot drift apart.
enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    /// More than `freeNotebookAllowance` notebooks.
    case notebooks
    /// iCloud sync across the reader's devices (owner, 2026-12-12: "icloud
    /// sync should be pro feature", as the product brief has it). Deleting
    /// what PaperTack keeps in iCloud stays free.
    case sync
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
    /// Exporting with no watermark: the None preset in Export, and without
    /// the small PaperTack mark free exports carry (owner, 2026-12-14).
    case removeWatermark
    /// A receipt's, an invoice's or a card's details read by the on-device
    /// model (`KeyDetails`). Advertised only where that model can run.
    case keyDetails
    /// Summaries of documents and recordings by the on-device model
    /// (`DocumentAIModel`, `TranscriptSummaryModel`).
    case summarize
    /// Questions answered from the document's own words (`DocumentAIModel`).
    case askDocument
    /// Named on their own when they are refused; the paywall's list names
    /// them in the line of the feature they belong to (`listedUnder`).
    case stamps, stickers, editPDF, measure
    case handwriting
    case findRedact
    /// Limits on copying and printing in an exported PDF, without a password.
    case readerLimits
    /// The Custom watermark, with the reader's own words (owner, 2026-12-14:
    /// "only paid user should have none or custom option for watermark").
    /// PaperTack, Confidential, Draft and Approved stay free.
    case customWatermark

    static let freeNotebookAllowance = 3

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notebooks: L10n.proNotebooks
        case .sync: L10n.proFeatureSync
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
        case .keyDetails: Self.detailsLine(onDeviceAI: KeyDetailsModel.isOffered)
        case .summarize: L10n.proFeatureSummarize
        case .askDocument: L10n.proFeatureAsk
        case .stamps: L10n.proFeatureStamps
        case .stickers: L10n.proFeatureStickers
        case .editPDF: L10n.proFeatureEditPDF
        case .measure: L10n.proFeatureMeasure
        case .handwriting: L10n.proFeatureHandwriting
        case .findRedact: L10n.findRedactTitle
        case .readerLimits: L10n.proFeatureReaderLimits
        case .customWatermark: L10n.proFeatureCustomWatermark
        }
    }

    /// The line for `keyDetails`, which locks two things (owner, 2026-12-11):
    /// Key Details, read by the on-device model, and the older rule-based
    /// Extract Details, which works on every device. The line names only
    /// what this device has: without on-device AI there is no Key Details
    /// screen, so it describes Extract Details alone.
    static func detailsLine(onDeviceAI: Bool) -> String {
        onDeviceAI ? L10n.proFeatureKeyDetails : L10n.proFeatureExtractDetails
    }

    var symbol: String {
        switch self {
        case .notebooks: "books.vertical"
        case .sync: "icloud"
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
        case .stamps: "seal"
        case .stickers: "face.smiling"
        case .editPDF: "pencil.and.outline"
        case .measure: "ruler"
        case .handwriting: "pencil.and.scribble"
        case .findRedact: "text.magnifyingglass"
        case .readerLimits: "printer"
        case .customWatermark: "textformat"
        }
    }

    /// The feature whose line in the paywall's list names this one. A
    /// refusal says exactly what was refused ("Measuring", where it used to
    /// say "Shapes and text markup": QA 3, 2026-12-11); the list keeps its
    /// lines, each feature named once.
    var listedUnder: ProFeature? {
        switch self {
        case .stamps, .stickers, .editPDF, .measure: .markup
        case .handwriting: .textRecognition
        case .findRedact: .redact
        case .readerLimits: .passwordExport
        default: nil
        }
    }

    /// The paywall's list: what is sold here, without the features another
    /// line already names.
    static var listed: [ProFeature] { allCases.filter { $0.listedUnder == nil && $0.isOffered } }

    /// Whether the paywall lists it here: Summarize and Ask only where
    /// on-device AI can run, so a device without it is not sold them. The
    /// details line is listed everywhere, because Extract Details is locked
    /// everywhere; its words follow the device (`detailsLine`).
    var isOffered: Bool {
        switch self {
        case .summarize, .askDocument: KeyDetailsModel.isOffered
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
