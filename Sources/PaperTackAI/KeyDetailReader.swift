import Foundation
import PaperTackCore

/// Details read off a receipt, an invoice or a business card, each found in
/// the document's own text.
public struct KeyDetails: Hashable, Sendable {
    public struct Value: Hashable, Sendable {
        /// As the page writes it: the model's value where the page has it
        /// word for word, or the page's amount or date that means what the
        /// model's rewritten one does.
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
/// looked for on the pages the model was shown (`DetailMatching`): as whole
/// words, or, for an amount or a date the model rewrote ("5.80" for a printed
/// "5,80"), as the one amount or date there that means the same. What is
/// shown is the page's own writing, never the model's, so a value the page
/// does not have is dropped, however likely it looks.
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
        guard let given = read.compactMap(\.kind).first else { return nil }
        let shown = Set(first.map(\.label))
        let pages = document.pages.filter { shown.contains($0.number) }
        // The model calls some invoices receipts; the page's own words say.
        let kind = given == .receipt && Self.looksLikeAnInvoice(pages) ? DetailKind.invoice : given
        var values: [DetailField: KeyDetails.Value] = [:]
        for raw in read where raw.kind == given {
            for field in kind.fields where values[field] == nil {
                for value in Self.candidates(for: field, in: raw.values) {
                    if let found = Self.find(value, field: field, on: pages, language: language) {
                        values[field] = found
                        break
                    }
                }
            }
        }
        return values.isEmpty ? nil : KeyDetails(kind: kind, values: values)
    }

    /// Whether a page the model called a receipt is an invoice by its own
    /// words: at least two of an invoice's number ("Facture n° FA-077",
    /// "Factura n.º IV-0912", "Folio: FLP-0421", "Invoice #MS-7781"), a due
    /// date ("Échéance : 11/04/2026", "Vencimiento: …", "Due date: …") and
    /// who it is billed to ("Bill to", "Facturé à", "Facturar a", "Client :",
    /// "Cliente:"). Apple's model read French and Spanish invoices as
    /// receipts unless "FACTURE" or "FACTURA" stood alone on a line, and
    /// they lost their number and due date (PM, 2026-12-07). The values it
    /// gave are still each looked for on the page. A shop's receipt has at
    /// most one of the three; a simplified invoice ("Factura simplificada")
    /// and a ticket's number are a receipt's.
    static func looksLikeAnInvoice(_ pages: [DocumentText.Page]) -> Bool {
        let lines = pages.flatMap { $0.layout.text.split(whereSeparator: \.isNewline) }.map { DetailMatching.foldedText(String($0)) }
        func has(_ pattern: String, in line: String) -> Bool { line.range(of: pattern, options: .regularExpression) != nil }
        let number = lines.contains { line in
            has(#"\b(?:invoice|facture|factura|folio)\b.*\d"#, in: line) && !has(#"simplifi|ticket|\brecu\b|recibo|receipt"#, in: line)
        }
        let due = lines.contains { line in
            has(#"\b(?:echeance|vencimiento|vence|due|payable|limite)\b"#, in: line) && !DetailMatching.dateSpans(in: line).isEmpty
        }
        let customer = lines.contains { line in
            has(#"^\s*(?:bill(?:ed)? to|invoice to|sold to|facture a|facturer a|facturar a)\b"#, in: line)
                || has(#"^\s*(?:client|cliente|customer|destinataire)\s*:"#, in: line)
        }
        return [number, due, customer].filter { $0 }.count >= 2
    }

    /// What the model gave that may be `field`: its own answer first, then
    /// the field it is often put under instead. Apple's model put an
    /// invoice's sender under the shop and its customer under the supplier,
    /// on 6 of 6 invoices, and a card's web address under the address
    /// (2026-12-07). Each is still looked for on the page and checked for
    /// the field's shape, so the customer after "Bill to" and a web address
    /// as an address are still dropped.
    static func candidates(for field: DetailField, in values: [DetailField: String]) -> [String] {
        let instead: [DetailField: [DetailField]] = [.supplier: [.merchant], .merchant: [.supplier], .website: [.address]]
        return ([field] + (instead[field] ?? [])).compactMap { values[$0] }
    }

    /// `value` for `field` on one of `pages`, the first page that has it,
    /// with the page's own writing of it and its boxes there; nil when no
    /// page has it.
    static func find(_ value: String, field: DetailField, on pages: [DocumentText.Page], language: Locale) -> KeyDetails.Value? {
        for page in pages {
            guard let found = DetailMatching.find(value, field: field, on: page, language: language, withCurrency: true) else { continue }
            let boxes = page.layout.boxes(for: found.range)
            guard !boxes.isEmpty else { continue }
            return KeyDetails.Value(text: found.text, citation: page.citation, boxes: boxes)
        }
        return nil
    }
}
