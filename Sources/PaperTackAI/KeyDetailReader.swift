import Foundation
import PaperTackCore

/// Details read off a receipt, an invoice or a business card, each found in
/// the document's own text.
public struct KeyDetails: Hashable, Sendable {
    public struct Value: Hashable, Sendable {
        /// As the model gave it, which is how the page has it, case and
        /// accents aside.
        public let text: String
        /// The page it was found on.
        public let citation: PageCitation
        /// Where on that page, normalized to its upright, uncropped source:
        /// one box per line it runs over, for highlighting.
        public let boxes: [NormalizedRect]
    }

    public let kind: DetailKind
    public let values: [DetailField: Value]

    /// The same as the Details screen's own type, to fill it in: each value
    /// at full confidence, since it was found in the text, with its first box.
    public var captured: CapturedDetails {
        CapturedDetails(kind: kind, values: values.mapValues {
            DetailValue(text: $0.text, confidence: 1, box: $0.boxes.first)
        })
    }
}

/// Reads key details (merchant, date, total, due date, name, phone, email…)
/// with the model, and **keeps only what is in the text.** Each value is
/// looked for, as a whole word or words, on the pages the model was shown;
/// one that is not there is dropped, however likely it looks. Nothing is
/// reformatted to make it match: a date or an amount written differently
/// from the page is not the page's.
public struct KeyDetailReader: Sendable {
    public let model: any DocumentLanguageModel
    /// The pages read, at most: receipts, invoices and cards are short.
    static let pagesRead = 2

    public init(model: any DocumentLanguageModel) {
        self.model = model
    }

    /// The details, or nil when the document is none of the kinds read or
    /// nothing the model gave is in its text.
    public func read(_ document: DocumentText, language: Locale) async throws -> KeyDetails? {
        try EngineSupport.checkLanguage(language, for: model)
        let passages = Array(PassagePlanner.passages(document).prefix(Self.pagesRead))
        guard !passages.isEmpty else { throw AIError.noText }
        let planner = PassagePlanner(model: model)
        let budget = try await planner.budget(for: .details)
        guard let first = await planner.groups(passages, budget: budget).first else { throw AIError.noText }
        let read = try await EngineSupport.splitting(first, planner: planner) { part in
            [try await model.readDetails(DetailRequest(passages: part, language: language))]
        }
        guard let kind = read.compactMap(\.kind).first else { return nil }
        let shown = Set(first.map(\.label))
        let pages = document.pages.filter { shown.contains($0.number) }
        var values: [DetailField: KeyDetails.Value] = [:]
        for raw in read where raw.kind == kind {
            for (field, value) in raw.values where values[field] == nil && kind.fields.contains(field) {
                if let found = Self.find(value, on: pages) { values[field] = found }
            }
        }
        return values.isEmpty ? nil : KeyDetails(kind: kind, values: values)
    }

    /// `value` as whole words on one of `pages`, the first page that has it,
    /// with its boxes there; nil when no page has it.
    static func find(_ value: String, on pages: [DocumentText.Page]) -> KeyDetails.Value? {
        let text = EngineSupport.tidy(value)
        guard let query = PageSearchQuery(text) else { return nil }
        for page in pages {
            let search = page.layout.searchText
            guard let range = search.ranges(of: query, options: [.wholeWords])
                .first(where: { !isInsideANumber($0, in: search.folded) }) else { continue }
            let boxes = page.layout.boxes(for: range)
            guard !boxes.isEmpty else { continue }
            return KeyDetails.Value(text: text, citation: page.citation, boxes: boxes)
        }
        return nil
    }

    /// Whether `range` is only part of a longer number: a decimal point or a
    /// thousands comma joins it to digits on one side ("56" in "7.56", "1" in
    /// "1,500"). A whole-word match alone would take it, since neither mark
    /// is a letter or a digit.
    static func isInsideANumber(_ range: Range<Int>, in text: String) -> Bool {
        let units = Array(text.utf16)
        func isDigit(_ index: Int) -> Bool { index >= 0 && index < units.count && (48...57).contains(units[index]) }
        func isJoin(_ index: Int) -> Bool { index >= 0 && index < units.count && (units[index] == 46 || units[index] == 44) }
        let before = range.lowerBound - 1, after = range.upperBound
        return (isJoin(before) && isDigit(before - 1) && isDigit(range.lowerBound))
            || (isJoin(after) && isDigit(after + 1) && isDigit(range.upperBound - 1))
    }
}
