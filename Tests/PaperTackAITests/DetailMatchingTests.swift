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
        #expect(found("1.020,30", .total, factura, spanish) == nil)
        #expect(found("1020.30", .total, factura, spanish) == nil)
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
        #expect(found("640,00", .total, ["Importe neto   640,00", "IVA 21 %   134,40", "Importe total   774,40 €"], spanish) == nil,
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
        #expect(found("576,00", .total, ["Total TTC   576,00 €", "Net à payer   600,00 €"], french) == nil)
    }

    /// What is shown is the page's: its capitals and accents, not the model's.
    @Test func whatIsShownIsThePagesOwnWords() {
        #expect(found("Panaderia la Espiga", .merchant, ["PANADERÍA LA ESPIGA"], spanish) == "PANADERÍA LA ESPIGA")
    }
}
