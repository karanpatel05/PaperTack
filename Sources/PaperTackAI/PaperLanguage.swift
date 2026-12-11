import Foundation
import NaturalLanguage

/// The language a paper is written in, as the device tells it from the
/// pages' own words. The engines are asked in the app's language (English,
/// French or Spanish), which need not be the paper's: a French receipt in an
/// app set to English.
enum PaperLanguage {
    /// The languages Key Details' words and checks are written for.
    static let checked: Set<String> = ["en", "fr", "es"]

    /// How sure the device must be of a paper's language before a page is
    /// read in it and not in the language asked for.
    static let sure = 0.5

    /// Common words of English, French and Spanish that the languages
    /// nearest them (Italian, Portuguese, German, Dutch) do not write the
    /// same way: two of them on a page and it is taken for one of ours.
    static let markers: Set<String> = [
        "the", "and", "for", "with", "thank", "you", "your", "tax", "due", "invoice", "receipt", "cash", "change", "card", "paid", "subtotal",
        "amount", "bill", "customer", "street", "road", "price", "order", "please", "terms", "days", "balance", "sales", "date", "payment",
        "les", "des", "et", "pour", "votre", "merci", "facture", "recu", "tva", "montant", "especes", "carte", "paye", "prix", "rue",
        "echeance", "avant", "sous-total", "ttc", "tps", "tvq", "avec", "payer",
        "los", "las", "y", "su", "gracias", "factura", "importe", "efectivo", "tarjeta", "pagado", "precio", "calle", "fecha",
        "vencimiento", "pagar", "con", "numero", "cambio",
    ]

    /// Whether a paper seems to be in another language than the three the
    /// checks are written for: most of its letters are in another script, or
    /// the device reads it as another language with a chance of one half and
    /// it carries fewer than two of `markers`. It chooses whether the
    /// screen says so, and one thing more: on such a paper a Date's label
    /// is held to known words, as its amounts and numbers are on every
    /// paper (PM, 2026-12-10, on QA (3)'s unseen papers: 10 of 10 foreign
    /// ones flagged, 1 of 96 others). The device's reading alone would not
    /// do: it takes a short English till receipt (a shop's name in
    /// capitals, an address, a few items) for Indonesian. And two marker
    /// words make any paper one of ours: an Italian invoice that also
    /// prints "Thank you" is not flagged, and its Date is then read as
    /// before the rule.
    static func seemsOther(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard !letters.isEmpty else { return false }
        let latin = letters.filter { $0.value < 0x250 || (0x1E00...0x1EFF).contains($0.value) }
        if latin.count * 2 < letters.count { return true }
        let cleaned = text.split(whereSeparator: \.isNewline).filter { $0.contains(where: \.isLetter) }
            .map { $0.lowercased().filter { !$0.isNumber } }.joined(separator: "\n")
        let reading = read(cleaned)
        guard let top = reading.top, !checked.contains(top), reading.chance >= sure else { return false }
        let words = Set(DetailMatching.foldedText(text).split(whereSeparator: { !($0.isLetter || $0 == "-") }).map(String.init))
        return words.intersection(markers).count < 2
    }

    static func seemsOther(_ pages: [DocumentText.Page]) -> Bool {
        seemsOther(pages.map(\.layout.text).joined(separator: "\n"))
    }

    struct Reading: Equatable {
        /// The likeliest language's code ("fr"); nil when the device cannot
        /// tell at all.
        let top: String?
        /// How likely the device holds it, 0 to 1.
        let chance: Double
        /// How likely the text is in one of the checked languages: their
        /// chances together.
        let checkedShare: Double
    }

    static func read(_ text: String) -> Reading {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 6)
        let top = hypotheses.max { $0.value < $1.value }
        let share = hypotheses.filter { checked.contains($0.key.rawValue) }.reduce(0) { $0 + $1.value }
        return Reading(top: top?.key.rawValue, chance: top?.value ?? 0, checkedShare: share)
    }

    static func read(_ pages: [DocumentText.Page]) -> Reading {
        read(pages.map(\.layout.text).joined(separator: "\n"))
    }

    /// The language a page's amounts and dates are read in: the paper's own
    /// when the device is sure of it and it is another of the checked
    /// languages than the one asked for; else the language asked for, as it
    /// is, with its region ("en_US" reads 04/05 month first). "1.234" is
    /// 1234 on a Spanish invoice whatever language the app is in: read the
    /// English way it looked smaller than "950,00", and the check that
    /// drops a total with a larger one after it did not fire.
    static func locale(for reading: Reading, asked: Locale) -> Locale {
        guard let top = reading.top, checked.contains(top), reading.chance >= sure,
              top != asked.language.languageCode?.identifier else { return asked }
        return Locale(identifier: top)
    }
}
