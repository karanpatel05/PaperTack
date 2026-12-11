import Foundation
import PaperTackCore

/// Where on a page a value the model read is written, and how the page
/// writes it.
///
/// The model is asked to copy each value character for character, and often
/// does not: a printed "5,80" comes back "5.80", "1.234,56" comes back
/// "1234.56", "14/03/2026" comes back "2026-03-14". Such a value is not on the
/// page as given, yet the page has it. So an amount or a date that is not on
/// the page word for word is compared, by what it means, with the amounts or
/// dates the page does write, and the one that means the same is taken: **its
/// span, written as the page writes it, is what is shown.** The model's own
/// spelling never is, so every value shown is the page's.
///
/// Nothing is guessed. A reading that could mean two things (a "1,500" that
/// is fifteen hundred in English and one and a half in French, a "03/04/2026"
/// that is March or April) takes the document's language's meaning, or none
/// where the language does not settle it. When the page writes the value in
/// two different ways, it is dropped.
enum DetailMatching {
    /// What a found value is: its span of the page's search text
    /// (`PageSearchText.folded`) and the page's own words there.
    struct Found: Equatable {
        let range: Range<Int>
        let text: String
    }

    /// `value` for `field` on a page: as whole words, or, for an amount or a
    /// date, by what it means. The span is then narrowed to the field's
    /// shape (the amount alone, the date without its time) and checked
    /// against it (an email has an "@", a phone enough digits).
    ///
    /// `withCurrency` takes an amount with the currency the page prints
    /// right beside it ("$12.56", "2,75 €"), as the reader shows it.
    ///
    /// `foreign` says the paper seems to be in another language than
    /// English, French or Spanish (`PaperLanguage.seemsOther`): only then
    /// is a Date's label held to known words. A caller that does not say is
    /// held to the stricter rule.
    static func find(_ value: String, field: DetailField, on page: DocumentText.Page, language: Locale,
                     withCurrency: Bool = false, foreign: Bool = true) -> Found? {
        let search = page.layout.searchText
        let folded = search.folded
        let lines = PageLines(layout: page.layout, search: search)
        // The page's dates, each read on its own line.
        let dates = field == .date || field == .dueDate ? lines.dates(in: folded) : []
        let isAmount = field == .total || field == .tax
        let lineStarts = Set(lines.lines.map(\.start))
        var candidates: [Range<Int>] = []
        if let query = PageSearchQuery(EngineSupport.tidy(value)) {
            // A currency symbol touches its amount ("£7.25"): not a whole word.
            let symbol = !value.contains(where: { $0.isLetter || $0.isNumber })
            candidates = search.ranges(of: query, options: symbol ? [] : [.wholeWords]).filter { range in
                !isInsideANumber(range, in: folded) && !(isAmount && isAThousandsGroup(range, in: folded, lineStarts: lineStarts))
            }
        }
        if candidates.isEmpty {
            switch field {
            case .total, .tax: candidates = amountSpans(meaning: value, in: folded, language: language, lineStarts: lineStarts)
            case .date, .dueDate: candidates = dateMatches(meaning: value, among: dates, in: folded, language: language)
            case .currency: candidates = currencySpan(meaning: value, in: search).map { [$0] } ?? []
            default: break
            }
        }
        // A name the page puts on a customer's line is never the shop or
        // the supplier, wherever else the page writes it again: no row is
        // shown for it (PM, 2026-12-10: a wrong value shown is a blocker).
        if field == .merchant || field == .supplier,
           candidates.contains(where: { isBilledTo($0, in: folded, sellerOnly: true) || lines.isOnACustomersLine($0) }) {
            return nil
        }
        // The first place the page writes it that has the field's shape: a
        // total written on the subtotal's line and again on the total's is
        // the total's.
        var found: Range<Int>?
        // The amounts the value matched under another label than its field's.
        var unlabelled: [Range<Int>] = []
        for candidate in candidates {
            guard let shaped = shaped(candidate, field: field, in: folded, language: language, value: value, dates: dates) else { continue }
            if lines.labelFits(field, before: shaped, foreign: foreign),
               // Where the page's lines can't be read: the words just before.
               !(field == .total && lines.lines.isEmpty && isBeforeTax(shaped, in: folded)) {
                found = shaped
                break
            }
            unlabelled.append(shaped)
        }
        if field == .total { found = lines.total(found, given: unlabelled, in: folded, language: language) }
        // A total the page's own lines put forward is held to the same rule
        // as one the model gave: a label made of words known here.
        if field == .total, let total = found, !lines.labelIsKnown(before: total, amount: true) { found = nil }
        if withCurrency, isAmount, let amount = found { found = withItsCurrency(amount, in: folded, line: lines.span(of: amount)) }
        return found.map { Found(range: $0, text: originalText(of: $0, in: page.layout, search: search)) }
    }

    // MARK: - Shapes

    /// `range` narrowed to what `field` holds, or nil when it holds none:
    /// an amount to its number, a date to the date in it; an email must have
    /// an "@", a phone at least six digits, an address a space and more than
    /// a web address; a business or a person must not be the customer an
    /// invoice is billed to.
    static func shaped(_ range: Range<Int>, field: DetailField, in folded: String, language: Locale,
                       value: String, dates: [DateReading]) -> Range<Int>? {
        let text = substring(folded, range)
        switch field {
        case .total, .tax:
            // The amount alone, without a label or currency ("TOTAL £7.25");
            // of several, the last, as a line ends with its amount ("VAT 20% 1.26").
            guard let amount = numberSpans(in: text).last(where: { language.value(of: substring(text, $0)) != nil }) else { return nil }
            let narrowed = (range.lowerBound + amount.lowerBound)..<(range.lowerBound + amount.upperBound)
            // Written as money, and not nothing: never an article number, a
            // day count, a percentage or an item count ("TVA non applicable,
            // art. 293 B du CGI" gave a tax of 293; "A pagar en 30 días" a
            // total of 30), and never 0,00 (QA (2), 2026-12-07).
            guard isMoney(narrowed, in: folded),
                  language.value(of: substring(folded, narrowed)).map({ $0 != 0 }) ?? false else { return nil }
            return narrowed
        case .date, .dueDate:
            // The page's date here, whole and alone: without its time or
            // the words around it ("14/03/2026 09:05"), and never a part of
            // it ("8 avr. 26" is not "avr. 26", nor "8 avr."). It is a date
            // the page writes on one line, which the value touches and
            // means. Words alone are no date.
            let given = dateSpans(in: foldedText(value)).first
            let touching = dates.filter { $0.range.overlaps(range) }
            guard !touching.isEmpty else {
                // No date is read here. A document's date written in a way
                // not known here is kept if it has a figure, as before; one
                // in a known form that its line does not bear out ("2 may"
                // in "a late fee of 2 may apply") is not. A due date must be
                // a calendar date read here: a payment term ("14 days", "15
                // días") gives none, and no day is worked out from one.
                return field == .date && given == nil && text.contains(where: \.isNumber) ? range : nil
            }
            guard let given else { return nil }
            return touching.first { agree(given, $0, language: language) }?.range
        case .email:
            return text.contains("@") ? range : nil
        case .phone:
            return text.filter(\.isNumber).count >= 6 ? range : nil
        case .address:
            return text.contains(" ") && !text.contains("@") && !looksLikeAWebAddress(text) ? range : nil
        case .website:
            return !text.contains("@") && text.contains(".") ? range : nil
        case .merchant, .supplier, .company, .name:
            // Not who the paper is billed to, and not a card's line: Apple's
            // model gave "MASTERCARD **** 3305 AUTH 91K204" as the supplier
            // of a restaurant's bill (2026-12-10).
            return isBilledTo(range, in: folded, sellerOnly: field == .merchant || field == .supplier) || isACardLine(text) ? nil : range
        case .currency:
            // A symbol, a three-letter code or a currency's name; not other
            // words or figures.
            let letters = text.filter(\.isLetter)
            let isSymbol = letters.isEmpty && !text.contains(where: \.isNumber) && !text.isEmpty
            return isSymbol || letters.count == 3 && letters == text || currencies.contains { $0.contains(text) } ? range : nil
        case .invoiceNumber:
            return text.contains(where: \.isNumber) ? range : nil
        }
    }

    /// Whether the text holds a payment card's masked number ("**** 3305",
    /// "XXXX-XXXX-XXXX-2291"): a line a till prints, never a name.
    static func isACardLine(_ text: String) -> Bool {
        text.range(of: #"(?:\*{2,}|x{4,})[\s-]*\d{4}\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Whether the words just before `range` say it is an amount before tax
    /// or a part of the total: "Subtotal", "Sous-total", "Base imponible",
    /// "Total HT", as find folds them.
    static func isBeforeTax(_ range: Range<Int>, in folded: String) -> Bool {
        let before = substring(folded, max(0, range.lowerBound - 32)..<range.lowerBound)
        let words = before.trimmingCharacters(in: CharacterSet(charactersIn: " :-–—\t€$£")).split(separator: " ").map(String.init)
        guard let last = words.last else { return false }
        let lastTwo = words.suffix(2).joined(separator: " ")
        return ["subtotal", "sub-total", "sous-total", "ht", "h.t.", "base"].contains(last)
            || ["sub total", "sous total", "base imponible"].contains(lastTwo)
    }

    // MARK: - Known label words

    /// The rows whose checks are word lists: shown only under a label made
    /// of words known here. A Total, a Tax, an Invoice number and a Due
    /// date on every paper: their labels are a closed class. A Date only on
    /// a paper that seems to be in another language (`find`'s `foreign`):
    /// in our own three languages a date's label is an open class ("Dropped
    /// off", "Entrada", "Date du don"), and QA (3)'s unseen papers lost
    /// right dates to it (2026-12-10); the hint flagged 10 of its 10 foreign
    /// papers and 1 of its 96 others.
    static let guardedFields: Set<DetailField> = [.total, .tax, .date, .dueDate, .invoiceNumber]

    /// The words a label may be made of, in English, French and Spanish, as
    /// find folds them. Built by kind of word, not paper by paper, so that a
    /// count of rows lost on unseen papers means something:
    /// 1. every word the reader's own checks already read on such lines:
    ///    the labels of a total, a tax and a due date, the words for an
    ///    amount before tax, an inclusion, a tip, a discount, a return, a
    ///    number's holder, an invoice, a customer, a payer and a sender, and
    ///    the months;
    /// 2. what goes with a number: "n°", "no.", "ref.", "code";
    /// 3. the weekdays, whole and short;
    /// 4. the three languages' small words: articles, prepositions,
    ///    conjunctions, possessives;
    /// 5. the words of paying and of a paper's own kind that stand beside
    ///    those labels: amount, balance, paid, net, service, shipping,
    ///    deposit, cash, card, items, invoice, receipt, order, issued, and
    ///    the currencies' names and codes.
    /// A word of another language is in none of them, whatever it means.
    static let knownLabelWords: Set<String> = {
        var words = Set<String>()
        for field in [DetailField.total, .tax, .dueDate] { words.formUnion(labels[field] ?? []) }
        for set in [PageLines.dateLabels, PageLines.returnWords, PageLines.holderWords, PageLines.invoiceWords, PageLines.taxWords,
                    PageLines.inclusion, PageLines.tips, PageLines.discounts, PageLines.notATotal, shortMonths] { words.formUnion(set) }
        for label in customerLabels + payerLabels + senderLabels { words.formUnion(label.split(separator: " ").map(String.init)) }
        words.formUnion(months.keys)
        words.formUnion([
            // Before tax, and the final amount, as the total's checks read them.
            "subtotal", "sub-total", "sous-total", "ht", "hors", "sin", "excl", "excluding", "exclusive", "pretax", "pre-tax", "before", "base",
            "imponible", "netto", "avant", "antes", "apres", "despues", "after", "ttc", "final", "grand", "overall", "general",
            // With a number.
            "n", "nº", "no", "nro", "num", "numero", "number", "ref", "reference", "referencia", "code", "codigo", "id", "serie", "series",
            // Weekdays.
            "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "mon", "tue", "tues", "wed", "thu", "thur", "thurs",
            "fri", "sat", "sun", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche", "lun", "mer", "jeu", "ven", "sam",
            "dim", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo", "mie", "jue", "vie", "sab", "dom",
            // Small words: English.
            "a", "an", "the", "of", "on", "in", "at", "by", "for", "to", "from", "with", "and", "or", "as", "is", "are", "be", "this", "that",
            "these", "your", "our", "my", "per", "upon", "until", "within", "if", "not", "all",
            // Small words: French.
            "le", "la", "les", "l", "un", "une", "des", "du", "de", "d", "au", "aux", "en", "sur", "par", "pour", "avec", "sans", "et", "ou",
            "est", "sont", "ce", "cette", "ces", "votre", "vos", "notre", "nos", "jusqu", "dans", "sous", "si", "ne", "pas", "tout", "toute",
            "tous", "dont", "plus", "tard",
            // Small words: Spanish.
            "el", "los", "las", "una", "unos", "unas", "del", "al", "por", "para", "con", "y", "o", "e", "u", "es", "son", "este", "esta",
            "estos", "su", "sus", "nuestro", "nuestra", "hasta", "dentro", "todo", "toda", "todos", "mas", "tardar",
            // Paying.
            "amount", "amounts", "montant", "importe", "sum", "suma", "balance", "solde", "saldo", "due", "owed", "owing", "pendiente",
            "restant", "restante", "outstanding", "paid", "paye", "payee", "pagado", "pagada", "payment", "paiement", "pago", "pay", "payer",
            "pagar", "regler", "reglement", "net", "nette", "neto", "neta", "gross", "brut", "brute", "bruto", "rate", "taux", "tasa", "tipo",
            "taxable", "exempt", "exento", "exonere", "standard", "reduced", "reduit", "reducido", "state", "county", "city", "federal",
            "provincial", "local", "sales", "service", "servicio", "charge", "charges", "cargo", "cargos", "fee", "fees", "frais", "shipping",
            "delivery", "livraison", "envio", "entrega", "postage", "port", "handling", "deposit", "acompte", "anticipo", "arrhes", "credit",
            "debit", "credito", "debito", "cash", "especes", "efectivo", "card", "carte", "tarjeta", "cheque", "check", "transfer", "virement",
            "transferencia", "change", "rendu", "cambio", "tendered", "received", "recibido",
            // A paper's own kind, and what it counts.
            "invoice", "invoiced", "facture", "facturation", "factura", "facturacion", "bill", "billing", "statement", "releve", "extracto",
            "estado", "receipt", "recu", "recibo", "ticket", "tique", "order", "commande", "pedido", "purchase", "achat", "compra", "item",
            "items", "article", "articles", "articulo", "articulos", "qty", "quantity", "quantite", "cantidad", "units", "unidades",
            // Dates, and how a paper says where and when it was made out.
            "date", "dated", "fecha", "issue", "issued", "emission", "emise", "emis", "emision", "emitida", "expedicion", "deadline", "latest",
            "fait", "faite", "etabli", "etablie", "signe", "signee", "done", "signed", "made", "out", "hecho", "hecha", "dado", "dada",
            "firmado", "expedido", "expedida",
            // Asking to be paid.
            "please", "kindly", "thank", "thanks", "you", "veuillez", "merci", "prie", "prions", "svp", "favor", "rogamos", "sirvase",
            "gracias",
            // Forms of the paying and issuing verbs above (what was
            // charged or is owed, when a paper was issued, in each gender
            // and number), and the words that say when it is to be paid:
            // "Total charged", "Amount now due", "Emitido el". Closed
            // kinds, after QA (3)'s unseen papers (2026-12-10). The forms
            // of "include" are `PageLines.inclusion`'s.
            "pays", "paying", "charged", "charging", "bills", "invoices", "invoicing", "owe", "owes", "issues", "issuing",
            "payes", "payees", "facturee", "facturees", "dus", "dues", "emises",
            "pagados", "pagadas", "facturada", "facturados", "facturadas", "cobrado", "cobrada", "cobrados", "cobradas", "adeudado",
            "adeudada", "emitido", "emitidos", "emitidas", "expedidos", "expedidas",
            "now", "today", "maintenant", "aujourd", "hui", "jour", "ahora", "hoy", "dia",
            // "Of which": English and Spanish for the French "dont".
            "which", "cual", "cuales",
            // Currencies.
            "dollar", "dollars", "euro", "euros", "pound", "pounds", "sterling", "peso", "pesos", "franc", "francs", "livre", "livres",
            "libra", "libras", "dolar", "dolares", "cad", "usd", "eur", "gbp", "mxn", "chf", "aud",
        ])
        return words
    }()

    /// A currency's letters as a page writes them before an amount, cut
    /// into words as a label is: every currency code in common use ("usd",
    /// "cop", "xof"), every region's own currency symbol ("bs", the "s" of
    /// "S/", "rd$", "q", "rm", "kr"), and the symbols English, French and
    /// Spanish regions give a foreign currency ("us$", "ca$", "mx$"). Built
    /// from the system's lists, not paper by paper: of the 60 codes and
    /// signs QA (3) found lost before an amount (2026-12-10) they give 53.
    /// Then the few short forms people write that the system has under
    /// another ("RMB", "Fr.", "Dhs", "TL"). They are not label words:
    /// `labelIsKnown` lets them through only right before an amount, and
    /// the rest of the label must still be words known here.
    static let currencyMarks: Set<String> = {
        let codes = Locale.commonISOCurrencyCodes
        var symbols = Locale.availableIdentifiers.compactMap { Locale(identifier: $0).currencySymbol }
        for identifier in ["en_US", "en_CA", "en_GB", "en_AU", "fr_FR", "fr_CA", "es_ES", "es_MX", "es_US"] {
            let locale = NSLocale(localeIdentifier: identifier)
            symbols += codes.compactMap { locale.displayName(forKey: .currencySymbol, value: $0) }
        }
        var marks = Set(codes.map { $0.lowercased() })
        for symbol in symbols {
            marks.formUnion(PageLines.words(foldedText(symbol)).filter { $0.contains(where: \.isLetter) })
        }
        marks.formUnion(["rmb", "fr", "sfr", "dhs", "dh", "tl", "lei", "zl", "nt", "tsh", "ush"])
        // More of them, where the system gives a region only a code or a
        // sign in its own script (QA (3), 2026-12-10): the dinars and the
        // riyals, the taka, the shekel, the lev.
        marks.formUnion(["jd", "kd", "bd", "ld", "qr", "ro", "tk", "nis", "din", "лв"])
        return marks
    }()

    /// Whether a label's word is a currency's letters: one of
    /// `currencyMarks`, or a dollar sign with a country's letters on either
    /// side of it, whichever country ("CAD$", "AU$", "S$", "$CA").
    static func isACurrencyMark(_ word: String) -> Bool {
        currencyMarks.contains(word) || word.range(of: #"^(?:[a-z]{1,3}\$|\$[a-z]{1,3})$"#, options: .regularExpression) != nil
    }

    // MARK: - Labels

    /// The words a field's value is labelled with on a page, in English,
    /// French and Spanish, as find folds them. An amount or a date the model
    /// put under a field is kept only where the page labels it so (PM and
    /// QA, 2026-12-07: a base amount given as the total was shown as the
    /// total, since it is on the page).
    static let labels: [DetailField: Set<String>] = [
        .total: ["total", "totale", "ttc", "due", "payer", "pagar", "pay", "importe", "montant", "amount", "suma", "sum"],
        // Canada's too, in English and French (QA (2), 2026-12-07: a Québec
        // receipt's TPS and TVQ were never read as tax).
        .tax: ["tax", "taxe", "taxes", "vat", "tva", "iva", "impuesto", "impuestos", "gst", "hst", "pst", "qst", "rst", "tps", "tvq", "tvp",
               "tvh", "mwst"],
        .dueDate: ["due", "echeance", "vencimiento", "vence", "regler", "payable", "avant", "antes", "limite", "payment", "pago"],
    ]

    /// A page's lines as find folds them, to read the words a value is
    /// labelled with: those before it on its line, or the line before when
    /// the value starts its own.
    struct PageLines {
        /// Each line's folded text and where it starts in the search text.
        let lines: [(text: String, start: Int)]
        /// Each line's words as the page writes them, with their capitals.
        let written: [[String]]
        /// The page says no tax applies ("TVA non applicable, art. 293 B du
        /// CGI", "IVA no aplicable", "VAT exempt"): its HT amount is the
        /// total, and it has no tax value.
        var noTaxApplies: Bool { lines.contains { Self.saysNoTax(Self.words($0.text)) } }
        /// The page has another total line, or records a payment or a
        /// deposit: then a balance due is what is left, not the total.
        var balanceIsAfterAPayment: Bool {
            lines.contains { line in
                let words = Self.words(line.text)
                return (words.contains { ["total", "totale", "importe", "montant"].contains($0) } && !words.contains("balance") && !words.contains("saldo"))
                    || words.contains { ["paid", "paye", "payee", "pagado", "deposit", "acompte", "anticipo", "received"].contains($0) }
            }
        }

        /// Whether the page charges two taxes: two lines that are each one
        /// tax's own amount ("TPS 5 % 0,29" and "TVQ 9,975 % 0,57"; "State
        /// tax 2.50" and "City tax 0.50"; "VAT @ 5% 1.00" and "VAT @ 20%
        /// 2.00"; "GST 1.00" and "GST on shipping 1.00"), or a federal and a
        /// provincial tax on one line. Then no one of them is the Tax: only
        /// their sum where the page prints it. The same line printed twice
        /// is one charge, and so is a tax named again in a total ("Total
        /// (incl. GST) 21.00", "HST included in total 2.47"). QA (3),
        /// 2026-12-08: Apple's model gave the first of two taxes on 4 of 9
        /// such receipts.
        var chargesTwoTaxes: Bool {
            var federal = false, provincial = false
            var charges: Set<String> = []
            for line in lines {
                let words = Self.words(line.text)
                guard words.contains(where: Self.taxWords.contains),
                      let amount = DetailMatching.regex(Self.money, in: line.text).last else { continue }
                federal = federal || words.contains(where: Self.federalTaxes.contains)
                provincial = provincial || words.contains(where: Self.provincialTaxes.contains)
                if Self.isACharge((line.text as NSString).substring(to: amount.range.location)) { charges.insert(line.text) }
            }
            return (federal && provincial) || charges.count >= 2
        }

        /// An amount with its two decimals, not a rate ("6.25%", "9,975 %").
        static let money = #"\d[.,]\d{2}(?!\d)(?! ?%)"#

        /// The text labelling the value at `range`: before it on its line,
        /// or the whole line before when nothing comes before it.
        func labelText(before range: Range<Int>) -> String? {
            guard let index = lines.lastIndex(where: { $0.start <= range.lowerBound }) else { return nil }
            let before = DetailMatching.substring(lines[index].text, 0..<(range.lowerBound - lines[index].start))
            if Self.words(before).isEmpty, index > 0 { return lines[index - 1].text }
            return before
        }

        /// Whether an amount's label makes it one tax's own charge: the
        /// words right before it, after any earlier amount on its line, name
        /// a tax, and not a total, a pre-tax amount or the taxes together
        /// ("Taxes 2.88", "Total des taxes", "Total IVA").
        static func isACharge(_ label: String) -> Bool {
            let earlier = DetailMatching.regex(money, in: label).last
            let own = words(earlier.map { (label as NSString).substring(from: $0.range.location + $0.range.length) } ?? label)
            let totalWords: Set<String> = ["total", "totale", "montant", "importe", "amount"]
            return isTaxAmount(own) && !isBeforeTax(own) && !own.contains(where: totalWords.contains)
                && own.contains { taxWords.contains($0) && $0 != "taxes" && $0 != "impuestos" }
        }

        init(layout: PageTextLayout, search: PageSearchText) {
            let fold = { (word: Substring) in
                word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            }
            var lines: [(text: String, start: Int)] = []
            var written: [[String]] = []
            var offset = 0
            for line in layout.text.split(separator: "\n") {
                let kept = line.split(whereSeparator: \.isWhitespace).filter { !fold($0).isEmpty }
                guard !kept.isEmpty else { continue }
                let text = kept.map(fold).joined(separator: " ")
                lines.append((text, offset))
                written.append(kept.map(String.init))
                offset += text.utf16.count + 1
            }
            // Only where the lines put together are the search text.
            let readable = lines.map(\.text).joined(separator: " ") == search.folded
            self.lines = readable ? lines : []
            self.written = readable ? written : []
        }

        /// Words that label a date on its line, in English, French and
        /// Spanish, as find folds them.
        static let dateLabels: Set<String> = (DetailMatching.labels[.dueDate] ?? [])
            .union(["date", "dated", "fecha", "issued", "emise", "emis", "emission", "emision", "expedicion"])

        /// The page's dates, each read on its own line: nothing is read
        /// across two ("Échéance : 8 avril" above "26 rue des Lilas" is not
        /// 2026). A date with no year whose month is also an ordinary word
        /// ("2 may", "6 mar", "9 mars") is one only where its line bears it
        /// out. Before a word, on its line or starting the next in small
        /// letters ("a late fee of 2 may apply"): only with "de" or "of"
        /// before the month ("5 de mayo por favor") or a capital among small
        /// letters ("by 5 May at the latest"). Otherwise: with a date's
        /// label on the line, a capital, or "de". "mar" before its day
        /// ("mar. 5") is Tuesday or March: March only with a capital among
        /// small letters. Where the lines can't be read: the whole text's
        /// dates, without those.
        func dates(in folded: String) -> [DateReading] {
            guard !lines.isEmpty else { return DetailMatching.dateSpans(in: folded).filter { $0.ordinaryMonth == nil } }
            var found: [DateReading] = []
            for (index, line) in lines.enumerated() {
                let labelled = Self.words(line.text).contains(where: Self.dateLabels.contains)
                for reading in DetailMatching.dateSpans(in: line.text) {
                    if let month = reading.ordinaryMonth {
                        let goesOn = reading.range.upperBound >= line.text.utf16.count && index + 1 < written.count
                            && (written[index + 1].first?.first?.isLowercase ?? false)
                        // A capital says something only among small letters.
                        let capital = isWrittenWithACapital(at: month.lowerBound, line: index)
                            && written[index].contains { $0.contains(where: \.isLowercase) }
                        // "mar. 5": March by a capital among small letters or an
                        // English date's word before it ("DUE MAR 5"), never by the
                        // reader's language, which is not the page's (QA (3)).
                        if reading.weekdayOrMonth, !capital, !reading.introduced { continue }
                        if reading.wordFollows || goesOn {
                            guard reading.joined || reading.introduced || capital else { continue }
                        } else {
                            guard labelled || reading.joined || reading.introduced
                                    || isWrittenWithACapital(at: month.lowerBound, line: index) else { continue }
                        }
                    }
                    found.append(reading.moved(by: line.start))
                }
            }
            return found
        }

        /// Whether the page writes the word at `offset` of a line with a
        /// capital first letter.
        func isWrittenWithACapital(at offset: Int, line index: Int) -> Bool {
            let word = DetailMatching.substring(lines[index].text, 0..<offset).filter { $0 == " " }.count
            guard written[index].indices.contains(word) else { return false }
            return written[index][word].first(where: \.isLetter)?.isUppercase ?? false
        }

        /// The span, in the search text, of the line `range` starts on.
        func span(of range: Range<Int>) -> Range<Int>? {
            lines.last(where: { $0.start <= range.lowerBound }).map { $0.start..<($0.start + $0.text.utf16.count) }
        }

        /// The words labelling the value at `range`: before it on its line,
        /// or the whole line before when nothing comes before it.
        func label(before range: Range<Int>) -> [String]? {
            guard let index = lines.lastIndex(where: { $0.start <= range.lowerBound }) else { return nil }
            let line = lines[index]
            let before = DetailMatching.substring(line.text, 0..<(range.lowerBound - line.start))
            let words = Self.words(before)
            if words.isEmpty, index > 0 { return Self.words(lines[index - 1].text) }
            return words
        }

        /// Whether the value at `range` sits on a line a customer label
        /// opens, with a colon or a dash after the label and anything
        /// between: "Sold to: Maya Okafor", "À l’attention de : Mme Élise
        /// Gagnon, Mairie de Sorel", "Cliente n.º 0042 — Constructora
        /// Riviera".
        func isOnACustomersLine(_ range: Range<Int>) -> Bool {
            guard let line = lines.last(where: { $0.start <= range.lowerBound }) else { return false }
            let before = DetailMatching.substring(line.text, 0..<(range.lowerBound - line.start))
            guard let cut = before.firstIndex(where: { ":–—".contains($0) }) ?? before.range(of: " - ")?.lowerBound else { return false }
            let opening = String(before[..<cut]).trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
            let labels = DetailMatching.customerLabels + DetailMatching.payerLabels
            return DetailMatching.starts(opening, withOneOf: labels)
                || DetailMatching.ends(opening, withOneOf: labels) && Self.words(opening).count <= 5
        }

        /// What each customer's line says after its label, folded, and
        /// where the line starts: "Bill to: Marlow & Finch Ltd" says
        /// "marlow & finch ltd". A label alone on its line ("Bill to:")
        /// says the line under it. They are the lines `isOnACustomersLine`
        /// and `isBilledTo` take for a customer's.
        var customersLines: [(says: String, start: Int)] {
            let labels = DetailMatching.customerLabels + DetailMatching.payerLabels
            let separators = CharacterSet(charactersIn: " :-–—\t")
            return lines.indices.compactMap { index -> (says: String, start: Int)? in
                let text = lines[index].text.trimmingCharacters(in: .whitespaces)
                var rest: String?
                if let cut = text.firstIndex(where: { ":–—".contains($0) }) ?? text.range(of: " - ")?.lowerBound {
                    let opening = String(text[..<cut]).trimmingCharacters(in: .whitespaces)
                    if DetailMatching.starts(opening, withOneOf: labels)
                        || DetailMatching.ends(opening, withOneOf: labels) && Self.words(opening).count <= 5 {
                        rest = String(text[cut...])
                    }
                }
                if rest == nil, let label = labels.first(where: { DetailMatching.starts(text, withOneOf: [$0]) }) {
                    rest = String(text.dropFirst(label.count))
                }
                guard let rest else { return nil }
                if rest.trimmingCharacters(in: separators).isEmpty {
                    return index + 1 < lines.count ? (lines[index + 1].text, lines[index].start) : nil
                }
                return (rest, lines[index].start)
            }
        }

        /// Whether the label of the value at `range` is made only of words
        /// known here. The label is what stands before the value on its own
        /// line, after any earlier amount and after the last comma: "Roast
        /// chicken 17.00  Total 25.38" is labelled "Total", and "Lyon, le 12
        /// mars 2026" is labelled "le". Figures, percentages and signs are
        /// not words. A value that starts its line has no such label and
        /// passes: a date under a shop's address must not be lost.
        ///
        /// Right before an `amount`, a currency's letters are no label
        /// word either: "TOTAL Bs 38.00", "Total US$ 15.00", "Total S/
        /// 25.00" and "Total COP $ 45.000,00" are labelled "Total". QA (3),
        /// 2026-12-10: for 60 of 79 currencies such a total was not shown.
        /// One code and one sign at most, and only at the label's end.
        func labelIsKnown(before range: Range<Int>, amount: Bool = false) -> Bool {
            guard let line = lines.last(where: { $0.start <= range.lowerBound }) else { return true }
            var before = DetailMatching.substring(line.text, 0..<(range.lowerBound - line.start))
            if let earlier = DetailMatching.regex(Self.money, in: before).last {
                before = (before as NSString).substring(from: earlier.range.location + earlier.range.length)
            }
            if let comma = before.lastIndex(of: ",") { before = String(before[before.index(after: comma)...]) }
            var words = Self.words(before)
            if amount {
                var marks = 0
                while let last = words.last, marks < 2 {
                    if DetailMatching.isACurrencyMark(last) { marks += 1 } else if last.contains(where: \.isLetter) { break }
                    words.removeLast()
                }
            }
            return words.allSatisfy { word in
                !word.contains(where: \.isLetter) || DetailMatching.knownLabelWords.contains(word)
            }
        }

        /// Whether a line of the page is only an invoice's name: "FACTURA",
        /// "FACTURE", "INVOICE" as a heading.
        var isHeadedAsAnInvoice: Bool {
            lines.contains { line in
                let words = Self.words(line.text)
                return !words.isEmpty && words.allSatisfy(Self.invoiceWords.contains)
            }
        }

        /// The words before the value at `range` on its own line; none when
        /// it starts the line.
        func ownWords(before range: Range<Int>) -> [String] {
            guard let line = lines.last(where: { $0.start <= range.lowerBound }) else { return [] }
            return Self.words(DetailMatching.substring(line.text, 0..<(range.lowerBound - line.start)))
        }

        /// Whether a label's last words are "pay by" or "pay before", with
        /// "the" allowed after them: "Please pay by 04/20/2026", "Pay before
        /// the 1 May 2026". Not "Pay by card on 04/20/2026", which says how.
        /// Kept apart from `labels[.dueDate]`: that list also decides
        /// whether a date with no year on a line is a date at all, and "you
        /// may pay … 2 may" must not become one.
        static func saysPayBy(_ words: [String]) -> Bool {
            let last = words.last == "the" ? Array(words.dropLast()) : words
            return last.count >= 2 && last[last.count - 2] == "pay" && ["by", "before"].contains(last[last.count - 1])
        }

        /// Words that tie a date to a discount or to an offer for paying
        /// early, as find folds them.
        static let offerWords: Set<String> = discounts.union([
            "escompte", "escomptes", "rebate", "rebates", "save", "saves", "saving", "savings", "early", "prompt",
            "anticipe", "anticipee", "economisez", "economie", "economies",
            "anticipado", "anticipada", "pronto", "ahorre", "ahorra", "ahorro", "bonificacion",
        ])
        /// Words that tie a date to a penalty for paying late.
        static let penaltyWords: Set<String> = [
            "late", "penalty", "penalties", "interest", "surcharge",
            "penalite", "penalites", "retard", "interets", "majoration",
            "recargo", "recargos", "mora", "demora", "multa", "penalizacion", "interes", "intereses",
        ]

        /// Whether the date at `range` is tied to a discount, an offer for
        /// paying early or a penalty, and so is not the day the paper is
        /// due. Before the date, a word of any of the three kinds ties it
        /// ("2% discount if you pay by 04/20/2026", "Late fee on any
        /// payment after 05/20/2026"). After the date on its line only an
        /// offer does ("Pay by 04/20/2026 and save 2%"): "Payment due by
        /// 04/30/2026; a late fee applies after that date" names the day
        /// it is due. Only the date's own line is read: a date that starts
        /// its line under a loyalty card's ("Carte fidélité n° 300418",
        /// "Socio Club Ahorro: 77120") is the paper's date.
        func isTiedToAnOfferOrAPenalty(_ range: Range<Int>) -> Bool {
            if ownWords(before: range).contains(where: { Self.offerWords.contains($0) || Self.penaltyWords.contains($0) }) { return true }
            guard let line = lines.last(where: { $0.start <= range.lowerBound }) else { return false }
            // "2% off", before the date or after it: "off" alone is no
            // offer's word ("Dropped off 03/27/2026").
            if line.text.range(of: #"\d ?% ?off\b"#, options: .regularExpression) != nil { return true }
            let text = line.text as NSString
            let end = range.upperBound - line.start
            guard end >= 0, end <= text.length else { return false }
            return Self.words(text.substring(from: end)).contains(where: Self.offerWords.contains)
        }

        /// Words for sending goods back, as find folds them: a date beside
        /// one is a date to return or exchange by.
        static let returnWords: Set<String> = ["return", "returns", "refund", "refunds", "exchange", "exchanges", "retour", "retours", "echange",
                                               "echanges", "remboursement", "remboursements", "devolucion", "devoluciones", "reembolso",
                                               "reembolsos", "cambio", "cambios"]

        /// Words for a number that is not an invoice's own: an account's, a
        /// customer's, a member's of a shop's club, a ticket's, a receipt's,
        /// an order's. A Mexican ticket's "Folio" is its ticket number; an
        /// invoice's is kept where the line calls it one ("Factura Folio").
        static let holderWords: Set<String> = ["account", "acct", "compte", "cuenta", "client", "cliente", "customer", "member", "membre",
                                               "membership", "adherent", "socio", "club", "loyalty", "fidelite", "fidelidad", "folio",
                                               "ticket", "tiquet", "tique", "receipt", "recu", "recibo", "order", "commande", "pedido"]
        static let invoiceWords: Set<String> = ["invoice", "facture", "factura"]

        /// Whether a label's words say its amount is before tax, by any of
        /// them: "Total hors taxes", "Total sin IVA", "Total excl. VAT",
        /// "Total before tax", "Importe neto", "Base imponible", "Subtotal"
        /// (QA (2), 2026-12-07: each was shown as the total). "Net à payer"
        /// and "Neto a pagar" are the amount due, not a net before tax.
        static func isBeforeTax(_ words: [String], noTax: Bool = false) -> Bool {
            // Where no tax applies, "Total HT" is the total.
            let exclusive: Set<String> = noTax ? [] : ["hors", "ht", "sin", "excl", "excluding", "exclusive", "pretax", "pre-tax"]
            let before: Set<String> = exclusive.union(["before", "base", "imponible", "subtotal", "sub-total", "sous-total", "netto"])
            if words.contains(where: before.contains) { return true }
            // "Total avant rabais", "Total antes de descuento", "Total avant
            // taxes": before a discount or a tax, never the total (QA (2)).
            let set = Set(words)
            if !set.isDisjoint(with: ["avant", "antes"]),
               !set.isDisjoint(with: Set(["rabais", "remise", "escompte", "reduction", "descuento", "discount"]).union(taxWords)) { return true }
            // "Importe neto" is before tax; "Net à payer", "Neto a pagar" and
            // "Total net" are the amount to pay.
            let net: Set<String> = ["net", "neto", "nette", "nets"]
            let payable: Set<String> = ["payer", "pagar", "pay", "due", "payable", "total"]
            return words.contains(where: net.contains) && !words.contains(where: payable.contains)
        }

        static let taxWords: Set<String> = ["tax", "taxe", "taxes", "vat", "tva", "iva", "impuesto", "impuestos", "gst", "hst", "pst", "qst",
                                            "rst", "tps", "tvq", "tvp", "tvh", "mwst"]
        /// Taxes a page can charge side by side: Canada's federal and
        /// provincial ones.
        static let separateTaxes: Set<String> = ["gst", "hst", "pst", "qst", "rst", "tps", "tvq", "tvp", "tvh"]
        static let federalTaxes: Set<String> = ["gst", "tps"]
        static let provincialTaxes: Set<String> = ["pst", "qst", "rst", "tvq", "tvp"]
        static let inclusion: Set<String> = ["inc", "incl", "including", "inclusive", "included", "con", "comprise", "compris", "incluido",
                                             "incluida", "ttc", "with",
                                             // The verb's other forms ("Includes GST of 1.91", "Total includes VAT").
                                             "include", "includes", "inclus", "incluse", "incluses", "inclut", "incluant", "comprises",
                                             "comprend", "comprenant", "incluidos", "incluidas", "incluye", "incluyen", "incluyendo"]

        /// A tax's own amount, not a total with tax in it: "Total VAT",
        /// "Total TVA", unlike "Total con IVA" or "Total incl. tax".
        static func isTaxAmount(_ words: [String]) -> Bool {
            words.contains(where: taxWords.contains) && !words.contains(where: inclusion.contains)
        }

        static func saysNoTax(_ words: [String]) -> Bool {
            let set = Set(words)
            guard !set.isDisjoint(with: taxWords) || set.contains("exonere") || set.contains("exento") else { return false }
            return (set.contains("applicable") && !set.isDisjoint(with: ["non", "not"])) || (set.contains("aplicable") && set.contains("no"))
                || !set.isDisjoint(with: ["exempt", "exempte", "exempted", "exonere", "exoneree", "exento", "exenta", "exencion"])
        }

        /// Words of amounts that are no total: savings, item counts,
        /// deposits, what was paid, a balance left, change given.
        /// A suggested tip ("Total with 18% tip", "Total with gratuity").
        static let tips: Set<String> = ["tip", "tips", "gratuity", "pourboire", "propina"]
        static let discounts: Set<String> = ["discount", "discounts", "descuento", "descuentos", "remise", "remises", "rabais", "reduction",
                                             "reductions", "avantage", "avantages", "fidelite", "fidelidad", "loyalty"]

        /// Whether a label's words say its amount is no total: one of
        /// `notATotal`, a suggested tip, or the discounts added up ("Total
        /// descuentos 4,20 €", "Total remises", "Total avantages fidélité";
        /// QA (2) and QA (3), 2026-12-08). A total after its discount is one
        /// ("Total après remise", "Total con descuento"), and so is a total
        /// with a tip the page shows as paid ("Tip 4.00" above "Total with
        /// tip 28.00").
        func isNotATotal(_ words: [String]) -> Bool {
            // A total that also says how many things it is for is a total.
            let barring = Self.saysHowManyAfterTheTotal(words) ? words.filter { !Self.countWords.contains($0) } : words
            if barring.contains(where: Self.notATotal.contains) { return true }
            if words.contains(where: Self.tips.contains), !tipIsPaid { return true }
            let after: Set<String> = ["after", "apres", "despues", "tras", "con", "with", "avec", "net", "neto", "nette"]
            return words.contains(where: Self.discounts.contains) && !words.contains(where: after.contains)
        }

        /// The page has one tip's own line with its amount ("Tip 4.00",
        /// "Pourboire 5,00"): a tip paid. Not a tip suggested ("Suggested tip
        /// 18% 11.08", "Propina sugerida 10 % 2,60"), and not several to
        /// choose from ("Tip 15% 9.23", "Tip 18% 11.08"). QA (3),
        /// 2026-12-08: a suggested tip counted as paid, and the bill's total
        /// was dropped under "Total with 18% tip".
        var tipIsPaid: Bool {
            let suggested: Set<String> = ["suggested", "suggestion", "suggestions", "sugerida", "sugerido", "sugerencia", "suggere", "suggeree",
                                          "recommended", "recomendada", "recomendado", "conseille", "guide", "optional", "opcional", "facultatif"]
            let own = lines.map { Self.words($0.text) }.enumerated().filter { index, words in
                words.contains(where: Self.tips.contains) && !words.contains { ["total", "totale", "importe", "montant"].contains($0) }
                    && DetailMatching.regex(Self.money, in: lines[index].text).last != nil
            }
            return own.count == 1 && !own[0].element.contains(where: suggested.contains)
        }

        /// The words for what a paper counts, as find folds them. They are
        /// among `notATotal`: a count of things is not money.
        static let countWords: Set<String> = [
            "items", "item", "articles", "article", "articulos", "articulo", "qty", "qtys", "quantity", "quantities", "unit", "units", "piece",
            "pieces", "pcs", "qte", "qtes", "quantite", "quantites", "unite", "unites", "cant", "cantidad", "cantidades", "unidad", "unidades",
            "uds", "pieza", "piezas", "pza", "pzas",
        ]

        /// Whether a label says how many things its total is for: after the
        /// total's word, every count word has a whole figure of its own
        /// beside it ("Total (3 items)", "TOTAL 3 ARTICLES", "Total for 2
        /// units", "Order total (2 pcs)"). The amount is then the money and
        /// not the count. Not "Total items 12.00", where no figure stands
        /// beside the count, nor an item's row ("Qty 2  Unit 15.00  Total
        /// 30.00"), whose count stands before the total's word.
        static func saysHowManyAfterTheTotal(_ words: [String]) -> Bool {
            guard let total = words.firstIndex(where: { ["total", "totale", "importe", "montant"].contains($0) }) else { return false }
            let counts = words.indices.filter { countWords.contains(words[$0]) }
            guard !counts.isEmpty else { return false }
            func isAFigure(_ index: Int) -> Bool {
                words.indices.contains(index) && (1...3).contains(words[index].count) && words[index].allSatisfy(\.isNumber)
            }
            return counts.allSatisfy { $0 > total && (isAFigure($0 - 1) || isAFigure($0 + 1)) }
        }

        static let notATotal: Set<String> = [
            "savings", "saving", "saved", "ahorro", "ahorros", "ahorrado", "ahorrada", "ahorras", "economie", "economies", "economise",
            "economisee", "economisez", "epargne", "epargnee", "you", "items", "item", "articles", "article",
            // Every word for what a paper counts, with its short forms, not
            // some of them: a count of things is not money. "Total qty
            // 450.00" stood as the Total (QA (3), 2026-12-10).
            "qty", "qtys", "quantity", "quantities", "unit", "units", "piece", "pieces", "pcs",
            "qte", "qtes", "quantite", "quantites", "unite", "unites",
            "cant", "cantidad", "cantidades", "unidad", "unidades", "uds", "pieza", "piezas", "pza", "pzas", "articulo",
            "articulos", "number", "nombre", "numero", "count", "deposit", "acompte", "anticipo", "paid", "paye", "payee", "payes", "payees", "pagado", "pagada",
            "pagados", "pagadas",
            "balance", "reste", "restant", "pendiente", "remaining", "change", "cambio", "monnaie", "rendu", "efectivo", "cash",
            // Money handed over, by kind: every word for what the customer
            // gave, not "cash" alone. "Amount received 50.00" stood as the
            // Total over "Total 34.50" (PM, 2026-12-11).
            "received", "tendered", "given", "handed", "recu", "recue", "recus", "recues", "remis", "donne", "donnee",
            "verse", "versee", "especes", "recibido", "recibida", "recibidos", "recibidas", "entregado", "entregada", "entregados",
            "entregadas",
        ]

        /// A plain total's label: a total word, and none of a tax's own
        /// amount, a pre-tax amount or `notATotal`.
        func isPlainTotal(_ words: [String]) -> Bool {
            words.contains { ["total", "totale", "importe", "montant"].contains($0) } && !Self.isBeforeTax(words, noTax: noTaxApplies)
                && !Self.isTaxAmount(words) && !isNotATotal(words)
        }

        /// Whether a label's words say its amount is the final one to pay:
        /// "Total TTC", "Total con IVA", "Total incl. VAT", "Net à payer",
        /// "Total a pagar", "Amount due", "Grand total".
        /// "Total TTC", "Total con IVA", "Total incl. VAT", "Amount due",
        /// "Grand total": a total word and a final one. Never "VAT incl.",
        /// "À payer sous 30 jours", "Reste à payer" or "Balance due".
        func isFinalTotal(_ words: [String]) -> Bool {
            let set = Set(words)
            guard !set.isDisjoint(with: ["total", "totale", "importe", "montant", "amount"]), !Self.isBeforeTax(words, noTax: noTaxApplies),
                  !isNotATotal(words) else { return false }
            return !set.isDisjoint(with: ["ttc", "inc", "incl", "including", "inclusive", "payer", "pagar", "payable"])
                || (set.contains("con") && set.contains("iva"))
                || (set.contains("due") && !set.isDisjoint(with: ["amount", "total"]))
                || (set.contains("grand") && set.contains("total"))
        }

        /// Each line's last amount, as a range of the search text, with its
        /// label's words, in reading order.
        func amounts(in folded: String, language: Locale) -> [(range: Range<Int>, words: [String])] {
            lines.compactMap { line in
                // Not a date's figures ("Due date: 10 April 2026" has no amount).
                let dates = DetailMatching.dateSpans(in: line.text).map(\.range)
                guard let span = DetailMatching.numberSpans(in: line.text)
                    .filter({ number in !dates.contains { $0.overlaps(number) } })
                    .last(where: { language.value(of: DetailMatching.substring(line.text, $0)) != nil }) else { return nil }
                let range = (line.start + span.lowerBound)..<(line.start + span.upperBound)
                // Money only: never "30 jours" or "= 14", and never nothing.
                guard DetailMatching.isMoney(range, in: folded),
                      language.value(of: DetailMatching.substring(folded, range)).map({ $0 != 0 }) ?? false else { return nil }
                return (range, Self.words(DetailMatching.substring(line.text, 0..<span.lowerBound)))
            }
        }

        /// The total to show, given the one the model's value matched. A line
        /// labelled as the final amount (TTC, con IVA, incl., à payer, amount
        /// due) wins, when the page has one such amount. Otherwise the
        /// model's is dropped when a larger amount labelled as a total
        /// follows it. A wrong total is worse than none.
        /// The model's total stands when it passed its label check, unless a
        /// larger plain total follows it ("Total 640,00 … Total factura
        /// 774,40": then none). Only when the model's was dropped may the
        /// page's one final amount step in ("Total TTC", "Total con IVA",
        /// "Amount due"). A wrong total is worse than none (QA (2),
        /// 2026-12-07: `282bb4f` put a final line over right totals).
        func total(_ found: Range<Int>?, given: [Range<Int>] = [], in folded: String, language: Locale) -> Range<Int>? {
            guard !lines.isEmpty else { return found }
            let amounts = amounts(in: folded, language: language)
            guard let found else {
                let finals = amounts.filter { isFinalTotal($0.words) }.map(\.range)
                let written = Set(finals.map { DetailMatching.substring(folded, $0) })
                if written.count == 1 { return finals.first }
                return finals.isEmpty ? totalAfterASubtotal(given, amounts: amounts, in: folded, language: language) : nil
            }
            guard let value = language.value(of: DetailMatching.substring(folded, found)) else { return found }
            // A total with a suggested tip after it ("Total with 18% tip")
            // leaves the total as it was; a service charge does not.
            let larger = amounts.contains { amount in
                amount.range.lowerBound > found.upperBound && isPlainTotal(amount.words)
                    && (language.value(of: DetailMatching.substring(folded, amount.range)).map { $0 > value } ?? false)
            }
            return larger ? nil : found
        }

        /// The model gave the amount before tax ("Sous-total 8,00") and the
        /// page's total is a plain "Total" line: that line steps in, when
        /// every plain total after the subtotal writes the same amount and
        /// it is the larger (QA (3), 2026-12-08: "Total 8,96 $" under TPS
        /// and TVP showed no total). Not for an amount that is no subtotal,
        /// for two totals that differ, or for a total after a discount.
        func totalAfterASubtotal(_ given: [Range<Int>], amounts: [(range: Range<Int>, words: [String])],
                                 in folded: String, language: Locale) -> Range<Int>? {
            guard let subtotal = given.first(where: { label(before: $0).map { Self.isBeforeTax($0, noTax: noTaxApplies) } ?? false }),
                  let value = language.value(of: DetailMatching.substring(folded, subtotal)) else { return nil }
            let totals = amounts.filter { $0.range.lowerBound > subtotal.upperBound && isPlainTotal($0.words) }
            guard Set(totals.map { DetailMatching.substring(folded, $0.range) }).count == 1, let total = totals.first,
                  let larger = language.value(of: DetailMatching.substring(folded, total.range)), larger > value else { return nil }
            return total.range
        }

        /// A label's words: apart at spaces and at an elision's apostrophe
        /// ("d'échéance", "l’", "qu'"), and with a dotted abbreviation's dots
        /// gone ("T.V.A." is "tva"). QA (2), 2026-12-07: "Date d'échéance"
        /// was dropped as the due date, and "T.V.A." as the tax.
        static func words(_ text: String) -> [String] {
            text.split(whereSeparator: { $0 == " " || $0 == "'" || $0 == "’" }).flatMap { word -> [String] in
                // A slash parts two words ("GST/HST"), but "c/IVA" and
                // "s/IVA" are "con IVA" and "sin IVA" (QA (2), 2026-12-08:
                // "Total c/IVA" read as a tax's own amount).
                let parts = word.split(separator: "/").map {
                    $0.replacingOccurrences(of: ".", with: "").trimmingCharacters(in: CharacterSet(charactersIn: ":-–—·,()*#°"))
                }.filter { !$0.isEmpty }
                if parts.count == 2, parts[0] == "c" || parts[0] == "s", taxWords.contains(parts[1]) {
                    return [parts[0] == "c" ? "con" : "sin", parts[1]]
                }
                return parts
            }
        }

        /// Whether the page labels the value at `range` as `field`: a total,
        /// a tax or a due date needs its own words before it; a date may not
        /// be labelled as the due date. Other fields, and a page whose lines
        /// cannot be read, are not checked.
        func labelFits(_ field: DetailField, before range: Range<Int>, foreign: Bool = true) -> Bool {
            guard !lines.isEmpty, let words = label(before: range) else { return true }
            // The checks below are word lists in English, French and Spanish.
            // A label that carries a word they do not know cannot be vouched
            // for, so its row is not shown ("Totale imponibile", "Fällig
            // am", "Kundennummer": PM, 2026-12-10, the first release being
            // sold in every country). A Date is held to that only on a
            // paper that seems `foreign`; on our own it is read as it was
            // before the rule.
            let held = field == .date ? foreign : DetailMatching.guardedFields.contains(field)
            if held, !labelIsKnown(before: range, amount: field == .total || field == .tax) { return false }
            switch field {
            case .total:
                // "Balance due" is the total on an invoice that has no other
                // total line and records no payment ("Balance due $259.20").
                if (words.contains("balance") && words.contains("due")) || (words.contains("saldo") && words.contains("pendiente")),
                   !balanceIsAfterAPayment { return !Self.isBeforeTax(words) }
                return words.contains { DetailMatching.labels[.total]?.contains($0) ?? false }
                    && !Self.isBeforeTax(words, noTax: noTaxApplies) && !Self.isTaxAmount(words)
                    && !isNotATotal(words)
            case .tax:
                // "TVA non applicable": no tax value at all.
                guard words.contains(where: { DetailMatching.labels[.tax]?.contains($0) ?? false }), !noTaxApplies else { return false }
                // The tax's base is not the tax ("Base IVA 21 % 500,00"; QA
                // (3), 2026-12-08), going by the words right before the
                // amount ("Base 10 % 2,00   IVA 10 % 0,20" has a tax of 0,20).
                if let label = labelText(before: range) {
                    let earlier = DetailMatching.regex(Self.money, in: label).last
                    let own = Self.words(earlier.map { (label as NSString).substring(from: $0.range.location + $0.range.length) } ?? label)
                    if own.contains(where: { ["base", "imponible", "assiette"].contains($0) }) { return false }
                }
                // A total line is never the tax ("Total hors taxes", "Total
                // incl. VAT"); a tax's own total is ("Total TVA", "Total des
                // taxes"). QA (2), 2026-12-07.
                let totalWords: Set<String> = ["total", "totale", "importe", "montant", "amount"]
                guard !words.contains(where: totalWords.contains) || (Self.isTaxAmount(words) && !Self.isBeforeTax(words)) else { return false }
                // Two taxes side by side (TPS and TVQ, GST and PST): the Tax
                // shown is their sum where the page prints it ("Total des
                // taxes", "Taxes"), never one of the two.
                return !chargesTwoTaxes || !Self.isACharge(labelText(before: range) ?? "")
            case .dueDate:
                // A date to return or exchange goods by is not when to pay
                // ("Returns due by 04/28/2026", "Fecha límite de
                // devolución: 01/04/2026", "Échange ou remboursement : date
                // limite 01/04/2026"; QA (3), 2026-12-09: each was shown as
                // the Due date).
                // "Please pay by 04/20/2026" names it too (QA (3),
                // 2026-12-10: such an invoice showed no Due date).
                // Nor is a date tied to a discount, an early-payment offer or
                // a penalty ("2% discount if you pay by 04/20/2026"; QA (3)
                // and the PM, 2026-12-11).
                return (words.contains { DetailMatching.labels[field]?.contains($0) ?? false } || Self.saysPayBy(words))
                    && !words.contains(where: Self.returnWords.contains)
                    && !isTiedToAnOfferOrAPenalty(range)
            case .date:
                return !words.contains { DetailMatching.labels[.dueDate]?.contains($0) ?? false } && !Self.saysPayBy(words)
                    && !isTiedToAnOfferOrAPenalty(range)
            case .merchant, .supplier:
                // A name anywhere on a line that a customer label opens is
                // the customer's or beside it, never the shop's or the
                // supplier's.
                return !isOnACustomersLine(range)
            case .invoiceNumber:
                // An account's, a member's, a ticket's or an order's number
                // is not the invoice's ("Account: 44-1920", "Client : 004512
                // (adhérent)", "Cliente: 0042 (Club Día)", a ticket's
                // "Folio"; QA (3), 2026-12-09), going by the words right
                // before it on its own line. "Customer invoice no. F-221"
                // and "Factura Folio: TR-1187" are the invoice's.
                let own = ownWords(before: range).suffix(3)
                guard own.contains(where: Self.holderWords.contains), !own.contains(where: Self.invoiceWords.contains) else { return true }
                // A Mexican invoice's number is its Folio: kept on a page
                // headed as an invoice ("FACTURA" alone on a line), where a
                // ticket's Folio is only the ticket's.
                return own.allSatisfy { !Self.holderWords.contains($0) || $0 == "folio" } && isHeadedAsAnInvoice
            default:
                return true
            }
        }
    }

    /// Whether the number at `range` is written as money: with one or two
    /// decimals ("7.25", "1 020,30"), or a currency sign or code beside it
    /// ("£7", "15 €", "USD 40").
    static func isMoney(_ range: Range<Int>, in folded: String) -> Bool {
        let number = substring(folded, range)
        if number.range(of: #"[.,]\d{2}$"#, options: .regularExpression) != nil { return true }
        let ns = folded as NSString
        let before = substring(folded, max(0, range.lowerBound - 4)..<range.lowerBound)
        let after = substring(folded, range.upperBound..<min(ns.length, range.upperBound + 4))
        let near = before + " " + after
        return near.contains(where: { "€$£¥".contains($0) })
            || near.range(of: #"(?<![a-z])(eur|usd|gbp|chf|cad|aud|mxn)(?![a-z])"#, options: .regularExpression) != nil
    }

    /// Words that put a business on an invoice as its customer, in English,
    /// French and Spanish, as find folds them.
    static let customerLabels = ["bill to", "billed to", "invoice to", "sold to", "ship to", "customer", "client",
                                 "facture a", "factures a", "adresse de facturation", "destinataire",
                                 "cliente", "facturar a", "facturado a", "factura a"]

    /// More words for who a paper is made out to, sent to or paid by, as
    /// find folds them. Only a shop's or a supplier's name is checked
    /// against these: a card's person may be a "Member", and a card has no
    /// customer. QA (3), 2026-12-10: a Mexican invoice's "Receptor:" was
    /// shown as its Merchant, as Apple's model gave it.
    ///
    /// Left out on purpose: an account's holder and a payment's recipient
    /// ("Titular", "Titulaire du compte", "Account holder") are the
    /// supplier's own name in its bank details.
    static let payerLabels = ["invoiced to", "shipped to", "deliver to", "delivered to", "delivery to", "buyer", "purchaser",
                              "attn", "attention", "received from", "paid by", "customer name", "client name", "patient", "guest",
                              "tenant", "cardholder", "member",
                              "acheteur", "acquereur", "livre a", "livree a", "livraison a", "adresse a", "attention de", "recu de",
                              "paye par", "locataire", "adherent",
                              "receptor", "destinatario", "comprador", "adquirente", "consignatario", "enviar a", "entregar a",
                              "enviado a", "entregado a", "recibi de", "recibimos de", "pagado por", "atencion de", "atencion",
                              "paciente", "huesped", "inquilino", "senores", "senor(es)", "sr(es)", "sres"]

    /// Words that put a name on the page as the paper's sender, as find
    /// folds them: the whole of what stands before the name on its line.
    /// Kept short and to words that name the firm: who to pay ("Remit to",
    /// "Payable to") can be a bank, and "Vendeur :", "Vendedor:", "Sold
    /// by:" and "Issued by:" often name the salesperson or the clerk.
    static let senderLabels = ["from", "supplier", "vendor", "emetteur", "fournisseur", "emisor", "proveedor"]

    /// Whether the page writes `value` on a sender's line: "From: Harlow
    /// Window Cleaning", "Emisor: Papelería El Faro". "Received from: …"
    /// is a payer's line, not this.
    static func isOnASendersLine(_ value: String, on page: DocumentText.Page) -> Bool {
        let search = page.layout.searchText
        guard let query = PageSearchQuery(EngineSupport.tidy(value)) else { return false }
        let lines = PageLines(layout: page.layout, search: search)
        return search.ranges(of: query, options: [.wholeWords]).contains { range in
            guard let line = lines.lines.last(where: { $0.start <= range.lowerBound }) else { return false }
            let before = substring(line.text, 0..<(range.lowerBound - line.start))
            return senderLabels.contains(before.trimmingCharacters(in: CharacterSet(charactersIn: " :-–—\t")))
        }
    }

    /// Whether the page writes `value` on a customer's line, as `find`
    /// judges it for a shop's or a supplier's name.
    static func isOnACustomersLine(_ value: String, on page: DocumentText.Page) -> Bool {
        let search = page.layout.searchText
        guard let query = PageSearchQuery(EngineSupport.tidy(value)) else { return false }
        let lines = PageLines(layout: page.layout, search: search)
        return search.ranges(of: query, options: [.wholeWords]).contains { range in
            isBilledTo(range, in: search.folded, sellerOnly: true) || lines.isOnACustomersLine(range)
        }
    }

    /// Whether the page writes `value` word for word, anywhere.
    static func isWritten(_ value: String, on page: DocumentText.Page) -> Bool {
        guard let query = PageSearchQuery(EngineSupport.tidy(value)) else { return false }
        return !page.layout.searchText.ranges(of: query, options: [.wholeWords]).isEmpty
    }

    /// Where a customer's line on the page says `value` without having it
    /// word for word: the start, in the search text, of the first such
    /// line. Every word of the name that counts must be on the line, as
    /// written or, when `lettersMayDiffer`, one letter off for a word of
    /// five letters or more. Apple's model misspells names: it gave
    /// "Marlowe & Finch Ltd" for a page's "Bill to: Marlow & Finch Ltd"
    /// (2026-12-10). A name the page has as written is no misspelling, so
    /// its letters may not differ: "Harlow" is not "Marlow".
    static func customersLine(nearly value: String, on page: DocumentText.Page, lettersMayDiffer: Bool) -> Int? {
        let wanted = nameWords(foldedText(value))
        guard wanted.contains(where: { $0.count >= 4 }) else { return nil }
        let lines = PageLines(layout: page.layout, search: page.layout.searchText)
        return lines.customersLines.first { line in
            let there = nameWords(line.says)
            return wanted.allSatisfy { word in
                there.contains { $0 == word || (lettersMayDiffer && word.count >= 5 && isOneLetterOff($0, word)) }
            }
        }?.start
    }

    /// The words that tell one name from another, of a folded name: not a
    /// firm's legal form, a person's title, a small word or a single letter.
    static func nameWords(_ folded: String) -> [String] {
        folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 1 && !plainNameWords.contains($0) }
    }

    static let plainNameWords: Set<String> = [
        "ltd", "limited", "inc", "incorporated", "llc", "llp", "plc", "co", "corp", "corporation", "company", "pty",
        "sa", "sas", "sasu", "sarl", "eurl", "snc", "sci", "cie", "compagnie", "sl", "slu", "srl", "sc", "cv", "sapi", "cia", "compania",
        "and", "et", "the", "le", "la", "les", "el", "los", "las", "de", "du", "des", "del", "of",
        "mr", "mrs", "ms", "miss", "mme", "mlle", "monsieur", "madame", "dr", "dra", "sr", "sra", "srta", "don", "dona",
    ]

    /// Whether two different words are one letter apart: one changed, one
    /// added or dropped, or two neighbours swapped ("marlowe" and "marlow",
    /// "lavoye" and "lavoie", "fnich" and "finch").
    static func isOneLetterOff(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        guard x != y, abs(x.count - y.count) <= 1 else { return false }
        var start = 0
        while start < min(x.count, y.count), x[start] == y[start] { start += 1 }
        var endX = x.count, endY = y.count
        while endX > start, endY > start, x[endX - 1] == y[endY - 1] { endX -= 1; endY -= 1 }
        let restX = Array(x[start..<endX]), restY = Array(y[start..<endY])
        if restX.count + restY.count == 1 || (restX.count == 1 && restY.count == 1) { return true }
        return restX.count == 2 && restY.count == 2 && restX[0] == restY[1] && restX[1] == restY[0]
    }

    /// A person's title between a label and a name: "Client : M. Luc
    /// Tremblay", "Bill to Mrs Dana Whitfield", "Cliente: Sra. Ana Ruiz".
    private static let title = #"(?:^|[\s:])(?:m|mr|mrs|ms|miss|mme|mlle|monsieur|madame|dr|dra|sr|sra|srta|don|dona)\.?$"#

    /// Whether `text` starts with one of `labels` as whole words.
    static func starts(_ text: String, withOneOf labels: [String]) -> Bool {
        labels.contains { label in
            guard text.hasPrefix(label) else { return false }
            return text.dropFirst(label.count).first.map { !$0.isLetter && !$0.isNumber } ?? true
        }
    }

    /// Whether `text` ends with one of `labels` as whole words.
    static func ends(_ text: String, withOneOf labels: [String]) -> Bool {
        labels.contains { label in
            guard text.hasSuffix(label) else { return false }
            let rest = text.dropLast(label.count)
            return rest.last.map { !$0.isLetter && !$0.isNumber } ?? true
        }
    }

    /// Whether the words just before `range` are a customer label ("Bill
    /// to:", "Client : M."), on its line or ending the line before.
    /// `sellerOnly` adds the labels a shop's or a supplier's name is also
    /// kept from.
    static func isBilledTo(_ range: Range<Int>, in folded: String, sellerOnly: Bool = false) -> Bool {
        let separators = CharacterSet(charactersIn: " :-–—\t")
        let before = substring(folded, max(0, range.lowerBound - 40)..<range.lowerBound)
        var trimmed = before.trimmingCharacters(in: separators)
        if let found = trimmed.range(of: title, options: .regularExpression) {
            trimmed = String(trimmed[..<found.lowerBound]).trimmingCharacters(in: separators)
        }
        return ends(trimmed, withOneOf: sellerOnly ? customerLabels + payerLabels : customerLabels)
    }

    static func looksLikeAWebAddress(_ text: String) -> Bool {
        !text.contains(" ") && text.contains(".")
            || text.hasPrefix("www.") || text.hasPrefix("http")
    }

    // MARK: - Amounts

    /// The one amount on the page that means what `value` does: the
    /// document's language reads the page, and either reading of the model's
    /// own number may be meant (it may have rewritten it in another
    /// language's way). Nil when none does, or when the page writes it two
    /// different ways.
    static func amountSpans(meaning value: String, in folded: String, language: Locale, lineStarts: Set<Int> = []) -> [Range<Int>] {
        let given = numberSpans(in: value).compactMap { NumberReading.values(of: substring(value, $0)) }
        guard given.count == 1, let meanings = given.first, !meanings.isEmpty else { return [] }
        // Only what is written as money is a way the page writes the
        // amount: a time's "08" in "08:41" is not another writing of "8,00"
        // (QA (3), 2026-12-09: the model's "8.00" found nothing on a receipt
        // printed at 08:41, so its total was not shown).
        let matches = amountCandidates(in: folded, lineStarts: lineStarts).filter { span in
            (language.value(of: substring(folded, span)).map(meanings.contains) ?? false) && isMoney(span, in: folded)
        }
        return writtenOneWay(matches, in: folded)
    }

    /// Spans of digits joined by marks a number is written with: "7.56",
    /// "1.234,56", "1 500,00", "1'250.00". A run with spaces is also offered
    /// piece by piece, since a space may only separate two numbers ("12 3,50"
    /// may be a quantity and a price), but never a piece that is a thousands
    /// group ("800,00" in "4 800,00", QA (2), 2026-12-07).
    static func amountCandidates(in folded: String, lineStarts: Set<Int> = []) -> [Range<Int>] {
        var spans: [Range<Int>] = []
        for run in numberSpans(in: folded) {
            spans.append(run)
            let text = substring(folded, run)
            guard text.contains(" ") else { continue }
            var offset = 0
            for piece in text.split(separator: " ", omittingEmptySubsequences: false) {
                let length = piece.utf16.count
                let piece = (run.lowerBound + offset)..<(run.lowerBound + offset + length)
                if length > 0, !isAThousandsGroup(piece, in: folded, lineStarts: lineStarts) { spans.append(piece) }
                offset += length + 1
            }
        }
        return spans
    }

    /// Runs of digits with the marks numbers use between them, never touching
    /// another digit or letter, as UTF-16 ranges.
    static func numberSpans(in text: String) -> [Range<Int>] {
        matches(#"(?<![\p{L}\p{N}])\p{N}(?:[.,' ’]?\p{N})*(?![\p{L}\p{N}])"#, in: text)
    }

    /// The spans when every one writes the same thing; none when the page
    /// writes it two different ways.
    static func writtenOneWay(_ spans: [Range<Int>], in folded: String) -> [Range<Int>] {
        Set(spans.map { substring(folded, $0) }).count == 1 ? spans : []
    }

    /// The amount at `range` with the currency the page prints right beside
    /// it, before or after, touching or one space away: "$12.56", "2,75 €",
    /// "45,00 $", "CHF 1'250.00", "$4,002.00 MXN". A symbol or a
    /// three-letter code only, and never one the page doesn't print there
    /// (PM, 2026-12-07: the total was shown and outlined without its "$").
    /// Only on the amount's own `line`: a "$" that starts the next line is
    /// not beside it.
    static func withItsCurrency(_ range: Range<Int>, in folded: String, line: Range<Int>? = nil) -> Range<Int> {
        let ns = folded as NSString
        let bounds = (line ?? 0..<ns.length).clamped(to: 0..<ns.length)
        guard bounds.lowerBound <= range.lowerBound, range.upperBound <= bounds.upperBound else { return range }
        let mark = #"(?:us\$|ca\$|€|£|\$|¥|eur|gbp|usd|cad|mxn|chf|aud|jpy)"#
        var lower = range.lowerBound, upper = range.upperBound
        let rest = ns.substring(with: NSRange(location: upper, length: bounds.upperBound - upper))
        if let after = regex("^ ?" + mark + #"(?![\p{L}\p{N}])"#, in: rest).first { upper += after.range.length }
        let lead = ns.substring(with: NSRange(location: bounds.lowerBound, length: lower - bounds.lowerBound))
        if let before = regex(#"(?<![\p{L}\p{N}])"# + mark + " ?$", in: lead).first { lower -= before.range.length }
        return lower..<upper
    }

    // MARK: - Currencies

    /// Ways a currency is written: symbol, code and name, folded. The model
    /// gave "EUR" and "GBP" for a printed "€" and "£" (2026-12-07).
    static let currencies: [[String]] = [
        ["€", "eur", "euro", "euros"],
        ["£", "gbp"],
        ["$", "usd", "us$"],
        ["¥", "jpy", "yen"],
        ["chf", "fr."],
    ]

    /// Where the page writes the currency `value` names in another of its
    /// ways: the first place it does, as the page writes it.
    static func currencySpan(meaning value: String, in search: PageSearchText) -> Range<Int>? {
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
        guard let forms = currencies.first(where: { $0.contains(folded) }) else { return nil }
        return forms.compactMap { form -> Range<Int>? in
            guard let query = PageSearchQuery(form) else { return nil }
            let symbol = !form.contains(where: \.isLetter)
            return search.ranges(of: query, options: symbol ? [] : [.wholeWords]).first
        }.min { $0.lowerBound < $1.lowerBound }
    }

    // MARK: - Dates

    struct Day: Hashable {
        let year: Int, month: Int, day: Int
    }

    /// A date as written: the days it can mean, and whether it is figures
    /// alone ("14/03/2026"), kept as its three numbers in order. A date the
    /// page writes with no year ("10 April") means that month and day in any
    /// year: its day's year is 0.
    struct DateReading {
        var range: Range<Int>
        let days: Set<Day>
        let figures: [Int]?
        /// Its year is two figures after a month's name ("8 avr. 26").
        var shortYear = false
        /// Where its month's name is, when the date has no year and the
        /// name is also an ordinary word ("2 may", "6 mar"): its line says
        /// whether it is a date (`PageLines.dates`).
        var ordinaryMonth: Range<Int>?
        /// A word follows that month's name ("2 may apply", "5 May at the
        /// latest").
        var wordFollows = false
        /// "de" or "of" joins the day to that month ("5 de mayo").
        var joined = false
        /// The month comes first and is "mar", which is also Tuesday
        /// shortened ("mar. 5"): March only where the page writes it so.
        var weekdayOrMonth = false
        /// A date's own word comes right before the day ("avant le 5 mars",
        /// "DUE 5 MAY").
        var introduced = false
        var hasNoYear: Bool { days.contains { $0.year == 0 } }

        func moved(by offset: Int) -> DateReading {
            var moved = self
            moved.range = (range.lowerBound + offset)..<(range.upperBound + offset)
            moved.ordinaryMonth = ordinaryMonth.map { ($0.lowerBound + offset)..<($0.upperBound + offset) }
            return moved
        }
    }

    /// The one date among the page's that means what `value` does.
    static func dateMatches(meaning value: String, among dates: [DateReading], in folded: String, language: Locale) -> [Range<Int>] {
        guard let given = dateSpans(in: foldedText(value)).first else { return [] }
        return writtenOneWay(dates.filter { agree(given, $0, language: language) }.map(\.range), in: folded)
    }

    /// Whether a date the page writes means what the value's does. Two dates
    /// in figures alone agree when their numbers are the same in the same
    /// order ("4/3/2026" for "04.03.2026"). Otherwise a date the page writes
    /// in figures means what the document's language reads it as; one it
    /// cannot read either way (an English page with no country) means
    /// nothing. Two figures after a month's name are its year only for a
    /// value that gives a year too: for one with none ("8 avr.") they may be
    /// something else, and the date is not shown without them.
    static func agree(_ given: DateReading, _ page: DateReading, language: Locale) -> Bool {
        if let a = given.figures, let b = page.figures {
            return a[0] == b[0] && a[1] == b[1] && fullYear(a[2]) == fullYear(b[2])
        }
        if page.shortYear, given.hasNoYear { return false }
        let meant = page.figures == nil ? page.days : language.days(ofFigures: page.figures ?? [])
        return shareADay(meant, given.days)
    }

    static func foldedText(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Whether the two sets of days have one in common; a day with no year
    /// is that month and day in any year.
    static func shareADay(_ a: Set<Day>, _ b: Set<Day>) -> Bool {
        a.contains { x in
            b.contains { y in x.month == y.month && x.day == y.day && (x.year == y.year || x.year == 0 || y.year == 0) }
        }
    }

    static func fullYear(_ year: Int) -> Int { year < 100 ? 2000 + year : year }

    /// Month names in English, French and Spanish, folded, with their
    /// numbers; shortened forms too.
    static let months: [String: Int] = {
        let names: [[String]] = [
            ["january", "jan", "janvier", "janv", "enero", "ene"],
            ["february", "feb", "fevrier", "fevr", "fev", "febrero"],
            ["march", "mar", "mars", "marzo"],
            ["april", "apr", "avril", "avr", "abril", "abr"],
            ["may", "mai", "mayo"],
            ["june", "jun", "juin", "junio"],
            ["july", "jul", "juillet", "juil", "julio"],
            ["august", "aug", "aout", "agosto", "ago"],
            ["september", "sep", "sept", "septembre", "septiembre", "setiembre"],
            ["october", "oct", "octobre", "octubre"],
            ["november", "nov", "novembre", "noviembre"],
            ["december", "dec", "decembre", "diciembre", "dic"],
        ]
        var table: [String: Int] = [:]
        for (index, forms) in names.enumerated() { for form in forms { table[form] = index + 1 } }
        return table
    }()

    /// Month names that are also ordinary words: "a late fee of 2 may
    /// apply", "mar" (the sea, and Tuesday shortened), Mars, mayonnaise.
    static let ordinaryWords: Set<String> = ["may", "mar", "mars", "mayo"]

    /// A word that brings in a date, right before its day: "le 5 mars au
    /// plus tard", "DUE 5 MAY AT THE LATEST" (QA (2), 2026-12-08). Never
    /// "of": "a late fee of 2 may apply".
    static let introducer = #"(?:^|[ :(])(?:le|au|du|el|al|del|dia|due|date|dated|by|before|until|avant|antes|hasta|fecha|vence|echeance|vencimiento)[:.]? $"#

    /// Words that follow "may" the verb.
    static let mayIsAVerb = #"^ (?:day|be|apply|not|also|have|incur|result|vary|change|occur|include|differ|accrue|become|need|require|take|cause|lead|only|still|attract)(?![\p{L}])"#

    /// An English date's word right before a month that comes first: "DUE
    /// MAR 5" is March, where "Échéance : mar. 5" may be Tuesday.
    static let englishIntroducer = #"(?:^|[ :(])(?:due|date|dated|by|before|until)[:.]? $"#

    /// Shortened month names. After one, two figures alone may be a year:
    /// "Apr 26" and "avr. 26" are 26 April or April 2026.
    static let shortMonths: Set<String> = ["jan", "janv", "ene", "feb", "fevr", "fev", "mar", "apr", "avr", "abr", "jun", "jul", "juil",
                                           "aug", "ago", "sep", "sept", "oct", "nov", "dec", "dic"]

    /// The dates written in folded text, in order: in figures ("14/03/2026",
    /// "2026-03-14", "4.3.26") or with a month's name ("5 mars 2026",
    /// "6 de marzo de 2026", "26 de abril del 2026", "March 9, 2026",
    /// "abril 26 del 2026", "1er avril 2026", "10th of April 2026",
    /// "26-Apr-2026", "26.abr.2026"), with a two-figure year after the
    /// month's name ("8 avr. 26", "11 Mar 26"), or with no year where the
    /// text gives none ("10 April", "8 avril", "April 10"). A date inside a
    /// longer one is the longer one's.
    static func dateSpans(in folded: String) -> [DateReading] {
        let ns = folded as NSString
        var found: [DateReading] = []
        func number(_ result: NSTextCheckingResult, _ group: Int) -> Int? {
            let range = result.range(at: group)
            return range.location == NSNotFound ? nil : Int(ns.substring(with: range))
        }
        func span(_ result: NSTextCheckingResult) -> Range<Int> {
            result.range.location..<(result.range.location + result.range.length)
        }
        for result in regex(#"(?<![\p{N}.,/-])(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?![\p{N}])"#, in: folded) {
            guard let y = number(result, 1), let m = number(result, 2), let d = number(result, 3),
                  let day = valid(y, m, d) else { continue }
            found.append(DateReading(range: span(result), days: [day], figures: nil))
        }
        for result in regex(#"(?<![\p{N}.,/-])(\d{1,2})([-/.])(\d{1,2})\2(\d{4}|\d{2})(?![\p{N}])"#, in: folded) {
            guard let a = number(result, 1), let b = number(result, 3), let y = number(result, 4) else { continue }
            let days = Set([valid(fullYear(y), b, a), valid(fullYear(y), a, b)].compactMap { $0 })
            guard !days.isEmpty else { continue }
            found.append(DateReading(range: span(result), days: days, figures: [a, b, y]))
        }
        let month = #"(\p{L}+)\.?"#
        let ordinal = #"(?:ero|er|st|nd|rd|th|º|°)?\.?"#
        func monthNumber(_ result: NSTextCheckingResult, _ group: Int) -> Int? {
            months[ns.substring(with: result.range(at: group))]
        }
        // 5 mars 2026, 6 de marzo de 2026, 26 de abril del 2026, 1er avril
        // 2026, 1ero de abril, 9th March 2026, 10th of April, 2026
        for result in regex(#"(?<![\p{N}\p{L}])(\d{1,2})"# + ordinal + #" (?:de |of )?"# + month + #",? (?:del? )?(\d{4})(?![\p{N}])"#, in: folded) {
            guard let d = number(result, 1), let m = monthNumber(result, 2),
                  let y = number(result, 3), let day = valid(y, m, d) else { continue }
            found.append(DateReading(range: span(result), days: [day], figures: nil))
        }
        /// Where the month's name is, when it is also an ordinary word.
        func ordinaryMonth(_ result: NSTextCheckingResult, _ group: Int) -> Range<Int>? {
            let name = result.range(at: group)
            return ordinaryWords.contains(ns.substring(with: name)) ? name.location..<(name.location + name.length) : nil
        }
        // March 9, 2026; March 9 2026; abril 26 del 2026
        for result in regex(#"(?<![\p{L}])"# + month + #" (\d{1,2})(?:st|nd|rd|th)?,? (?:del? )?(\d{4})(?![\p{N}])"#, in: folded) {
            guard let m = monthNumber(result, 1), let d = number(result, 2),
                  let y = number(result, 3), let day = valid(y, m, d) else { continue }
            found.append(DateReading(range: span(result), days: [day], figures: nil))
        }
        // 26-Apr-2026, 05-abr-2026, 26-avr.-26, 26/Apr/2026, 26.abr.2026
        for result in regex(#"(?<![\p{N}\p{L}])(\d{1,2})([-/.])"# + month + #"\2(\d{4}|\d{2})(?![\p{N}])"#, in: folded) {
            guard let d = number(result, 1), let m = monthNumber(result, 3),
                  let y = number(result, 4), let day = valid(fullYear(y), m, d) else { continue }
            found.append(DateReading(range: span(result), days: [day], figures: nil))
        }
        // Apr-26-2026
        for result in regex(#"(?<![\p{N}\p{L}])"# + month + #"([-/])(\d{1,2})\2(\d{4})(?![\p{N}])"#, in: folded) {
            guard let m = monthNumber(result, 1), let d = number(result, 3),
                  let y = number(result, 4), let day = valid(y, m, d) else { continue }
            found.append(DateReading(range: span(result), days: [day], figures: nil))
        }
        // A month's name and a two-figure year: 8 avr. 26, 9 mars 26, 11 Mar
        // 26, 5 de abr. del 26, 10 Apr '26 (QA (2), 2026-12-08: the year's
        // figures were read as the day). The figures are no year where more
        // of a number, a time or a currency follows ("8 avril 26,50 €", "8
        // avril 14:30"), or a year in four figures ("12 March 26, 2026").
        let yearEnds = #"(?![\p{N}\p{L}])(?![.,:/-]\p{N})(?! ?[%€$£])"#
        for result in regex(#"(?<![\p{N}\p{L}.,])(\d{1,2})"# + ordinal + #" (?:de |of )?"# + month + #",? (?:del? )?['’]?(\d{2})"# + yearEnds
                            + #"(?!,? \d{4}(?!\p{N}))"#, in: folded) {
            guard let d = number(result, 1), let m = monthNumber(result, 2),
                  let y = number(result, 3), let day = valid(fullYear(y), m, d) else { continue }
            found.append(DateReading(range: span(result), days: [day], figures: nil, shortYear: true))
        }
        // With no year: 10 April, 8 avril, 26 de abril, April 10, April 10th.
        // Never where what follows is written as a year: "8 avr. 26" is read
        // above, whole, or not at all. Never figures alone ("10/04" may be a
        // fraction).
        let noYearAfter = #"(?![\p{L}\p{N}])(?!,? (?:del? )?['’]?(?:\d{4}|\d{2})"# + yearEnds + ")"
        for result in regex(#"(?<![\p{N}\p{L}.,])(\d{1,2})"# + ordinal + #" (?:de |of )?"# + month + noYearAfter, in: folded) {
            guard let d = number(result, 1), let m = monthNumber(result, 2), let day = valid(2000, m, d) else { continue }
            // A month's name that is also a word: whether a word follows it
            // ("a late fee of 2 may apply", "by 5 May at the latest") and
            // whether "de" or "of" joins it to its day ("5 de mayo"). Its
            // line decides (`PageLines.dates`).
            var reading = DateReading(range: span(result), days: [Day(year: 0, month: m, day: day.day)], figures: nil,
                                      ordinaryMonth: ordinaryMonth(result, 2))
            if reading.ordinaryMonth != nil {
                reading.wordFollows = ns.substring(from: result.range.location + result.range.length)
                    .range(of: #"^ \p{L}"#, options: .regularExpression) != nil
                reading.joined = ns.substring(with: result.range).range(of: #" (?:de|of) "#, options: .regularExpression) != nil
                reading.introduced = ns.substring(to: result.range.location).range(of: introducer, options: .regularExpression) != nil
                // "instalments due 2 may be deferred", "a fee of 2 may apply":
                // the verb, whatever comes before it (QA (3), 2026-12-08).
                if ns.substring(with: result.range(at: 2)) == "may", ns.substring(from: result.range.location + result.range.length)
                    .range(of: mayIsAVerb, options: .regularExpression) != nil { continue }
            }
            found.append(reading)
        }
        // The month first. Never where a day's figure sits just before the
        // month: in "8 avr. 26" the 26 is the year, not the day. Never a
        // shortened month with two bare figures ("Apr 26", "avr. 26"): they
        // may be the year, and what could be read two ways is not read.
        for result in regex(#"(?<![\p{L}])"# + month + #" (\d{1,2})(st|nd|rd|th)?"# + noYearAfter, in: folded) {
            guard let m = monthNumber(result, 1), let d = number(result, 2), let day = valid(2000, m, d) else { continue }
            if shortMonths.contains(ns.substring(with: result.range(at: 1))), result.range(at: 2).length == 2,
               result.range(at: 3).location == NSNotFound { continue }
            // Never where a month's name follows the day: "mar. 5 mai" is
            // Tuesday 5 May, not 5 March (QA (2), 2026-12-08).
            let rest = ns.substring(from: result.range.location + result.range.length)
            if let next = regex(#"^\.?,? (?:de |of )?(\p{L}+)"#, in: rest).first,
               months[(rest as NSString).substring(with: next.range(at: 1))] != nil { continue }
            guard ns.substring(to: result.range.location)
                .range(of: #"(?<!\p{N})\p{N}{1,2}(?:ero|er|st|nd|rd|th|º|°)?\.?(?: | de | of |[-/.])$"#, options: .regularExpression) == nil
            else { continue }
            var reading = DateReading(range: span(result), days: [Day(year: 0, month: m, day: day.day)], figures: nil,
                                      ordinaryMonth: ordinaryMonth(result, 1), weekdayOrMonth: ns.substring(with: result.range(at: 1)) == "mar")
            reading.introduced = ns.substring(to: result.range.location).range(of: englishIntroducer, options: .regularExpression) != nil
            found.append(reading)
        }
        // A date read inside a longer one ("26 de abril" in "26 de abril del
        // 2026") is the longer one's. One with no year that overlaps a dated
        // one is not a date ("mar 10", Tuesday the 10th, in "mar 10 de marzo
        // de 2026"), nor is a two-figure year's that overlaps a four-figure
        // year's.
        let whole = found.filter { reading in
            !found.contains { other in
                other.range.count > reading.range.count
                    && other.range.lowerBound <= reading.range.lowerBound && reading.range.upperBound <= other.range.upperBound
            }
        }
        return whole.filter { reading in
            !whole.contains { other in
                other.range != reading.range && other.range.overlaps(reading.range) && !other.hasNoYear
                    && (reading.hasNoYear || (reading.shortYear && !other.shortYear))
            }
        }.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    static func valid(_ year: Int, _ month: Int, _ day: Int) -> Day? {
        guard (1...12).contains(month), (1...31).contains(day), (1900...2200).contains(year) else { return nil }
        var parts = DateComponents()
        parts.year = year; parts.month = month; parts.day = day
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: parts), calendar.component(.day, from: date) == day else { return nil }
        return Day(year: year, month: month, day: day)
    }

    // MARK: - Text

    /// The page's own words for `range` of its search text: with their
    /// accents and capitals, as the layout has them, where the words line up
    /// with the search text; the search text's otherwise.
    static func originalText(of range: Range<Int>, in layout: PageTextLayout, search: PageSearchText) -> String {
        let fallback = substring(search.folded, range)
        let fold = { (word: Substring) in
            word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        }
        let words = layout.text.split(whereSeparator: \.isWhitespace).filter { !fold($0).isEmpty }
        guard words.map(fold).joined(separator: " ") == search.folded else { return fallback }
        var result: [String] = []
        var offset = 0
        for word in words {
            let folded = fold(word)
            let span = offset..<(offset + folded.utf16.count)
            offset = span.upperBound + 1
            let overlap = span.clamped(to: range)
            guard !overlap.isEmpty else { continue }
            if overlap == span {
                result.append(String(word))
            } else if word.utf16.count == folded.utf16.count {
                // Part of a word ("7.25" in "£7.25"): the same units of it.
                let units = Array(word.utf16)[(overlap.lowerBound - span.lowerBound)..<(overlap.upperBound - span.lowerBound)]
                result.append(String(decoding: units, as: UTF16.self))
            } else {
                result.append(substring(search.folded, overlap))
            }
        }
        return result.isEmpty ? fallback : result.joined(separator: " ")
    }

    static func substring(_ text: String, _ range: Range<Int>) -> String {
        let ns = text as NSString
        let clamped = range.clamped(to: 0..<ns.length)
        return ns.substring(with: NSRange(location: clamped.lowerBound, length: clamped.count))
    }

    static func regex(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        return expression.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    static func matches(_ pattern: String, in text: String) -> [Range<Int>] {
        regex(pattern, in: text).map { $0.range.location..<($0.range.location + $0.range.length) }
    }

    /// Whether `range` is only part of a longer number: a decimal point or a
    /// thousands comma joins it to digits on one side ("56" in "7.56", "1" in
    /// "1,500"). A whole-word match alone would take it, since neither mark
    /// is a letter or a digit.
    static func isInsideANumber(_ range: Range<Int>, in text: String) -> Bool {
        let units = Array(text.utf16)
        func isDigit(_ index: Int) -> Bool { index >= 0 && index < units.count && (48...57).contains(units[index]) }
        func isJoin(_ index: Int) -> Bool { index >= 0 && index < units.count && (units[index] == 46 || units[index] == 44) }
        // "250.00" in "1'250.00" (QA (3), 2026-12-08).
        func isApostrophe(_ index: Int) -> Bool { index >= 0 && index < units.count && (units[index] == 39 || units[index] == 0x2019) }
        let before = range.lowerBound - 1, after = range.upperBound
        if isApostrophe(before), isDigit(before - 1), isDigit(range.lowerBound) { return true }
        return (isJoin(before) && isDigit(before - 1) && isDigit(range.lowerBound))
            || (isJoin(after) && isDigit(after + 1) && isDigit(range.upperBound - 1))
    }

    /// Whether the amount at `range` is a thousands group of a longer one:
    /// three figures after a space that follows the one to three figures a
    /// number starts with, on the same line ("800,00" in "4 800,00"; QA (2),
    /// 2026-12-07: it was shown as the tax). Not after another amount
    /// ("5,00 800,00" are two), and not where a line starts (`lineStarts`).
    /// For amounts only: an address may follow a figure ("Suite 4" above
    /// "100 Main Street").
    static func isAThousandsGroup(_ range: Range<Int>, in text: String, lineStarts: Set<Int>) -> Bool {
        let units = Array(text.utf16)
        func isDigit(_ index: Int) -> Bool { index >= 0 && index < units.count && (48...57).contains(units[index]) }
        let space = range.lowerBound - 1
        guard space >= 1, units[space] == 32, !lineStarts.contains(range.lowerBound),
              (0..<3).allSatisfy({ isDigit(range.lowerBound + $0) }), !isDigit(range.lowerBound + 3) else { return false }
        var start = space
        while start > 0, isDigit(start - 1) { start -= 1 }
        guard (1...3).contains(space - start) else { return false }
        return start == 0 || (units[start - 1] != 46 && units[start - 1] != 44)
    }
}

/// How a number is written: which mark is the decimal one.
enum NumberReading {
    /// Every value `text` can mean, in any of the three languages' ways:
    /// "1,500" is 1500 or 1.5, "5.80" is 5.8, "1.234,56" is 1234.56. Empty
    /// when it is no well-formed number.
    static func values(of text: String) -> [Decimal] {
        // An array, not a set: two equal decimals ("5.8", "5.80") need not
        // hash alike.
        var values: [Decimal] = []
        for value in [value(of: text, decimalMark: "."), value(of: text, decimalMark: ",")].compactMap({ $0 }) where !values.contains(value) {
            values.append(value)
        }
        return values
    }

    /// `text` read with `decimalMark` as the decimal mark and the other mark,
    /// a space or an apostrophe between thousands; nil when it is not
    /// written that way (groups of three, at most one decimal mark, last).
    static func value(of text: String, decimalMark: Character) -> Decimal? {
        let separators: Set<Character> = [".", ",", " ", "'", "’"]
        var integer = text
        var fraction = ""
        if let mark = text.lastIndex(of: decimalMark) {
            integer = String(text[..<mark])
            fraction = String(text[text.index(after: mark)...])
            guard !fraction.isEmpty, fraction.allSatisfy(\.isNumber) else { return nil }
        }
        guard !integer.isEmpty, integer.first?.isNumber == true, integer.last?.isNumber == true else { return nil }
        let groups = integer.split(omittingEmptySubsequences: false, whereSeparator: { separators.contains($0) })
        let marks = Set(integer.filter { separators.contains($0) })
        guard marks.count <= 1, !marks.contains(decimalMark) else { return nil }
        if groups.count > 1 {
            guard groups.dropFirst().allSatisfy({ $0.count == 3 }), (1...3).contains(groups[0].count) else { return nil }
        }
        let digits = groups.joined()
        guard digits.allSatisfy(\.isNumber) else { return nil }
        return Decimal(string: fraction.isEmpty ? digits : digits + "." + fraction, locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension Locale {
    /// What an amount written on a page in this language means: a mark with
    /// one or two figures after it is always decimal; a single mark with
    /// three is the language's (a comma is between thousands in English, a
    /// point in French and Spanish); nil for a number written no known way.
    func value(of text: String) -> Decimal? {
        let comma = NumberReading.value(of: text, decimalMark: ",")
        let point = NumberReading.value(of: text, decimalMark: ".")
        switch (comma, point) {
        case (nil, nil): return nil
        case (let value?, nil), (nil, let value?): return value
        case (let comma?, let point?):
            if comma == point { return comma }
            return language.languageCode?.identifier == "en" ? point : comma
        }
    }

    /// The days a date in figures alone means here: day first in French and
    /// Spanish and in English outside the United States; month first in the
    /// United States; both, kept only when they agree, where English has no
    /// country.
    func days(ofFigures figures: [Int]) -> Set<DetailMatching.Day> {
        guard figures.count == 3 else { return [] }
        let year = DetailMatching.fullYear(figures[2])
        let dayFirst = DetailMatching.valid(year, figures[1], figures[0])
        let monthFirst = DetailMatching.valid(year, figures[0], figures[1])
        let candidates = Set([dayFirst, monthFirst].compactMap { $0 })
        if candidates.count <= 1 { return candidates }
        guard language.languageCode?.identifier == "en" else { return dayFirst.map { [$0] } ?? [] }
        switch region?.identifier {
        case "US": return monthFirst.map { [$0] } ?? []
        case nil: return []
        default: return dayFirst.map { [$0] } ?? []
        }
    }
}
