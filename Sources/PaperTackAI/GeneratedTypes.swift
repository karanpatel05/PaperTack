#if canImport(FoundationModels)
import Foundation
import FoundationModels
import PaperTackCore

// The shapes Apple's model answers in (guided generation): it fills these in
// rather than writing free text, so what comes back can always be read. The
// engines then check every part of it against the text.

@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedSummary {
    @Guide(description: "The main points, most important first", .maximumCount(7))
    var points: [GeneratedPoint]
}

@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedPoint {
    @Guide(description: "One short, plain sentence stating a point from the text")
    var text: String
    // At most four: the 26.x model once listed one page over and over until
    // its answer was cut (QA (2), 2026-12-07: "parts": [18, 18, 18, …]).
    @Guide(description: "The numbers in brackets of the parts this point comes from", .maximumCount(4))
    var parts: [Int]
}

@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedAnswer {
    @Guide(description: "Whether the text answers the question")
    var answered: Bool
    @Guide(description: "The answer, from the text only; empty when the text does not answer")
    var answer: String
    @Guide(description: "The numbers in brackets of the pages the answer comes from")
    var pages: [Int]
}

@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedName {
    @Guide(description: "What kind of document this is, in two or three words")
    var kind: String
    @Guide(description: "A short title in the document's own words and language, at most eight words")
    var title: String
}

@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedDetails {
    @Guide(description: "What the document is", .anyOf(["receipt", "invoice", "businessCard", "other"]))
    var kind: String
    @Guide(description: "The shop or business on a receipt, exactly as written")
    var merchant: String?
    @Guide(description: "The business that sent an invoice, exactly as written")
    var supplier: String?
    @Guide(description: "The invoice number, exactly as written")
    var invoiceNumber: String?
    @Guide(description: "The date of the receipt or invoice, exactly as written")
    var date: String?
    @Guide(description: "When an invoice must be paid, exactly as written")
    var dueDate: String?
    @Guide(description: "The total to pay, exactly as written, without the currency")
    var total: String?
    @Guide(description: "The tax amount, exactly as written")
    var tax: String?
    @Guide(description: "The currency symbol or code as written")
    var currency: String?
    @Guide(description: "The person's name on a business card, exactly as written")
    var name: String?
    @Guide(description: "The company on a business card, exactly as written")
    var company: String?
    @Guide(description: "A phone number, exactly as written")
    var phone: String?
    @Guide(description: "An email address, exactly as written")
    var email: String?
    @Guide(description: "A postal address, exactly as written")
    var address: String?
    @Guide(description: "A website, exactly as written")
    var website: String?

    var fields: [DetailField: String?] {
        [.merchant: merchant, .supplier: supplier, .invoiceNumber: invoiceNumber, .date: date, .dueDate: dueDate,
         .total: total, .tax: tax, .currency: currency, .name: name, .company: company, .phone: phone,
         .email: email, .address: address, .website: website]
    }
}
#endif
