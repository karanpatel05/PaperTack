import Foundation
import Testing
import PaperTackCore
@testable import PaperTackAI

/// Key details found on the page when the model rewrote them: an amount or a
/// date matched by what it means, shown as the page writes it, and nothing
/// taken that the page does not say or says two ways.
@Suite struct DetailMatchingTests {
    let english = Locale(identifier: "en")
    let british = Locale(identifier: "en_GB")
    let french = Locale(identifier: "fr_FR")
    let spanish = Locale(identifier: "es_ES")

    func page(_ lines: [String]) -> DocumentText.Page {
        EvaluationFixtures.document([lines]).pages[0]
    }

    func found(_ value: String, _ field: DetailField, _ lines: [String], _ language: Locale) -> String? {
        DetailMatching.find(value, field: field, on: page(lines), language: language)?.text
    }

    // MARK: - Amounts

    @Test func anAmountTheModelRewroteIsFoundAsThePageWritesIt() {
        #expect(found("5.80", .total, ["TOTAL TTC   5,80 €"], french) == "5,80")
        #expect(found("1234.56", .total, ["Total   1.234,56 €"], spanish) == "1.234,56")
        #expect(found("1500.00", .total, ["Net à payer   1 500,00 €"], french) == "1 500,00")
        #expect(found("1500", .total, ["Total due   1,500.00"], english) == "1,500.00")
        #expect(found("€2.75", .total, ["TOTAL   2,75 €"], french) == "2,75")
        #expect(found("5.8", .total, ["TOTAL   5,80"], french) == "5,80", "a figure dropped at the end is the same amount")
    }

    @Test func anAmountThatIsOnlyPartOfOneOrNotThereIsNotTaken() {
        #expect(found("580", .total, ["TOTAL   5,80 €"], french) == nil)
        #expect(found("1.234", .total, ["Total   1.234,56 €"], spanish) == nil, "only part of the number")
        #expect(found("12.40", .total, ["TOTAL   7.56"], english) == nil)
        #expect(found("56", .total, ["TOTAL   7.56"], english) == nil)
    }

    /// "1.500" is fifteen hundred or one and a half: with both on the page,
    /// written differently, neither is taken.
    @Test func anAmountThePageWritesTwoWaysIsDropped() {
        #expect(found("1.500", .total, ["Remise   1,50", "Total   1 500,00"], french) == nil)
        #expect(found("7.56", .total, ["Subtotal  7,56", "TOTAL  7,56"], french) == "7,56", "written the same way twice is one value")
    }

    /// A single mark with three figures after it is the language's: between
    /// thousands in English, decimal in French.
    @Test func aSingleMarkWithThreeFiguresIsTheLanguages() {
        #expect(english.value(of: "1,500") == 1500)
        #expect(french.value(of: "1,500") == Decimal(string: "1.5"))
        #expect(spanish.value(of: "1.500") == 1500)
        #expect(english.value(of: "04 72 18 33 90") == nil)
    }

    @Test func anAmountIsShownWithoutItsLabelOrCurrency() {
        #expect(found("TOTAL £7.25", .total, ["TOTAL   £7.25"], english) == "7.25")
        #expect(found("VAT 20% 1.26", .tax, ["VAT 20%   1.26"], english) == "1.26")
        #expect(found("Thank you", .total, ["Thank you"], english) == nil)
    }

    // MARK: - Dates

    @Test func aDateTheModelRewroteIsFoundAsThePageWritesIt() {
        #expect(found("2026-03-14", .date, ["Le 14/03/2026 à 08:15"], french) == "14/03/2026")
        #expect(found("March 14, 2026", .date, ["Date: 03/14/2026  10:42"], english) == "03/14/2026")
        #expect(found("6 de marzo de 2026", .date, ["Fecha: 06/03/2026"], spanish) == "06/03/2026")
        #expect(found("2026-04-01", .dueDate, ["Due date: 1 April 2026"], english) == "1 April 2026")
        #expect(found("4/3/2026", .date, ["Fecha 04.03.2026"], spanish) == "04.03.2026", "the same figures in the same order")
        #expect(found("5 March 2026", .date, ["Date : 5 mars 2026"], french) == "5 mars 2026")
        #expect(found("2026-02-05", .date, ["Le 5 février 2026"], french) == "5 février 2026", "with its accent")
    }

    /// "03/04/2026" is March or April: an English page with no country says
    /// neither; Britain says April's 3rd; the United States, March's 4th.
    @Test func aDateInFiguresMeansWhatItsLanguageReadsItAs() {
        #expect(found("2026-04-03", .date, ["Date 03/04/2026"], english) == nil)
        #expect(found("2026-04-03", .date, ["Date 03/04/2026"], british) == "03/04/2026")
        #expect(found("2026-04-03", .date, ["Date 03/04/2026"], Locale(identifier: "en_US")) == nil)
        #expect(found("2026-03-04", .date, ["Date 03/04/2026"], Locale(identifier: "en_US")) == "03/04/2026")
        #expect(found("2026-03-15", .date, ["Le 14/03/2026"], french) == nil, "another day")
    }

    @Test func aDateIsShownWithoutItsTime() {
        #expect(found("14/03/2026 09:05", .date, ["Fecha: 14/03/2026 09:05"], spanish) == "14/03/2026")
        #expect(found("Thank you", .date, ["Thank you"], english) == nil, "words alone are no date")
    }

    // MARK: - Shapes

    @Test func aValueOfTheWrongShapeIsDropped() {
        let invoice = ["Northwind Joinery Ltd", "Bill to: Elm Street Studio"]
        #expect(found("Elm Street Studio", .supplier, invoice, english) == nil, "the customer is not the supplier")
        #expect(found("Northwind Joinery Ltd", .supplier, invoice, english) == "Northwind Joinery Ltd")
        #expect(found("Studio des Quais", .supplier, ["Client : Studio des Quais"], french) == nil)
        #expect(found("Librería El Faro", .supplier, ["Facturar a: Librería El Faro"], spanish) == nil)
        let card = ["Maya Okafor", "maya.okafor@fieldstone.example", "fieldstone.example", "12 Quay Road, Portsmouth"]
        #expect(found("fieldstone.example", .address, card, english) == nil, "a web address is no postal address")
        #expect(found("12 Quay Road, Portsmouth", .address, card, english) == "12 Quay Road, Portsmouth")
        #expect(found("fieldstone.example", .website, card, english) == "fieldstone.example")
        #expect(found("Maya Okafor", .email, card, english) == nil)
        #expect(found("4417", .phone, ["Card ending 4417"], english) == nil)
    }

    /// A currency the model names another way ("EUR" for a printed "€") is
    /// found as the page writes it; a symbol touching its amount is found.
    @Test func aCurrencyIsFoundAsThePageWritesIt() {
        #expect(found("EUR", .currency, ["Total TTC   8,40 €"], french) == "€")
        #expect(found("GBP", .currency, ["TOTAL   £7.25"], english) == "£")
        #expect(found("£", .currency, ["TOTAL   £7.25"], english) == "£")
        #expect(found("euros", .currency, ["Total 576,00 EUR"], french) == "EUR")
        #expect(found("USD", .currency, ["TOTAL   7.56"], english) == nil, "no currency printed")
        #expect(found("CAD", .currency, ["Amount due $358.05"], english) == nil, "a dollar is not said to be Canadian")
        #expect(found("Total", .currency, ["Total 576,00 EUR"], french) == nil)
    }

    /// A total is never a subtotal or an amount before tax (QA's case:
    /// "Base imponible 1.020,30" kept as the total). Written on both lines,
    /// it is the total line's.
    @Test func aTotalIsNotASubtotalOrABaseBeforeTax() {
        let factura = ["Base imponible   1.020,30", "IVA 21 %           214,26", "Total            1.234,56 €"]
        // Never the base itself; the page's one total after it steps in
        // (since 2026-12-09; nothing was shown before).
        #expect(found("1.020,30", .total, factura, spanish) == "1.234,56")
        #expect(found("1020.30", .total, factura, spanish) == "1.234,56")
        #expect(found("1.234,56", .total, factura, spanish) == "1.234,56")
        // The pre-tax amount is never the total; the page's TTC line is (PM, 2026-12-07).
        #expect(found("480,00", .total, ["Total HT   480,00", "TVA 20 %   96,00", "Total TTC   576,00 €"], french) == "576,00")
        #expect(found("2,75", .total, ["Sous-total   2,75"], french) == nil)
        #expect(found("1.020,30", .tax, factura, spanish) == nil, "nor is a base amount the tax")
        let receipt = page(["Subtotal            7.56", "TOTAL               7.56"])
        let total = DetailMatching.find("7.56", field: .total, on: receipt, language: english)
        let folded = receipt.layout.searchText.folded as NSString
        #expect(total?.range.lowerBound == folded.range(of: "total 7.56", options: .backwards).location + 6, "the total line's, not the subtotal's")
    }

    /// An amount or a date is kept only where the page labels it as the
    /// field the model put it under (PM and QA, 2026-12-07).
    @Test func aValueMustBeLabelledAsItsField() {
        let factura = ["Factura n.º CR-2026-031", "Fecha: 6 de marzo de 2026", "Vencimiento: 5 de abril de 2026",
                       "Mesa de roble a medida   900,00", "IVA 21 %                 189,00", "Total                  1.089,00 €"]
        #expect(found("900,00", .total, factura, spanish) == nil, "an item's price is no total")
        #expect(found("189,00", .total, factura, spanish) == nil, "the tax is no total")
        #expect(found("1.089,00", .total, factura, spanish) == "1.089,00")
        #expect(found("900,00", .tax, factura, spanish) == nil)
        #expect(found("189,00", .tax, factura, spanish) == "189,00")
        #expect(found("5 de abril de 2026", .date, factura, spanish) == nil, "the due date is not the invoice's date")
        #expect(found("5 de abril de 2026", .dueDate, factura, spanish) == "5 de abril de 2026")
        #expect(found("6 de marzo de 2026", .dueDate, factura, spanish) == nil)
        #expect(found("6 de marzo de 2026", .date, factura, spanish) == "6 de marzo de 2026")
        // The label on the line before.
        #expect(found("7.56", .total, ["TOTAL", "7.56"], english) == "7.56")
        // Labels in each language.
        #expect(found("358.05", .total, ["Amount due          $358.05"], english) == "358.05")
        #expect(found("1 500,00", .total, ["Net à payer         1 500,00 €"], french) == "1 500,00")
        #expect(found("11/04/2026", .dueDate, ["À régler avant le 11/04/2026"], french) == "11/04/2026")
        #expect(found("0,44", .tax, ["dont TVA              0,44"], french) == "0,44")
        // French and Spanish label forms (QA (2), 2026-12-07): an elision's
        // apostrophe, straight or curly, and a dotted abbreviation.
        #expect(found("8 avril 2026", .dueDate, ["Date d'échéance : 8 avril 2026"], french) == "8 avril 2026")
        #expect(found("8 avril 2026", .dueDate, ["Date d’échéance : 8 avril 2026"], french) == "8 avril 2026")
        #expect(found("5 mars 2026", .date, ["Date d'émission : 5 mars 2026"], french) == "5 mars 2026")
        #expect(found("8 avril 2026", .date, ["Date d'échéance : 8 avril 2026"], french) == nil, "the due date is not the date")
        #expect(found("96,00", .tax, ["T.V.A. 20 %   96,00"], french) == "96,00")
        #expect(found("189,00", .tax, ["I.V.A. 21 %   189,00"], spanish) == "189,00")
        #expect(found("576,00", .total, ["Total T.T.C.   576,00 €"], french) == "576,00")
        #expect(found("480,00", .total, ["Total H.T.   480,00"], french) == nil, "before tax, dotted")
        // A date with no label at all is still a receipt's date.
        #expect(found("14/03/2026", .date, ["14/03/2026 18:22  Till 2"], british) == "14/03/2026")
    }

    /// A pre-tax amount is never shown as the total (QA (2), 2026-12-07:
    /// three of eight invoices did): any word before it can say so, and the
    /// final amount (TTC, con IVA, incl., à payer, amount due) wins.
    @Test func aPreTaxAmountIsNeverTheTotal() {
        let fr = ["Remplacement chauffe-eau   1 020,30", "Total hors taxes           1 020,30", "TVA 20 %   204,06", "Total TTC   1 224,36 €"]
        let es = ["Reparación de caldera   1.020,30", "Total sin IVA   1.020,30", "IVA 21 %   214,26", "Total con IVA   1.234,56 €"]
        let en = ["Website redesign     1,020.30", "Total excl. VAT      1,020.30", "VAT (20%)   204.06", "Total incl. VAT      1,224.36"]
        #expect(found("1 020,30", .total, fr, french) == "1 224,36", "the final amount wins")
        #expect(found("1.020,30", .total, es, spanish) == "1.234,56")
        #expect(found("1,020.30", .total, en, english) == "1,224.36")
        #expect(found("1 224,36", .total, fr, french) == "1 224,36")
        // No final line: a total under a pre-tax word is dropped, and so is
        // one with a larger total after it.
        #expect(found("1,020.30", .total, ["Shelving   1,020.30", "Total before tax   1,020.30", "Sales tax 8%   81.62"], english) == nil)
        #expect(found("640,00", .total, ["Importe neto   640,00", "IVA 21 %   134,40", "Importe total   774,40 €"], spanish) == "774,40",
                "neto is before tax, and with no TTC-like line nothing else is taken for it")
        #expect(found("774,40", .total, ["Importe neto   640,00", "IVA 21 %   134,40", "Importe total   774,40 €"], spanish) == "774,40")
        #expect(found("640,00", .total, ["Total   640,00", "IVA 21 %   134,40", "Total factura   774,40 €"], spanish) == nil,
                "a larger total after it: none rather than a wrong one")
        // The amount due is no net before tax.
        #expect(found("1 500,00", .total, ["Net à payer   1 500,00 €"], french) == "1 500,00")
        #expect(found("1.234,56", .total, ["Neto a pagar   1.234,56 €"], spanish) == "1.234,56")
        // A due date after the total is no larger total.
        #expect(found("7.56", .total, ["TOTAL   7.56", "Due date: 10 April 2026"], english) == "7.56")
        // Two different final amounts: none.
        // The model's total passed its label: it stands (QA (2), 2026-12-07).
        #expect(found("576,00", .total, ["Total TTC   576,00 €", "Net à payer   600,00 €"], french) == "576,00")
    }

    /// QA (2)'s 19 cases on `282bb4f` (2026-12-07), with the scripted model
    /// giving the right total each time: a final line, a day count, a zero
    /// balance or a tax line must never replace it, and a right one must not
    /// be dropped for a later count, saving, deposit or balance.
    @Test func theModelsRightTotalIsNeverReplacedOrDropped() {
        let us = Locale(identifier: "en_US")
        // Shown wrong on 282bb4f.
        #expect(found("7.25", .total, ["TOTAL £7.25", "VAT incl. 1.21"], british) == "7.25")
        #expect(found("7.25", .total, ["Total 7.25", "incl. VAT @ 20% 1.21"], british) == "7.25")
        #expect(found("15,45", .total, ["TOTAL 15,45 €", "IVA incl. 1,40"], spanish) == "15,45")
        #expect(found("8,40", .total, ["TOTAL 8,40 €", "TVA incl. 0,44"], french) == "8,40")
        #expect(found("33,40", .total, ["TOTAL 33,40 €", "Payé par carte 33,40", "Reste à payer 0,00"], french) == "33,40")
        #expect(found("1.234,56", .total, ["Total 1.234,56 €", "A pagar en 30 días"], spanish) == "1.234,56")
        #expect(found("1,224.36", .total, ["Total 1,224.36", "Amount due within 30 days"], british) == "1,224.36")
        // Dropped on 282bb4f.
        #expect(found("576,00", .total, ["Total TTC 576,00 €", "À payer sous 30 jours"], french) == "576,00")
        #expect(found("1 224,36", .total, ["Total TTC 1 224,36 €", "Acompte versé 500,00", "Reste à payer 724,36 €"], french) == "1 224,36")
        #expect(found("7.56", .total, ["TOTAL 7.56", "TOTAL NUMBER OF ITEMS SOLD = 14"], us) == "7.56")
        #expect(found("54.20", .total, ["TOTAL 54.20", "Total savings 61.35"], us) == "54.20")
        #expect(found("14,50", .total, ["Menú del día (precio con IVA) 12,00", "Bebida (precio con IVA) 2,50", "TOTAL 14,50 €"], spanish) == "14,50")
        #expect(found("12,00", .total, ["Menú del día (precio con IVA) 12,00", "Bebida (precio con IVA) 2,50", "TOTAL 14,50 €"], spanish) == nil,
                "an item's price is no total")
        #expect(found("480,00", .total, ["Total HT 480,00 €", "TVA non applicable, art. 293 B du CGI"], french) == "480,00",
                "no VAT: the HT amount is the total")
        #expect(found("12,15", .total, ["Sous-total 13,50", "Remise -1,35", "TOTAL NET 12,15 €"], french) == "12,15")
        #expect(found("108.00", .total, ["Total incl. tax 108.00", "Amount paid 108.00", "Balance due 0.00"], us) == "108.00")
        // Right on 282bb4f, and still.
        #expect(found("1.21", .tax, ["TOTAL £7.25", "VAT incl. 1.21"], british) == "1.21")
        #expect(found("1 020,30", .total, ["Total HT 1 020,30", "TVA 204,06", "Total TTC 1 224,36 €"], french) == "1 224,36")
        #expect(found("28.00", .total, ["Total 24.00", "Tip 4.00", "Total with tip 28.00"], us) == "28.00")
        #expect(found("7.56", .total, ["Subtotal 6.30", "VAT 20% 1.26", "TOTAL 7.56"], british) == "7.56")
    }

    /// An amount must be written as money, never a bare number, and is never
    /// nothing; "TVA non applicable" means no tax value (PM, 2026-12-07: the
    /// tax was shown as 293 from "art. 293 B du CGI").
    @Test func anAmountIsMoneyAndANoTaxPageHasNoTax() {
        let invoice = ["Total HT 480,00 €", "TVA non applicable, art. 293 B du CGI", "Paiement à 30 jours"]
        #expect(found("TVA non applicable, art. 293 B du CGI", .tax, invoice, french) == nil)
        #expect(found("293", .tax, invoice, french) == nil)
        #expect(found("30", .total, invoice, french) == nil)
        #expect(found("0.00", .tax, ["TAX 0.00", "TOTAL 7.56"], Locale(identifier: "en_US")) == nil, "a tax of nothing is not shown")
        #expect(found("0,00", .total, ["Reste à payer 0,00"], french) == nil)
        #expect(found("20", .tax, ["IVA 20 %   189,00"], spanish) == nil, "a rate is no amount")
        #expect(found("15", .total, ["TOTAL 15 €"], french) == "15", "a currency beside it makes it money")
        #expect(found("204,06", .total, ["Total TVA 204,06", "Total TTC 1 224,36 €"], french) == "1 224,36", "the tax's own total is no total")
        // Before a discount (QA (2), 2026-12-07).
        let canada = Locale(identifier: "fr_CA")
        #expect(found("50,00", .total, ["Total avant rabais 50,00", "Rabais -5,00", "Total 45,00 $"], canada) == nil)
        #expect(found("45,00", .total, ["Total avant rabais 50,00", "Rabais -5,00", "Total 45,00 $"], canada) == "45,00")
        #expect(found("50,00", .total, ["Total antes de descuento 50,00", "Descuento -5,00", "Total 45,00 €"], spanish) == nil)
        #expect(found("50.00", .total, ["Total before discount 50.00", "Discount -5.00", "Total 45.00"], english) == nil)
    }

    /// A due date is a calendar date the page writes; a payment term alone
    /// ("within 14 days") gives no due date (QA (2), 2026-12-07).
    @Test func aDueDateIsACalendarDateNeverATerm() {
        #expect(found("14 days", .dueDate, ["Payment due within 14 days"], english) == nil)
        #expect(found("15 días", .dueDate, ["Vencimiento: 15 días"], spanish) == nil)
        #expect(found("30 jours", .dueDate, ["Échéance : 30 jours fin de mois"], french) == nil)
        #expect(found("30 days of the invoice date", .dueDate, ["Amount due within 30 days of the invoice date"], english) == nil)
        #expect(found("10 April 2026", .dueDate, ["Due date: 10 April 2026"], english) == "10 April 2026")
        #expect(found("2026-04-11", .dueDate, ["Échéance : 11/04/2026"], french) == "11/04/2026")
        #expect(found("15/04/2026", .dueDate, ["Payment due within 30 days", "Due date: 15/04/2026"], british) == "15/04/2026",
                "the date is taken, not the term")
    }

    /// The Due Date and the Date read the same ways of writing a date:
    /// "del" before the year (Mexico), a month's name between hyphens, "of"
    /// and ordinals, and a date with no year where the page gives none. A
    /// date that also holds a shorter one ("26 de abril" in "26 de abril del
    /// 2026") is read whole (QA (2), 2026-12-07).
    @Test func bothDateFieldsReadEveryFormOfADate() {
        let mexico = Locale(identifier: "es_MX")
        let us = Locale(identifier: "en_US")
        for field in [DetailField.dueDate, .date] {
            let label = field == .dueDate ? "Fecha de vencimiento:" : "Fecha:"
            let due = field == .dueDate ? "Due date:" : "Date:"
            let echeance = field == .dueDate ? "Échéance :" : "Date :"
            let vencimiento = field == .dueDate ? "Vencimiento:" : "Fecha:"
            #expect(found("26 de abril del 2026", field, ["\(label) 26 de abril del 2026"], mexico) == "26 de abril del 2026")
            #expect(found("2026-04-26", field, ["\(label) 26 de abril del 2026"], mexico) == "26 de abril del 2026")
            #expect(found("26-Apr-2026", field, ["\(due) 26-Apr-2026"], english) == "26-Apr-2026")
            #expect(found("2026-04-26", field, ["\(due) 26-Apr-2026"], english) == "26-Apr-2026")
            #expect(found("April 26, 2026", field, ["\(due) Apr-26-2026"], us) == "Apr-26-2026")
            #expect(found("05-abr-2026", field, ["\(vencimiento) 05-abr-2026"], spanish) == "05-abr-2026")
            #expect(found("2026-04-05", field, ["\(vencimiento) 05-abr-2026"], spanish) == "05-abr-2026")
            #expect(found("2026-04-26", field, ["\(echeance) 26-avr.-26"], french) == "26-avr.-26")
            #expect(found("10th of April 2026", field, ["\(due) the 10th of April 2026"], british) == "10th of April 2026")
            #expect(found("2026-04-10", field, ["\(due) the 10th of April, 2026"], british) == "10th of April, 2026")
            #expect(found("2026-04-01", field, ["\(label) 1ero de abril del 2026"], mexico) == "1ero de abril del 2026")
            // No year on the page: the page's words, whatever year the model added.
            #expect(found("10 April", field, ["\(due) 10 April"], british) == "10 April")
            #expect(found("8 avril", field, ["\(echeance) 8 avril"], french) == "8 avril")
            #expect(found("2026-04-08", field, ["\(echeance) 8 avril"], french) == "8 avril")
            #expect(found("April 10", field, ["\(due) April 10"], us) == "April 10")
            #expect(found("2026-04-10", field, ["\(due) April 10th"], us) == "April 10th")
            // A year the page gives is never cut off.
            #expect(found("2026-04-10", field, ["\(due) 10 April 2026"], british) == "10 April 2026")
            #expect(found("2026-03-10", field, ["\(vencimiento) mar 10 de marzo de 2026"], spanish) == "10 de marzo de 2026",
                    "\"mar\" is Tuesday here, not March 10")
            // Not the same day.
            #expect(found("2026-04-09", field, ["\(due) 10 April"], british) == nil)
        }
        // A term is still no due date, in any of these forms.
        #expect(found("Net 30", .dueDate, ["Terms: Net 30"], us) == nil)
        #expect(found("30", .dueDate, ["Terms: Net 30"], us) == nil)
        #expect(found("30 días", .dueDate, ["Vencimiento: 30 días naturales"], mexico) == nil)
        // The term on one line, the date on another, and the model gave
        // only the term: no Due Date (not inferred from the other line).
        #expect(found("30 days", .dueDate, ["Terms: 30 days", "Due date: 26-Apr-2026"], english) == nil)
    }

    /// A month's name with a two-figure year is read whole, in both date
    /// fields: "8 avr. 26" is 8 April 2026, never "avr. 26" (QA (2),
    /// 2026-12-08: `6bb0060` read the year's figures as the day). What is
    /// shown is the date as the page writes it, or nothing.
    @Test func aTwoFigureYearStaysWithItsDate() {
        let us = Locale(identifier: "en_US"), mexico = Locale(identifier: "es_MX")
        for field in [DetailField.dueDate, .date] {
            let due = field == .dueDate ? "Due date:" : "Date:"
            let echeance = field == .dueDate ? "Échéance :" : "Date :"
            let vencimiento = field == .dueDate ? "Vencimiento:" : "Fecha:"
            // As the model copies it, and as it rewrites it.
            #expect(found("8 avr. 26", field, ["\(echeance) 8 avr. 26"], french) == "8 avr. 26")
            #expect(found("2026-04-08", field, ["\(echeance) 8 avr. 26"], french) == "8 avr. 26")
            #expect(found("8 avril 2026", field, ["\(echeance) 8 avr. 26"], french) == "8 avr. 26")
            #expect(found("9 mars 26", field, ["\(echeance) 9 mars 26"], french) == "9 mars 26")
            #expect(found("2026-03-09", field, ["\(echeance) 9 mars 26"], french) == "9 mars 26")
            #expect(found("10 Apr 26", field, ["\(due) 10 Apr 26"], english) == "10 Apr 26")
            #expect(found("11 Mar 26", field, ["\(due) 11 Mar 26"], english) == "11 Mar 26")
            #expect(found("2026-03-11", field, ["\(due) 11 Mar 26"], us) == "11 Mar 26")
            #expect(found("26 Apr 26", field, ["\(due) 26 Apr 26"], english) == "26 Apr 26")
            #expect(found("2026-04-26", field, ["\(due) 26 Apr 26"], english) == "26 Apr 26")
            #expect(found("6 mar 26", field, ["\(vencimiento) 6 mar 26"], spanish) == "6 mar 26")
            #expect(found("5 abr 26", field, ["\(vencimiento) 5 abr 26"], spanish) == "5 abr 26")
            #expect(found("2026-04-05", field, ["\(vencimiento) 5 abr 26"], spanish) == "5 abr 26")
            #expect(found("2026-04-05", field, ["\(vencimiento) 5 de abr. del 26"], mexico) == "5 de abr. del 26")
            #expect(found("2026-04-10", field, ["\(due) Tue 10th Apr 26"], english) == "10th Apr 26")
            // Never a part of it, whoever cut it: the year's figures are not
            // the day, and the date is not shown without its year.
            #expect(found("avr. 26", field, ["\(echeance) 8 avr. 26"], french) == nil)
            #expect(found("2026-04-26", field, ["\(echeance) 8 avr. 26"], french) == nil)
            #expect(found("mars 26", field, ["\(echeance) 9 mars 26"], french) == nil)
            #expect(found("Mar 26", field, ["\(due) 11 Mar 26"], english) == nil)
            #expect(found("Apr 26", field, ["\(due) 26 Apr 26"], english) == nil)
            #expect(found("abr 26", field, ["\(vencimiento) 5 abr 26"], spanish) == nil)
            #expect(found("8 avr.", field, ["\(echeance) 8 avr. 26"], french) == nil)
            #expect(found("2025-04-08", field, ["\(echeance) 8 avr. 26"], french) == nil, "another year")
            #expect(found("31 avr. 26", field, ["\(echeance) 31 avr. 26"], french) == (field == .date ? "31 avr. 26" : nil),
                    "no such day: never \"avr. 26\"; the Date keeps what it can't read")
            // Figures after a date that are no year: an amount, a time. Never
            // across two lines.
            #expect(found("8 avril", field, ["\(echeance) 8 avril   26,50 €"], french) == "8 avril")
            #expect(found("14 mars", field, ["\(echeance) 14 mars 09:05"], french) == "14 mars")
            #expect(found("2026-03-14", field, ["\(echeance) 14 mars 09:05"], french) == "14 mars")
            #expect(found("8 avril", field, ["\(echeance) 8 avril", "26 rue des Lilas"], french) == "8 avril")
            #expect(found("2026-04-08", field, ["\(echeance) 8 avril", "26 rue des Lilas"], french) == "8 avril")
            #expect(found("2026-03-09", field, ["Suite 12", "\(due) March 9, 2026"], us) == "March 9, 2026")
            // A four-figure year beside it wins.
            #expect(found("2026-03-26", field, ["\(due) 12 March 26, 2026"], us) == "March 26, 2026")
            // The month first with no year is still read where no day comes
            // before it and its figures can only be a day.
            #expect(found("April 26", field, ["\(due) April 26"], us) == "April 26")
            #expect(found("2026-04-26", field, ["\(due) April 26th"], us) == "April 26th")
            #expect(found("2026-04-26", field, ["\(due) Apr 26th"], us) == "Apr 26th")
            #expect(found("Apr 5", field, ["\(due) Apr 5"], us) == "Apr 5")
            // "Apr 26" and "avr. 26" alone are 26 April or April 2026: no
            // day is read from them. The Date keeps them as written, as it
            // does "March 2026"; a Due Date is a day or nothing.
            #expect(found("2026-04-26", field, ["\(due) Apr 26"], us) == nil)
            #expect(found("Apr 26", field, ["\(due) Apr 26"], us) == (field == .date ? "Apr 26" : nil))
            #expect(found("avr. 26", field, ["\(echeance) avr. 26"], french) == (field == .date ? "avr. 26" : nil))
            #expect(found("abr 26", field, ["\(vencimiento) abr 26"], spanish) == (field == .date ? "abr 26" : nil))
            // A receipt's date with its time.
            #expect(found("14 MAR 26", field, ["\(due) 14 MAR 26 09:05"], english) == "14 MAR 26")
            #expect(found("2026-03-14", field, ["\(due) 14 MAR 26 09:05"], english) == "14 MAR 26")
            #expect(found("9 mars 26", field, ["\(echeance) le 9 mars 26 à 14h30"], french) == "9 mars 26")
            // Two more forms: dots, and the month first with "del".
            #expect(found("26.abr.2026", field, ["\(vencimiento) 26.abr.2026"], spanish) == "26.abr.2026")
            #expect(found("2026-04-26", field, ["\(vencimiento) 26.abr.2026"], spanish) == "26.abr.2026")
            #expect(found("abril 26 del 2026", field, ["\(vencimiento) abril 26 del 2026"], mexico) == "abril 26 del 2026")
            #expect(found("2026-04-26", field, ["\(vencimiento) abril 26 del 2026"], mexico) == "abril 26 del 2026")
            #expect(found("2026-04-26", field, ["\(vencimiento) abril 26 de 2026"], mexico) == "abril 26 de 2026")
        }
    }

    /// A month's name that is also an ordinary word ("may", "mar", "mars",
    /// "mayo") is a date with no year only where the line bears it out: no
    /// word follows it, and the line has a date's label or the page writes
    /// it with a capital (QA (2), 2026-12-08: "A late fee of 2 may apply"
    /// gave a due date of 2 May).
    @Test func aMonthsNameThatIsAlsoAWordNeedsItsLine() {
        let us = Locale(identifier: "en_US")
        #expect(found("2 may", .dueDate, ["Payment due in 30 days. A late fee of 2 may apply"], english) == nil)
        #expect(found("2 May", .dueDate, ["Payment due in 30 days. A late fee of 2 may apply"], english) == nil)
        #expect(found("2026-05-02", .dueDate, ["Payment due in 30 days. A late fee of 2 may apply"], english) == nil)
        #expect(found("2 may", .dueDate, ["Late payment: a fee of 2 may", "apply to overdue accounts"], english) == nil, "the sentence goes on")
        #expect(found("2 may", .date, ["A late fee of 2 may apply"], english) == nil)
        #expect(found("30 may", .dueDate, ["Payment terms: interest of up to 30 may be charged"], english) == nil)
        // The invoice's own date is not "written two ways" by it.
        #expect(found("05/02/2026", .date, ["Date: 05/02/2026", "A late fee of 2 may apply"], us) == "05/02/2026")
        #expect(found("2026-05-02", .date, ["Date: 05/02/2026", "A late fee of 2 may apply"], us) == "05/02/2026")
        #expect(found("2026-04-26", .dueDate, ["Due date: 26th April 2026", "A late fee of 2 may apply"], british) == "26th April 2026")
        // A date: with a year, a label on its line, or a capital.
        #expect(found("2 May 2026", .dueDate, ["Payment due 2 May 2026 by transfer"], british) == "2 May 2026")
        #expect(found("2 May", .dueDate, ["Due date: 2 May"], british) == "2 May")
        #expect(found("2026-05-02", .dueDate, ["Due date: 2 May"], british) == "2 May")
        #expect(found("2 may", .dueDate, ["due date: 2 may"], british) == "2 may")
        #expect(found("2 May", .date, ["Leeds, 2 May"], british) == "2 May")
        #expect(found("2 may", .date, ["see you 2 may"], british) == nil)
        #expect(found("9 mars", .date, ["Date : 9 mars"], french) == "9 mars")
        #expect(found("2026-03-09", .date, ["Date : 9 mars"], french) == "9 mars")
        #expect(found("6 mar", .dueDate, ["Vencimiento: 6 mar"], spanish) == "6 mar")
        #expect(found("1 de mayo", .date, ["Fecha: 1 de mayo"], spanish) == "1 de mayo")
        #expect(found("May 2", .dueDate, ["Due date: May 2"], us) == "May 2")
    }

    /// QA (2)'s scripted leftovers after `9028ff7` (2026-12-07): the model
    /// has to err first for these.
    @Test func savingsAThousandsGroupAndTotalLinesAreNeverTheValue() {
        // Savings are no total.
        #expect(found("12,35", .total, ["TOTAL 54,20 €", "Total ahorrado hoy 12,35 €"], spanish) == nil)
        #expect(found("3,20", .total, ["TOTAL 21,80 €", "Total économisé 3,20 €"], french) == nil)
        #expect(found("54,20", .total, ["TOTAL 54,20 €", "Total ahorrado hoy 12,35 €"], spanish) == "54,20")
        // No number from inside "4 800,00".
        #expect(found("800,00", .tax, ["TVA 20 %   800,00 €", "Total TTC   4 800,00 €"], french) == "800,00")
        #expect(found("800,00", .tax, ["Total TTC   4 800,00 €"], french) == nil)
        #expect(found("800,00", .tax, ["TVA 20 %   4 800,00 €"], french) == nil, "the tax's own thousands")
        #expect(found("4800.00", .tax, ["TVA 20 %   4 800,00 €"], french) == "4 800,00")
        #expect(found("4 800,00", .total, ["TVA 20 %   800,00 €", "Total TTC   4 800,00 €"], french) == "4 800,00")
        #expect(found("800,00", .total, ["Total   4 800,00 €"], french) == nil)
        #expect(found("800", .total, ["Total   4 800,00 €"], french) == nil)
        #expect(found("224,36", .total, ["Total 1 224,36 €"], french) == nil)
        // The model's piece is dropped; a final line then steps in.
        #expect(found("800,00", .total, ["Total TTC   4 800,00 €"], french) == "4 800,00")
        #expect(found("224,36", .total, ["Total TTC 1 224,36 €"], french) == "1 224,36")
        #expect(found("4800", .total, ["Total TTC   4 800,00 €"], french) == "4 800,00")
        // Two amounts side by side or on two lines are two; an address or a
        // number after a figure is not an amount's thousands.
        #expect(found("120,00", .tax, ["Remise 5,00   TVA 120,00"], french) == "120,00")
        #expect(found("800.00", .total, ["Acompte 5,00", "800,00 € Total"], french) == nil, "no label before it")
        #expect(found("120,00", .tax, ["TVA 20 %   5", "120,00 €"], french) == "120,00", "a line's start is no thousands group")
        #expect(found("100 Main Street", .address, ["Suite 4", "100 Main Street"], english) == "100 Main Street")
        #expect(found("100 Main Street", .address, ["Suite 4 100 Main Street"], english) == "100 Main Street")
        // A total line is never the tax; a tax's own total is.
        #expect(found("1 020,30", .tax, ["Total hors taxes   1 020,30", "TVA 20 %   204,06", "Total TTC   1 224,36 €"], french) == nil)
        #expect(found("1 224,36", .tax, ["Total hors taxes   1 020,30", "TVA 20 %   204,06", "Total TTC   1 224,36 €"], french) == nil)
        #expect(found("1,224.36", .tax, ["VAT 204.06", "Total incl. VAT 1,224.36"], british) == nil)
        #expect(found("204,06", .tax, ["Total hors taxes   1 020,30", "TVA 20 %   204,06", "Total TTC   1 224,36 €"], french) == "204,06")
        #expect(found("204,06", .tax, ["Total HT 1 020,30", "Total TVA 204,06", "Total TTC 1 224,36 €"], french) == "204,06")
    }

    /// Right totals the matcher dropped, recovered where nothing else could
    /// be meant (QA (2), 2026-12-07); a balance after a payment stays out.
    @Test func safeTotalsAreRecovered() {
        let us = Locale(identifier: "en_US")
        #expect(found("259.20", .total, ["Labor 240.00", "Sales tax 19.20", "Balance due $259.20"], us) == "259.20")
        #expect(found("0.00", .total, ["Total 108.00", "Amount paid 108.00", "Balance due 0.00"], us) == nil)
        #expect(found("724,36", .total, ["Total TTC 1 224,36 €", "Acompte versé 500,00", "Balance due 724,36"], french) == "1 224,36",
                "a balance after a payment is what is left, not the total; the final line steps in")
        #expect(found("1,224.36", .total, ["Total excl. VAT 1,020.30", "Total inc. VAT 1,224.36"], british) == "1,224.36")
        #expect(found("1,224.36", .total, ["Total excl. VAT 1,020.30", "Total incl. VAT 1,224.36"], british) == "1,224.36")
        #expect(found("480.00", .total, ["Total before discount 480.00", "Discount -48.00", "Total payable £432.00"], british) == "432.00")
        #expect(found("24.00", .total, ["Total 24.00", "Total with 18% tip 28.32"], us) == "24.00")
        #expect(found("24.00", .total, ["Total 24.00", "Total with service 26.40"], us) == nil, "a service charge is paid")
        #expect(found("120", .total, ["Total 120"], us) == nil, "a whole number with no currency stays dropped")
        #expect(found("432.00", .total, ["Subtotal 400.00", "VAT 32.00", "Balance due £432.00"], british) == "432.00")
    }

    /// Canada's taxes, in English and French; two side by side give a Tax
    /// only where the page prints their sum (QA (2), 2026-12-07).
    @Test func canadasTaxesAndTwoTaxLines() {
        let quebec = Locale(identifier: "fr_CA"), canada = Locale(identifier: "en_CA")
        let depanneur = ["Sous-total 5,75", "TPS 5 % 0,29", "TVQ 9,975 % 0,57", "Total 6,61 $"]
        #expect(found("0,29", .tax, depanneur, quebec) == nil, "one of two taxes is not the Tax")
        #expect(found("0,57", .tax, depanneur, quebec) == nil)
        #expect(found("6,61", .total, depanneur, quebec) == "6,61")
        let facture = ["Réparation 400,00", "TPS 20,00", "TVQ 39,90", "Total des taxes 59,90", "Total 459,90 $"]
        #expect(found("59,90", .tax, facture, quebec) == "59,90", "their sum, printed")
        #expect(found("459,90", .total, facture, quebec) == "459,90")
        #expect(found("59,90", .total, facture, quebec) == nil, "the taxes' total is no total")
        #expect(found("2.47", .tax, ["Subtotal 18.99", "HST 13% 2.47", "Total $21.46", "GST/HST No. 123456789 RT0001"], canada) == "2.47")
        #expect(found("2.47", .tax, ["GST/HST 13% 2.47", "Total $21.46"], canada) == "2.47")
        #expect(found("1.20", .tax, ["Subtotal 24.00", "GST 5% 1.20", "PST 7% 1.68", "Total $26.88"], canada) == nil)
        #expect(found("1.07", .tax, ["Subtotal 12.99", "Sales tax 8.25% 1.07", "Total $14.06"], Locale(identifier: "en_US")) == "1.07")
        #expect(found("0,86", .tax, ["TVH 13 % 0,86", "Total 7,46 $"], quebec) == "0,86")
        // Both taxes on one line are still two.
        #expect(found("0,57", .tax, ["TPS 5 % 0,29   TVQ 9,975 % 0,57", "Total 6,61 $"], quebec) == nil)
        #expect(found("1.68", .tax, ["GST 1.20 PST 1.68", "Total $26.88"], canada) == nil)
        // In both languages on one line, each tax once: still two taxes.
        #expect(found("1.20", .tax, ["GST/TPS 5% 1.20", "PST/TVP 7% 1.68", "Total $26.88"], canada) == nil)
        #expect(found("2.88", .tax, ["GST/TPS 5% 1.20", "PST/TVP 7% 1.68", "Taxes 2.88", "Total $26.88"], canada) == "2.88")
    }

    /// "mar." is Tuesday shortened (mardi, martes) and March shortened. With
    /// a day and a month's name after it, it is the weekday: "mar. 5 mai" is
    /// 5 May, never "mar. 5" (QA (2), 2026-12-08). Alone before a day it is
    /// March only where the page writes it with a capital among small
    /// letters; otherwise it could be either, and nothing is shown.
    @Test func aWeekdayThatCouldBeAMonthIsNotTheMonth() {
        let us = Locale(identifier: "en_US")
        for field in [DetailField.dueDate, .date] {
            let due = field == .dueDate ? "Due date:" : "Date:"
            let echeance = field == .dueDate ? "Échéance :" : "Date :"
            let vencimiento = field == .dueDate ? "Vencimiento:" : "Fecha:"
            #expect(found("mar. 5 mai", field, ["\(echeance) mar. 5 mai"], french) == "5 mai")
            #expect(found("5 mai", field, ["\(echeance) mar. 5 mai"], french) == "5 mai")
            #expect(found("2026-05-05", field, ["\(echeance) mar. 5 mai"], french) == "5 mai")
            #expect(found("mar. 5", field, ["\(echeance) mar. 5 mai"], french) == nil)
            #expect(found("2026-03-05", field, ["\(echeance) mar. 5 mai"], french) == nil)
            #expect(found("mar 5 de mayo", field, ["\(vencimiento) mar 5 de mayo"], spanish) == "5 de mayo")
            #expect(found("2026-03-05", field, ["\(vencimiento) mar 5 de mayo"], spanish) == nil)
            #expect(found("mar. 5 avr.", field, ["\(echeance) mar. 5 avr."], french) == "5 avr.")
            #expect(found("Mar. 5 mai 2026", field, ["\(echeance) Mar. 5 mai 2026"], french) == "5 mai 2026")
            // Alone: Tuesday the 5th or 5 March.
            #expect(found("mar. 5", field, ["\(echeance) mar. 5"], french) == nil)
            #expect(found("2026-03-05", field, ["\(echeance) mar. 5"], french) == nil)
            #expect(found("Mar 5", field, ["\(due) Mar 5"], us) == "Mar 5")
            #expect(found("2026-03-05", field, ["\(due) Mar 5th"], us) == "Mar 5th")
            #expect(found("6 mar", field, ["\(vencimiento) 6 mar"], spanish) == "6 mar", "the day first: March")
        }
    }

    /// "May" with a capital after a day, and "de mayo", are a date also
    /// where a word follows ("by 5 May at the latest", "antes del 5 de mayo
    /// por favor"; QA (2), 2026-12-08: dropped by the rule that keeps "a
    /// late fee of 2 may apply" out).
    @Test func aCapitalOrDeMakesTheMonthBeforeAWord() {
        #expect(found("5 May", .dueDate, ["Payment due by 5 May at the latest"], british) == "5 May")
        #expect(found("2026-05-05", .dueDate, ["Payment due by 5 May at the latest"], british) == "5 May")
        #expect(found("5 May", .date, ["Dated 5 May at Leeds"], british) == "5 May")
        #expect(found("5 de mayo", .dueDate, ["Pago antes del 5 de mayo por favor"], spanish) == "5 de mayo")
        #expect(found("2026-05-05", .dueDate, ["Pago antes del 5 de mayo por favor"], spanish) == "5 de mayo")
        #expect(found("2 May", .dueDate, ["Payment due 2 May", "at the latest"], british) == "2 May", "the sentence goes on, with a capital")
        #expect(found("9 Mars", .date, ["Fait le 9 Mars à Lyon"], french) == "9 Mars")
        // Still no date: small letters, or a line all in capitals.
        #expect(found("2 may", .dueDate, ["Payment due in 30 days. A late fee of 2 may apply"], english) == nil)
        #expect(found("2 MAY", .dueDate, ["PAYMENT DUE IN 30 DAYS. A LATE FEE OF 2 MAY APPLY"], english) == nil)
        #expect(found("2026-05-02", .dueDate, ["PAYMENT DUE IN 30 DAYS. A LATE FEE OF 2 MAY APPLY"], english) == nil)
        #expect(found("30 may", .dueDate, ["Payment terms: interest of up to 30 may be charged"], english) == nil)
        #expect(found("2 MAY", .dueDate, ["DUE DATE: 2 MAY"], english) == "2 MAY")
    }

    /// QA (2)'s findings on `4ff9039` and `75c3dfb` (2026-12-08).
    @Test func slashesSameTaxTwiceAndDatesBroughtInByAWord() {
        let canada = Locale(identifier: "en_CA"), us = Locale(identifier: "en_US")
        // "c/IVA" and "s/IVA" are con and sin (a regression of `4ff9039`).
        let factura = ["Total s/IVA 1.020,30", "IVA 21 % 214,26", "Total c/IVA 1.234,56 €"]
        #expect(found("1.234,56", .total, factura, spanish) == "1.234,56")
        #expect(found("1.020,30", .total, factura, spanish) == "1.234,56", "the amount with tax steps in")
        #expect(found("214,26", .tax, factura, spanish) == "214,26")
        #expect(found("2.47", .tax, ["GST/HST 13% 2.47", "Total $21.46"], canada) == "2.47")
        // The same tax named twice is one tax.
        #expect(found("1.00", .tax, ["Total (incl. GST) 21.00", "GST 1.00"], canada) == "1.00")
        #expect(found("2.47", .tax, ["Subtotal 19.00", "HST 13% 2.47", "Total 21.47", "HST included in total 2.47"], canada) == "2.47")
        // Two taxes: Manitoba's RST beside the GST; one tax with two amounts.
        let manitoba = ["Subtotal 20.00", "GST 5% 1.00", "RST 7% 1.40", "Total 22.40"]
        #expect(found("1.00", .tax, manitoba, canada) == nil)
        #expect(found("1.40", .tax, manitoba, canada) == nil)
        #expect(found("22.40", .total, manitoba, canada) == "22.40")
        #expect(found("1.20", .tax, ["GST 5% 1.20", "GST on shipping 0.25", "Total $30.45"], canada) == nil)
        // A date's own word right before the day brings the date in, also
        // in small letters before a word and in a line all in capitals.
        #expect(found("5 mars", .dueDate, ["À régler avant le 5 mars au plus tard"], french) == "5 mars")
        #expect(found("2026-03-05", .dueDate, ["À régler avant le 5 mars au plus tard"], french) == "5 mars")
        #expect(found("5 MAY", .dueDate, ["PAYMENT DUE 5 MAY AT THE LATEST"], british) == "5 MAY")
        #expect(found("2 MAY", .dueDate, ["PAYMENT DUE IN 30 DAYS. A LATE FEE OF 2 MAY APPLY"], english) == nil)
        #expect(found("2 may", .dueDate, ["Payment due in 30 days. A late fee of 2 may apply"], english) == nil)
        // "mar" is a weekday only outside English.
        #expect(found("MAR 5", .dueDate, ["DUE MAR 5"], us) == "MAR 5")
        #expect(found("2026-03-05", .dueDate, ["DUE MAR 5"], us) == "MAR 5")
        #expect(found("MAR 5", .dueDate, ["ÉCHÉANCE MAR 5"], french) == nil)
        #expect(found("mar. 5", .dueDate, ["Échéance : mar. 5"], french) == nil)
    }

    /// QA (3)'s unseen cases on `1a37c37` (2026-12-08): three wrong values
    /// it brought in, and one of two taxes of a family shown as the Tax.
    @Test func twoChargesOfAnyTaxAndTheVerbMay() {
        let canada = Locale(identifier: "en_CA"), us = Locale(identifier: "en_US")
        // The same amount of one tax on two lines is two charges.
        #expect(found("1.00", .tax, ["Goods 20.00", "GST 1.00", "Shipping 20.00", "GST on shipping 1.00", "Total 42.00"], canada) == nil)
        // Two taxes of one family: never one of them, only their printed sum.
        let states = ["State tax 6.25% 2.50", "County tax 1.75% 0.70", "City tax 1.25% 0.50", "Total $43.70"]
        #expect(found("2.50", .tax, states, us) == nil)
        #expect(found("43.70", .total, states, us) == "43.70")
        #expect(found("0,20", .tax, ["Base 10 % 2,00   IVA 10 % 0,20", "Base 21 % 10,00   IVA 21 % 2,10", "Total 14,30 €"], spanish) == nil)
        #expect(found("1.00", .tax, ["VAT @ 5% 1.00", "VAT @ 20% 2.00", "Total £26.00"], british) == nil)
        #expect(found("1.00", .tax, ["Tax 1 1.00", "Tax 2 2.00", "Total $26.00"], us) == nil)
        let iva = ["IVA 10 % 2,00", "IVA 21 % 4,20", "Total IVA 6,20", "Total 56,20 €"]
        #expect(found("4,20", .tax, iva, spanish) == nil)
        #expect(found("6,20", .tax, iva, spanish) == "6,20")
        // One tax is still the Tax, also beside a pre-tax line or printed twice.
        #expect(found("178,50", .tax, ["IVA 21 % 178,50", "Total 1.028,50 €"], spanish) == "178,50")
        #expect(found("1.07", .tax, ["Subtotal before tax 12.99", "Sales tax 8.25% 1.07", "Total $14.06"], us) == "1.07")
        #expect(found("1.26", .tax, ["VAT 20% 1.26", "Total £7.56", "VAT 20% 1.26"], british) == "1.26")
        // "may" before its verb is never the month, whatever comes before.
        #expect(found("2 May", .dueDate, ["Of the three instalments due 2 may be deferred on request."], british) == nil)
        #expect(found("2 MAY", .dueDate, ["INSTALMENTS DUE 2 MAY BE DEFERRED"], british) == nil)
        #expect(found("5 MAY", .dueDate, ["PAYMENT DUE 5 MAY AT THE LATEST"], british) == "5 MAY")
        // "mar. 5" on a French page is not March because the reader's language is English.
        #expect(found("mar. 5", .dueDate, ["Échéance : mar. 5"], canada) == nil)
        #expect(found("mar. 5", .date, ["Date : mar. 5"], us) == nil)
        #expect(found("MAR 5", .dueDate, ["DUE MAR 5"], french) == "MAR 5", "an English date's word before it")
    }

    /// The scripted leftovers QA (2) and QA (3) listed (2026-12-08): values
    /// shown only when the model errs first, and two right totals dropped.
    @Test func discountsTipsBasesAndApostrophesAreNeverTheValue() {
        let us = Locale(identifier: "en_US"), swiss = Locale(identifier: "de_CH")
        // The discounts added up are no total, and don't unseat the total.
        #expect(found("4,20", .total, ["TOTAL 54,20 €", "Total descuentos 4,20 €"], spanish) == nil)
        #expect(found("3,20", .total, ["TOTAL 21,80 €", "Total remises 3,20 €"], french) == nil)
        #expect(found("54,20", .total, ["Total 54,20 €", "Total descuentos 60,00 €"], spanish) == "54,20")
        #expect(found("21,80", .total, ["Total 21,80 €", "Total avantages fidélité 30,00 €"], french) == "21,80")
        #expect(found("45,00", .total, ["Total après remise 45,00 €"], french) == "45,00", "after its discount it is the total")
        // A suggested tip's total is no total.
        #expect(found("73.87", .total, ["Total $62.60", "Total with gratuity 73.87"], us) == nil)
        #expect(found("62.60", .total, ["Total $62.60", "Total with gratuity 73.87"], us) == "62.60")
        // A tax's base is not the tax.
        let factura = ["Base IVA 21 % 500,00", "IVA 21 % 105,00", "Total 605,00 €"]
        #expect(found("500,00", .tax, factura, spanish) == nil)
        #expect(found("105,00", .tax, factura, spanish) == "105,00")
        // A Swiss apostrophe joins a number.
        #expect(found("250.00", .total, ["Total CHF 1'250.00"], swiss) == nil)
        #expect(found("1250.00", .total, ["Total CHF 1'250.00"], swiss) == "1'250.00")
        // "May Day" is no date.
        #expect(found("2 May", .date, ["2 May Day posters   12.00"], british) == nil)
        // "Saldo pendiente" alone is the total, like "Balance due".
        #expect(found("420,00", .total, ["Servicio de jardinería 420,00", "Saldo pendiente 420,00 €"], spanish) == "420,00")
        #expect(found("420,00", .total, ["Total 500,00 €", "Pagado 80,00", "Saldo pendiente 420,00 €"], spanish) == nil)
    }

    /// A suggested tip is not a tip paid: the bill's total stands, and the
    /// total with the tip is never shown (QA (3), 2026-12-08: `789b791`
    /// dropped the bill's total under "Suggested tip 18% 11.08").
    @Test func aSuggestedTipIsNotATipPaid() {
        let us = Locale(identifier: "en_US")
        let bill = ["Subtotal 57.00", "Tax 4.56", "Total 61.56", "Suggested tip 18% 11.08", "Total with 18% tip 72.64"]
        #expect(found("61.56", .total, bill, us) == "61.56")
        #expect(found("72.64", .total, bill, us) == nil)
        let cuenta = ["TOTAL 26,00 €", "Propina sugerida 10 % 2,60", "Total con propina 28,60"]
        #expect(found("26,00", .total, cuenta, spanish) == "26,00")
        #expect(found("28,60", .total, cuenta, spanish) == nil)
        #expect(found("73.87", .total, ["Total 61.56", "Suggested gratuity 20% 12.31", "Total with gratuity 73.87"], us) == nil)
        let choices = ["Total 61.56", "Tip 15% 9.23", "Tip 18% 11.08", "Tip 20% 12.31", "Total with 18% tip 72.64"]
        #expect(found("61.56", .total, choices, us) == "61.56")
        #expect(found("72.64", .total, choices, us) == nil)
        // A tip paid, on its one line, is in the total.
        #expect(found("28.00", .total, ["Total 24.00", "Tip 4.00", "Total with tip 28.00"], us) == "28.00")
        #expect(found("33,00", .total, ["Total 30,00 €", "Pourboire 3,00", "Total avec pourboire 33,00 €"], french) == "33,00")
    }

    /// The model gave the subtotal as the total: the page's one plain total
    /// after it steps in (QA (3), 2026-12-08: "Total 8,96 $" under TPS and
    /// TVP showed no total). Never for two totals that differ, a total that
    /// is the smaller, or an amount that is no subtotal.
    @Test func thePagesOneTotalStepsInForASubtotal() {
        let quebec = Locale(identifier: "fr_CA"), us = Locale(identifier: "en_US")
        let recu = ["Sous-total 8,00", "TPS 5 % 0,40", "TVP 7 % 0,56", "Total 8,96 $"]
        #expect(found("8,00", .total, recu, quebec) == "8,96")
        #expect(found("8,96", .total, recu, quebec) == "8,96")
        #expect(found("18.99", .total, ["Subtotal 18.99", "HST 13% 2.47", "Total $21.46"], us) == "21.46")
        #expect(found("57.00", .total, ["Subtotal 57.00", "Tax 4.56", "Total 61.56", "Suggested tip 18% 11.08", "Total with 18% tip 72.64"], us) == "61.56")
        #expect(found("57.00", .total, ["Subtotal 57.00", "Total 61.56", "Tip 11.08", "Total with tip 72.64"], us) == nil, "two totals that differ")
        #expect(found("50.00", .total, ["Total before discount 50.00", "Discount -5.00", "Total 45.00"], us) == nil, "the total is the smaller")
        #expect(found("2.47", .total, ["Subtotal 18.99", "HST 13% 2.47", "Total $21.46"], us) == nil, "the tax is no subtotal")
        #expect(found("3.50", .total, ["Coffee 3.50", "Subtotal 18.99", "Total $21.46"], us) == nil, "an item's price is no subtotal")
        #expect(found("99.99", .total, ["Subtotal 18.99", "Total $21.46"], us) == nil, "not on the page")
    }

    /// An amount is shown with the currency the page prints right beside it,
    /// as the reader asks for it; never with one the page doesn't print
    /// there (PM, 2026-12-07: "12.56" was shown and outlined without its "$").
    @Test func anAmountIsShownWithTheCurrencyBesideIt() {
        func shown(_ value: String, _ field: DetailField, _ lines: [String], _ language: Locale) -> String? {
            DetailMatching.find(value, field: field, on: page(lines), language: language, withCurrency: true)?.text
        }
        let us = Locale(identifier: "en_US"), quebec = Locale(identifier: "fr_CA")
        #expect(shown("12.56", .total, ["TOTAL   $12.56"], us) == "$12.56")
        #expect(shown("12.56", .total, ["TOTAL   $ 12.56"], us) == "$ 12.56")
        #expect(shown("2.75", .total, ["TOTAL   2,75 €"], french) == "2,75 €")
        #expect(shown("45,00", .total, ["Total 45,00 $"], quebec) == "45,00 $")
        #expect(shown("7.56", .total, ["TOTAL £7.56"], british) == "£7.56")
        #expect(shown("1.26", .tax, ["VAT 20%   £1.26", "TOTAL £7.56"], british) == "£1.26")
        #expect(shown("1250.00", .total, ["Total CHF 1'250.00"], Locale(identifier: "de_CH")) == "CHF 1'250.00")
        #expect(shown("4002", .total, ["Total   $4,002.00 MXN"], Locale(identifier: "es_MX")) == "$4,002.00 MXN")
        #expect(shown("15", .total, ["TOTAL 15 €"], french) == "15 €")
        #expect(shown("120.00", .total, ["Total 120.00 USD"], us) == "120.00 USD")
        // Never a currency the page doesn't print beside the amount.
        #expect(shown("120.00", .total, ["Total 120.00"], us) == "120.00")
        #expect(shown("7.56", .total, ["Prices in USD", "TOTAL 7.56"], us) == "7.56")
        #expect(shown("7.56", .total, ["TOTAL 7.56", "$ off your next visit"], us) == "7.56", "the next line's sign is not beside it")
        #expect(shown("12,00", .total, ["Total 12,00 euros"], french) == "12,00", "a currency's name is neither a symbol nor a code")
        // Asked without it, as before.
        #expect(found("12.56", .total, ["TOTAL   $12.56"], us) == "12.56")
        // Other fields are untouched.
        #expect(shown("14/03/2026", .date, ["14/03/2026 €"], french) == "14/03/2026")
    }

    /// A time's or a date's figures are not another writing of an amount
    /// (QA (3), 2026-12-09: on a receipt printed at 08:41 the model's "8.00"
    /// for "Sous-total 8,00 $" matched nothing, and no total was shown).
    @Test func aTimesFiguresAreNotAnotherWritingOfAnAmount() {
        let quebec = Locale(identifier: "fr_CA")
        let recu = ["CAFÉ DU BOULEVARD PROVENCHER", "233, boulevard Provencher, Winnipeg (Manitoba)", "2026-03-29 08:41",
                    "Café au lait           4,50 $", "Croissant              3,50 $", "Sous-total             8,00 $",
                    "TPS 5 %                0,40 $", "TVP 7 %                0,56 $", "Total                  8,96 $", "Payé Interac           8,96 $"]
        #expect(found("8.00", .total, recu, quebec) == "8,96", "the subtotal, written with a dot: the page's total steps in")
        #expect(found("8,00", .total, recu, quebec) == "8,96")
        #expect(found("8.96", .total, recu, quebec) == "8,96")
        #expect(found("0.40", .tax, recu, quebec) == nil, "one of two taxes")
        #expect(found("8.00", .total, ["2026-03-29 08:41", "Total   8,00 $"], quebec) == "8,00")
        // Two writings that are both money are still two.
        #expect(found("1.500", .total, ["Acompte 1,50 €", "Total 1 500,00 €"], french) == nil)
    }

    /// What is shown is the page's: its capitals and accents, not the model's.
    @Test func whatIsShownIsThePagesOwnWords() {
        #expect(found("Panaderia la Espiga", .merchant, ["PANADERÍA LA ESPIGA"], spanish) == "PANADERÍA LA ESPIGA")
    }
}
