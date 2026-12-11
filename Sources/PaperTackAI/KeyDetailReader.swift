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
    /// True when a receipt or an invoice seems to be in another language
    /// than English, French or Spanish. Key Details is checked for those
    /// three: on such a paper a row is shown only where its label is made of
    /// words they share, so rows may be missing, and `values` may be empty.
    /// The screen says so. It is a hint and may be wrong. One row depends
    /// on it: the Date's label is held to known words only on such a paper
    /// (PM, 2026-12-10). Never set for a business card.
    public var seemsToBeInAnotherLanguage = false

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
        // What the pages write is read in the paper's language where the
        // device is sure of it; the model is still asked in `language`.
        let paper = PaperLanguage.read(pages)
        let written = PaperLanguage.locale(for: paper, asked: language)
        // Whether the paper seems to be in another language than the three
        // the checks are written for: the screen says so, and a Date's
        // label is then held to words known here.
        let foreign = PaperLanguage.seemsOther(pages)
        // The model calls some invoices receipts, and a till's receipt an
        // invoice when it prints "Invoice #"; the page's own words say.
        let kind = Self.kind(given, on: pages)
        var values: [DetailField: KeyDetails.Value] = [:]
        for raw in read where raw.kind == given {
            // The sender is told apart from the customer by the page, not
            // by which field the model put each under.
            for field in [DetailField.supplier, .merchant] where kind.fields.contains(field) && values[field] == nil {
                values[field] = Self.sender(for: field, in: raw.values, on: pages, language: written)
            }
            for field in kind.fields where values[field] == nil && field != .supplier && field != .merchant {
                for value in Self.candidates(for: field, in: raw.values) {
                    if let found = Self.find(value, field: field, on: pages, language: written, foreign: foreign) {
                        values[field] = found
                        break
                    }
                }
            }
        }
        if kind != .businessCard, foreign {
            return KeyDetails(kind: kind, values: values, seemsToBeInAnotherLanguage: true)
        }
        return values.isEmpty ? nil : KeyDetails(kind: kind, values: values)
    }

    /// Whether a page the model called a receipt is an invoice by its own
    /// words. Apple's model read French and Spanish invoices as receipts
    /// unless "FACTURE" or "FACTURA" stood alone on a line, and they lost
    /// their number and due date (PM, 2026-12-07).
    ///
    /// A wrong row shown is worse than a right one dropped, so the bar is
    /// high and every part of it must hold:
    /// - Nothing shows the paper was paid at a till: cash handed over,
    ///   change given, a card's masked number or approval.
    /// - The page says it is still to be paid: a date to pay by on a line
    ///   that names it ("Échéance : 07/05/2026", "Vence: 21/04/2026",
    ///   "Payable avant le 2 mai 2026") or payment terms ("Net 30", "Payment
    ///   terms: 30 days", "Payable à réception", "Due on receipt"). A date
    ///   to return or exchange goods by is neither, nor is the day a
    ///   warranty, a coupon, points or a tax authority's code runs out.
    /// - It carries an invoice's number on a line that calls it one
    ///   ("Facture n° ML-2026-044", "Invoice no. NE-30218"), is headed by a
    ///   line that is only the paper's name ("FACTURA", "FACTURE",
    ///   "INVOICE"), or says who it is billed to ("Bill to", "Facturé à",
    ///   "Facturar a", a Mexican invoice's "Receptor:" with a name).
    ///
    /// A till's ticket can be headed "FACTURA" or "INVOICE" too, and a
    /// "Factura simplificada" is one: the first two parts keep those out.
    ///
    /// The first form of this rule (`cf416d2`, taken out in `35157c3`) took
    /// any two of a number, a due word beside a date and a customer line. With
    /// Apple's model it showed six till receipts as invoices: a return-by or
    /// exchange-by date as the Due date, a member's number or a ticket's
    /// Folio as the Invoice number (QA (3), 2026-12-09). So a "Folio" alone,
    /// a "Customer:" or "Client :" line and a "date limite" are no signs
    /// here; a ticket's customer is a till's placeholder or a member.
    static func looksLikeAnInvoice(_ pages: [DocumentText.Page]) -> Bool {
        let lines = foldedLines(pages)
        guard !wasPaidAtATill(lines), isStillToBePaid(lines) else { return false }
        // The number's line, or a heading that is only the paper's name:
        // "FACTURA" over a "Folio:" line (QA (3), 2026-12-10). "Factura
        // simplificada" and "Facture simplifiée" are a till's.
        let number = lines.contains { line in
            has(#"\b(?:invoice|facture|factura)\b.*\d"#, in: line) && !has(#"simplifi|ticket|\brecu\b|recibo|receipt"#, in: line)
                || has(#"^[\s\W]*(?:invoice|facture|factura)[\s\W]*$"#, in: line)
        }
        // "Receptor: PUBLICO EN GENERAL" is a till's placeholder.
        let billedTo = lines.contains { line in
            has(#"^\s*(?:bill(?:ed)? to|invoice to|invoiced to|facture a|facturer a|facturar a|facturado a)\b"#, in: line)
                || has(#"^\s*receptor\s*:\s*(?!publico en general)\S"#, in: line)
        }
        return number || billedTo
    }

    /// The kind the paper is shown as. The model's, but for two cases the
    /// page settles: a receipt that passes the invoice's bar is an invoice,
    /// and an invoice that was paid at a till, with nothing left to pay, is
    /// a receipt. Apple's model called a restaurant's bill an invoice for
    /// its "Invoice # 20417" line and gave the card's line as the supplier
    /// (2026-12-10); as a receipt it shows the restaurant, the date, the
    /// total and the tax.
    static func kind(_ given: DetailKind, on pages: [DocumentText.Page]) -> DetailKind {
        switch given {
        case .receipt:
            return looksLikeAnInvoice(pages) ? .invoice : .receipt
        case .invoice:
            let lines = foldedLines(pages)
            return wasPaidAtATill(lines) && !isStillToBePaid(lines) ? .receipt : .invoice
        default:
            return given
        }
    }

    private static func foldedLines(_ pages: [DocumentText.Page]) -> [String] {
        pages.flatMap { $0.layout.text.split(whereSeparator: \.isNewline) }.map { DetailMatching.foldedText(String($0)) }
    }

    private static func has(_ pattern: String, in line: String) -> Bool { line.range(of: pattern, options: .regularExpression) != nil }

    /// Cash handed over, change given, a card's masked number or approval,
    /// or a card's own line with what was paid on it ("Tarjeta 25,00 €",
    /// "Carte bancaire 5,50 €", "VISA 7.56"): nothing but the card's name
    /// and the amount, so not "Tarjeta regalo 25,00" or "Card fee 2.00".
    static func wasPaidAtATill(_ lines: [String]) -> Bool {
        let tendered = #"(?:\s+(?:due|tendered|given|paid|received|recibido|entregado|rendue?|recue?s?|a rendre))?"#
        let card = #"^\s*(?:(?:credit|debit) card|card|visa|mastercard|amex|maestro|tarjeta(?: de (?:credito|debito))?|carte(?: bancaire| bleue)?|cb)\b"#
        return lines.contains { line in
            // "Efectivo Bs 50.00", "Cash USD 20.00": a currency's letters may
            // stand before the figure; "Cambio de aceite 450.00" is a job.
            has(#"^\s*(?:cash|change|efectivo|cambio|su cambio|especes|rendu|monnaie)\b"# + tendered
                + #"\s*[:.]?\s*(?:[a-z]{1,3}\b\.?\s*)?[^a-z]*\d"#, in: line)
                || has(card + #"[^a-z]*\d[.,]\d{2}[^a-z]*$"#, in: line)
                || DetailMatching.isACardLine(line)
                || has(#"\b(?:approved|aprobad[oa]|approuvee?|paye (?:cb|carte|especes|par carte)|pagado con tarjeta)\b"#, in: line)
        }
    }

    /// A date to pay by on a line that names it, or payment terms, "payable
    /// on receipt" among them; never a date to return or exchange goods by,
    /// nor the day something else runs out: a warranty, a coupon, an offer,
    /// points, or the code a tax authority gives a ticket ("Garantía vence:
    /// 12/04/2027", Argentina's "Vencimiento CAE: 25/04/2026").
    static func isStillToBePaid(_ lines: [String]) -> Bool {
        let returns = #"\b(?:returns?|refunds?|exchanges?|retours?|echanges?|rembourse\w*|devoluci\w+|reembolsos?|cambios?)\b"#
        let expiry = #"\b(?:garanti\w*|warranty|guarantee|cupon\w*|coupon\w*|promo\w*|ofertas?|offers?|offres?|puntos|points|cae|caea|cai|timbrado)\b"#
        return lines.contains { line in
            guard !has(returns, in: line), !has(expiry, in: line) else { return false }
            // "Payable à réception", "Due on receipt", "Pago a la recepción
            // de la factura": to be paid when the invoice arrives.
            if has(#"\b(?:due|payable) (?:up)?on receipt\b"#, in: line)
                || has(#"\b(?:payable|paiement|a regler|reglement) (?:a|des) (?:la )?reception\b"#, in: line)
                || has(#"\b(?:pago|pagadero|pagar) a la recepcion\b"#, in: line) { return true }
            let payBy = has(#"\b(?:echeance|vencimiento|vence|due|payable)\b"#, in: line)
                || has(#"\blimite de (?:pago|paiement|reglement)\b"#, in: line)
                || has(#"\b(?:pagar|payer|regler|pay) (?:antes|avant|by|before)\b"#, in: line)
            if payBy, !DetailMatching.dateSpans(in: line).isEmpty { return true }
            // Payment terms: "Terms: Net 30", "Please pay within 30 days",
            // "Paiement à 30 jours", "A pagar en 30 días".
            return has(#"\bnet\s?\d{1,3}\b"#, in: line)
                || has(#"\b(?:pay|payable|payment|paiement|payer|regler|reglement|pago|pagar|terms|conditions|condiciones)\b.*\b\d{1,3}\s+(?:days|jours|dias)\b"#, in: line)
        }
    }

    /// The paper's sender, for the Supplier of an invoice or the Merchant of
    /// a receipt, from the names the model gives. Apple's model nearly
    /// always names both of an invoice's parties, one as its "merchant" and
    /// one as its "supplier": on 44 invoices the merchant was the sender on
    /// 39 and the customer on 4 (a tradesman billing a bakery, a bookshop, a
    /// surgery; 2026-12-10). Neither field can be trusted alone, so:
    /// - one name alone, or the same name twice, is shown as it always was;
    /// - of two, a name on a sender's line ("From:", "Emisor:",
    ///   "Fournisseur :") is the sender;
    /// - of two, when one is on a customer's line the other is the sender;
    /// - of two, when a customer's line says one without having it word for
    ///   word (the model wrote "Marlowe & Finch Ltd" for "Bill to: Marlow &
    ///   Finch Ltd"), that one is the customer and is never shown, and the
    ///   other is the sender where the page writes it above that line.
    ///   Under the line it may be the customer's own firm or address;
    /// - two names with nothing on the page to settle it give no Supplier.
    ///   That includes a second name that is not on the page at all: on a
    ///   Portuguese invoice the model misspelt the sender, and the name left
    ///   over was the customer's.
    /// A receipt is one party's paper, and there the model's merchant was
    /// the shop on 32 of 32: unsettled, the Merchant is the model's
    /// merchant, and never its supplier.
    /// A wrong name shown is worse than none.
    static func sender(for field: DetailField, in given: [DetailField: String], on pages: [DocumentText.Page],
                       language: Locale) -> KeyDetails.Value? {
        // A card's line is no party's name (the model gave one as a
        // supplier): it does not count as a second name.
        var names: [String] = []
        for name in [given[.merchant], given[.supplier]].compactMap({ $0 })
        where !DetailMatching.isACardLine(name) && !names.contains(where: { DetailMatching.foldedText($0) == DetailMatching.foldedText(name) }) {
            names.append(name)
        }
        func shown(_ name: String) -> KeyDetails.Value? { find(name, field: field, on: pages, language: language) }
        guard names.count == 2 else { return names.first.flatMap(shown) }
        if let sender = names.first(where: { name in pages.contains { DetailMatching.isOnASendersLine(name, on: $0) } }), let value = shown(sender) {
            return value
        }
        let customers = names.filter { name in pages.contains { DetailMatching.isOnACustomersLine(name, on: $0) } }
        if customers.count == 1, let other = names.first(where: { $0 != customers[0] }) { return shown(other) }
        // The model misspells names. A customer's line that says every word
        // of one name, or is a letter off a name the page does not have,
        // names the customer all the same.
        var customer: String?
        if customers.isEmpty {
            func line(_ name: String, on page: DocumentText.Page) -> Int? {
                let written = pages.contains { DetailMatching.isWritten(name, on: $0) }
                return DetailMatching.customersLine(nearly: name, on: page, lettersMayDiffer: !written)
            }
            for page in pages {
                let near = names.compactMap { name in line(name, on: page).map { (name: name, line: $0) } }
                guard near.count == 1, let other = names.first(where: { $0 != near[0].name }) else { continue }
                customer = near[0].name
                guard let found = DetailMatching.find(other, field: field, on: page, language: language, withCurrency: true),
                      found.range.upperBound <= near[0].line else { continue }
                let boxes = page.layout.boxes(for: found.range)
                if !boxes.isEmpty { return KeyDetails.Value(text: found.text, citation: page.citation, boxes: boxes) }
            }
        }
        // Unsettled: no Supplier; a receipt keeps the shop the model named,
        // unless a customer's line nearly says that name.
        return field == .merchant ? given[.merchant].flatMap { names.contains($0) && $0 != customer ? shown($0) : nil } : nil
    }

    /// What the model gave that may be `field`: its own answer first, then
    /// the field it is often put under instead. A card's web address comes
    /// under the address (2026-12-07). Each is still looked for on the page
    /// and checked for the field's shape, so a web address as an address is
    /// still dropped.
    ///
    /// The Supplier is the exception: the model's merchant is tried before
    /// its supplier. Apple's model puts an invoice's sender under the shop
    /// and its customer under the supplier: on 6 of 6 invoices on
    /// 2026-12-07, and on QA (3)'s unseen papers the merchant was the sender
    /// 20 times of 20 and the supplier the customer 19 times of 20
    /// (2026-12-10). The customer was kept out only where the page labels it
    /// with words known here ("Bill to", "Receptor"); with the merchant
    /// first no label is needed. A merchant that sits on a customer's line
    /// is still ruled out, and the model's supplier is then tried.
    static func candidates(for field: DetailField, in values: [DetailField: String]) -> [String] {
        let order: [DetailField: [DetailField]] = [.supplier: [.merchant, .supplier], .merchant: [.merchant, .supplier],
                                                   .website: [.website, .address]]
        return (order[field] ?? [field]).compactMap { values[$0] }
    }

    /// `value` for `field` on one of `pages`, the first page that has it,
    /// with the page's own writing of it and its boxes there; nil when no
    /// page has it.
    static func find(_ value: String, field: DetailField, on pages: [DocumentText.Page], language: Locale,
                     foreign: Bool = true) -> KeyDetails.Value? {
        for page in pages {
            guard let found = DetailMatching.find(value, field: field, on: page, language: language, withCurrency: true, foreign: foreign)
            else { continue }
            let boxes = page.layout.boxes(for: found.range)
            guard !boxes.isEmpty else { continue }
            return KeyDetails.Value(text: found.text, citation: page.citation, boxes: boxes)
        }
        return nil
    }
}
