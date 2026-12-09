import Foundation

/// A ready-made document in the Templates gallery: one or more designed
/// pages that open as a new notebook, ready to fill in.
///
/// Never stored. Using a template makes an ordinary notebook of its `pages`,
/// and the notebook keeps no link to the template: it is written on, typed
/// into, exported, printed and synced like any other, and it counts toward
/// the free plan's notebooks like any other. So a template can be added,
/// reordered or renamed here freely; what is permanent is the raw value of
/// each page's `PageTemplate`.
public enum DocumentTemplate: String, CaseIterable, Identifiable, Sendable {
    case meetingNotes, projectPlan, invoice, report, checklist, letter
    case weeklyPlanner, monthlyBudget, classNotes, studyPlanner, assignmentTracker, agreement

    public var id: String { rawValue }

    /// The gallery's categories, in the order of its chips.
    public enum Category: String, CaseIterable, Sendable {
        case business, personal, academic, legal
    }

    public var category: Category {
        switch self {
        case .meetingNotes, .projectPlan, .invoice, .report: .business
        case .checklist, .letter, .weeklyPlanner, .monthlyBudget: .personal
        case .classNotes, .studyPlanner, .assignmentTracker: .academic
        case .agreement: .legal
        }
    }

    /// The pages of the notebook this template makes, in order.
    public var pages: [PageTemplate] {
        switch self {
        case .meetingNotes: [.docMeetingNotes]
        case .projectPlan: [.docProjectPlan]
        case .invoice: [.docInvoice]
        case .report: [.docReportCover, .docReportBody]
        case .checklist: [.docChecklist]
        case .letter: [.docLetter]
        case .weeklyPlanner: [.docWeeklyPlanner]
        case .monthlyBudget: [.docMonthlyBudget]
        case .classNotes: [.docClassNotes]
        case .studyPlanner: [.docStudyPlanner]
        case .assignmentTracker: [.docAssignmentTracker]
        case .agreement: [.docAgreement]
        }
    }

    /// The templates of `category`, in the gallery's order; all of them for nil.
    public static func templates(in category: Category?) -> [DocumentTemplate] {
        guard let category else { return allCases }
        return allCases.filter { $0.category == category }
    }

    /// The categories that have a template, in the order of the chips. A
    /// category with nothing in it is not offered.
    public static var categories: [Category] {
        Category.allCases.filter { category in allCases.contains { $0.category == category } }
    }
}
