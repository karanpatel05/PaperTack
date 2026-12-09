import Foundation
import PaperTackCore

/// The Templates gallery's words, and the labels its document pages are
/// written with. Their keys are the block marked "Templates gallery" in the
/// en/fr/es `Localizable.strings`; `LocalizationTests` reads this file too.
extension L10n {
    static var galleryTitle: String { tr("gallery.title") }
    static var galleryAll: String { tr("gallery.all") }
    static var galleryUse: String { tr("gallery.use") }
    static var galleryFooter: String { tr("gallery.footer") }
    static var galleryStart: String { tr("gallery.start") }
    static var galleryMenu: String { tr("gallery.menu") }
    static var galleryCategories: String { tr("gallery.categories") }
    static var paperGroupDocument: String { tr("notebook.group.document") }
    static var notebookDocReportCover: String { tr("notebook.doc.reportCover") }
    static var notebookDocReportBody: String { tr("notebook.doc.reportBody") }

    /// A label of a document page, in the reader's language. One line a
    /// label, so that every key is named here.
    static func templateLabel(_ label: PageTemplateLayout.Label) -> String {
        switch label {
        case .meetingNotes: tr("template.label.meetingNotes")
        case .topic: tr("template.label.topic")
        case .time: tr("template.label.time")
        case .location: tr("template.label.location")
        case .agenda: tr("template.label.agenda")
        case .decisions: tr("template.label.decisions")
        case .projectPlan: tr("template.label.projectPlan")
        case .start: tr("template.label.start")
        case .end: tr("template.label.end")
        case .goal: tr("template.label.goal")
        case .milestones: tr("template.label.milestones")
        case .risks: tr("template.label.risks")
        case .invoice: tr("template.label.invoice")
        case .invoiceNumber: tr("template.label.invoiceNumber")
        case .dueDate: tr("template.label.dueDate")
        case .from: tr("template.label.from")
        case .billTo: tr("template.label.billTo")
        case .itemDescription: tr("template.label.itemDescription")
        case .quantity: tr("template.label.quantity")
        case .rate: tr("template.label.rate")
        case .amount: tr("template.label.amount")
        case .subtotal: tr("template.label.subtotal")
        case .tax: tr("template.label.tax")
        case .total: tr("template.label.total")
        case .report: tr("template.label.report")
        case .reportTitle: tr("template.label.reportTitle")
        case .subtitle: tr("template.label.subtitle")
        case .preparedBy: tr("template.label.preparedBy")
        case .preparedFor: tr("template.label.preparedFor")
        case .summary: tr("template.label.summary")
        case .sectionTitle: tr("template.label.sectionTitle")
        case .keyPoints: tr("template.label.keyPoints")
        case .checklist: tr("template.label.checklist")
        case .toDo: tr("template.label.toDo")
        case .yourName: tr("template.label.yourName")
        case .address: tr("template.label.address")
        case .contact: tr("template.label.contact")
        case .recipientName: tr("template.label.recipientName")
        case .recipientAddress: tr("template.label.recipientAddress")
        case .subject: tr("template.label.subject")
        case .greeting: tr("template.label.greeting")
        case .closing: tr("template.label.closing")
        }
    }
}

extension DocumentTemplate {
    /// The template's name, which is also the name of the notebook it makes.
    var title: String {
        switch self {
        case .meetingNotes: L10n.tr("gallery.template.meetingNotes")
        case .projectPlan: L10n.tr("gallery.template.projectPlan")
        case .invoice: L10n.tr("gallery.template.invoice")
        case .report: L10n.tr("gallery.template.report")
        case .checklist: L10n.tr("gallery.template.checklist")
        case .letter: L10n.tr("gallery.template.letter")
        }
    }

    /// One line on what is on its pages. It promises nothing the pages do
    /// not do: an invoice says its sums are the reader's to write.
    var detail: String {
        switch self {
        case .meetingNotes: L10n.tr("gallery.template.meetingNotes.detail")
        case .projectPlan: L10n.tr("gallery.template.projectPlan.detail")
        case .invoice: L10n.tr("gallery.template.invoice.detail")
        case .report: L10n.tr("gallery.template.report.detail")
        case .checklist: L10n.tr("gallery.template.checklist.detail")
        case .letter: L10n.tr("gallery.template.letter.detail")
        }
    }
}

extension DocumentTemplate.Category {
    var title: String {
        switch self {
        case .business: L10n.tr("gallery.category.business")
        case .personal: L10n.tr("gallery.category.personal")
        case .academic: L10n.tr("gallery.category.academic")
        case .legal: L10n.tr("gallery.category.legal")
        }
    }
}
