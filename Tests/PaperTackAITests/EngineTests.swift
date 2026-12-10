import Foundation
import Testing
import PaperTackCore
@testable import PaperTackAI

/// The four engines against a fake model that also says the wrong things.
/// What is checked is what the engines keep: only citations of pages shown,
/// only folders that exist, only values in the text, and never an answer
/// without a citation.
@Suite struct EngineTests {
    let english = Locale(identifier: "en_US")
    var letter: DocumentText { EvaluationFixtures.document(EvaluationFixtures.letters[0].pages) }

    private func words(_ count: Int, _ word: String) -> String {
        Array(repeating: word, count: count).joined(separator: " ")
    }

    // MARK: - Summaries

    @Test func pointsCiteTheirPagesAndTheModelsMistakesAreDropped() async throws {
        let model = FakeLanguageModel()
        model.onSummarize = { _ in [
            ModelSummaryPoint(text: "The workshop is on 18 April.", labels: [1]),
            ModelSummaryPoint(text: "About forty members will come.", labels: [2, 9]),
            ModelSummaryPoint(text: "A point about a page never shown.", labels: [9]),
            ModelSummaryPoint(text: "   ", labels: [1]),
            ModelSummaryPoint(text: "The workshop is on 18 April.", labels: [3]),
            ModelSummaryPoint(text: "Slides go to Tom Ellis.", labels: []),
        ] }
        let summary = try await Summarizer(model: model).summarize(letter, language: english)
        #expect(summary.points.map(\.text) == ["The workshop is on 18 April.", "About forty members will come."])
        #expect(summary.points.map { $0.citations.map(\.pageID.rawValue) } == [["page-1"], ["page-2"]])
        #expect(model.summaries.count == 1)
        #expect(model.summaries[0].passages.map(\.label) == [1, 2, 3])
    }

    /// A document longer than a request goes in parts, each within the
    /// budget; too many points are summarised again, each new point citing
    /// every page its sources cited.
    @Test func aLongDocumentGoesInPartsAndIsSummarisedAgainKeepingItsPages() async throws {
        let model = FakeLanguageModel()
        model.context = 1_600  // 500 tokens of room: one 300-word page a request
        let document = EvaluationFixtures.document((1...12).map { [words(300, "page\($0)")] })
        model.onSummarize = { request in
            if request.passages.first?.text.hasPrefix("Point") == true {
                // The second pass: a point for every two of the first.
                return stride(from: 0, to: request.passages.count, by: 2).map { index in
                    let labels = request.passages[index...].prefix(2).map(\.label)
                    return ModelSummaryPoint(text: "Combined \(labels)", labels: labels)
                }
            }
            return request.passages.map { ModelSummaryPoint(text: "Point from page \($0.label)", labels: [$0.label]) }
        }
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        let first = model.summaries.filter { $0.passages.first?.text.hasPrefix("page") == true }
        #expect(first.flatMap { $0.passages.map(\.label) } == Array(1...12), "every page once, in order")
        for request in model.summaries {
            let cost = request.passages.reduce(0) { $0 + FakeLanguageModel.tokens($1.text) + PassagePlanner.tokensPerPassage }
            #expect(cost <= 500, "a request of \(cost) tokens")
        }
        #expect(summary.points.count == 6)
        #expect(summary.points.first?.citations.map(\.number) == [1, 2])
        #expect(summary.points.last?.citations.map(\.number) == [11, 12])
    }

    /// The model says a request was too long after all: it is asked again
    /// on halves, and every page still answers.
    @Test func aRequestTheModelFindsTooLongIsSplitAndAskedAgain() async throws {
        let model = FakeLanguageModel()
        model.onSummarize = { request in
            guard request.passages.count == 1 else { throw AIError.contextExceeded }
            return [ModelSummaryPoint(text: "About page \(request.passages[0].label)", labels: [request.passages[0].label])]
        }
        let summary = try await Summarizer(model: model).summarize(letter, language: english)
        #expect(summary.points.flatMap { $0.citations.map(\.number) } == [1, 2, 3])
    }

    @Test func noTextOrAnUnsupportedLanguageAsksNothing() async throws {
        let model = FakeLanguageModel()
        let empty = EvaluationFixtures.document([[], []])
        await #expect(throws: AIError.noText) { try await Summarizer(model: model).summarize(empty, language: english) }
        await #expect(throws: AIError.unsupportedLanguage) {
            try await Summarizer(model: model).summarize(letter, language: Locale(identifier: "de_DE"))
        }
        await #expect(throws: AIError.noText) {
            try await DocumentQuestions(model: model).answer("When?", in: empty, language: english)
        }
        await #expect(throws: AIError.noText) { try await KeyDetailReader(model: model).read(empty, language: english) }
        #expect(model.summaries.isEmpty && model.answers.isEmpty && model.details.isEmpty)
    }

    /// A recording's transcript in stretches of a minute: points cite their
    /// stretches' times, and a stretch never shown is no citation.
    @Test func transcriptPointsCiteTimes() async throws {
        let transcript = Transcript(locale: "en_US", lines: (0..<20).map {
            TranscriptLine(start: Double($0) * 10, end: Double($0) * 10 + 8, text: "Sentence number \($0).")
        })
        let model = FakeLanguageModel()
        model.onSummarize = { _ in [
            ModelSummaryPoint(text: "The opening.", labels: [1]),
            ModelSummaryPoint(text: "The middle and end.", labels: [2, 4, 40]),
            ModelSummaryPoint(text: "Nothing shown.", labels: [40]),
        ] }
        let summary = try await Summarizer(model: model).summarize(transcript, language: english)
        #expect(model.summaries.first?.source == .transcript)
        #expect(model.summaries.first?.passages.count == 4, "200 seconds in stretches of 60: 0, 60, 120, 180")
        #expect(summary.points.count == 2)
        #expect(summary.points[0].times == [TimeCitation(start: 0, end: 58)])
        #expect(summary.points[1].times == [TimeCitation(start: 60, end: 118), TimeCitation(start: 180, end: 198)])
    }

    /// A long document is read in sections of at most five pages, each
    /// giving points, even when it would fit one request (QA (2),
    /// 2026-12-07: 20 pages in one request gave six points from page 1).
    @Test func aLongDocumentIsReadInSectionsThatEachGivePoints() async throws {
        let model = FakeLanguageModel()
        model.context = 100_000
        model.onSummarize = { request in [ModelSummaryPoint(text: "About pages \(request.passages.map(\.label))", labels: request.passages.map(\.label))] }
        let document = EvaluationFixtures.document((1...20).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(model.summaries.count == 4, "four sections of five pages")
        #expect(model.summaries.allSatisfy { Set($0.passages.map(\.label)).count <= 5 })
        #expect(model.summaries.allSatisfy { $0.maximumPoints == 2 }, "each section gives its share of seven")
        #expect(Set(summary.points.flatMap { $0.citations.map(\.number) }) == Set(1...20), "every section cited")
        #expect(summary.unsummarisedPages.isEmpty)
    }

    /// A section whose answer fails is left out, its pages said, and the
    /// others' points kept; only when every section fails is it an error.
    @Test func aFailedSectionIsLeftOutAndTheOthersKept() async throws {
        let model = FakeLanguageModel()
        model.context = 100_000
        model.onSummarize = { request in
            if request.passages.contains(where: { $0.label == 12 }) { throw AIError.failed("decodingFailure") }
            return [ModelSummaryPoint(text: "About page \(request.passages[0].label)", labels: [request.passages[0].label])]
        }
        let document = EvaluationFixtures.document((1...20).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(summary.points.map { $0.citations.map(\.number) } == [[1], [6], [16]])
        #expect(summary.unsummarisedPages.map(\.number) == Array(11...15))

        model.onSummarize = { _ in throw AIError.failed("decodingFailure") }
        await #expect(throws: AIError.failed("decodingFailure")) { try await Summarizer(model: model).summarize(document, language: english) }
    }

    // MARK: - Ask

    @Test func anAnswerCitingAPageShownIsAnAnswer() async throws {
        let model = FakeLanguageModel()
        model.onAnswer = { _ in ModelAnswer(found: true, text: "On Saturday 18 April 2026.", labels: [1, 7]) }
        let answer = try await DocumentQuestions(model: model).answer("When is the workshop?", in: letter, language: english)
        #expect(answer == .answer(text: "On Saturday 18 April 2026.", citations: [PageCitation(pageID: PageID(rawValue: "page-1"), number: 1)]))
        #expect(model.answers.first?.passages.map(\.label) == [1, 2, 3], "a short document is asked about whole")
    }

    @Test(arguments: [
        ModelAnswer(found: true, text: "Roses, probably.", labels: [9]),
        ModelAnswer(found: true, text: "Roses, probably.", labels: []),
        ModelAnswer(found: true, text: "  ", labels: [1]),
        ModelAnswer(found: false, text: "Roses.", labels: [1]),
    ])
    func anAnswerCitingNothingShownIsNotInTheDocument(_ given: ModelAnswer) async throws {
        let model = FakeLanguageModel()
        model.onAnswer = { _ in given }
        let answer = try await DocumentQuestions(model: model).answer("What is the speaker's favourite plant?", in: letter, language: english)
        #expect(answer == .notInDocument)
    }

    /// A document longer than a request is asked about on the pages that share
    /// the question's words, within the budget.
    @Test func aLongDocumentIsAskedAboutOnItsRelevantPages() async throws {
        let model = FakeLanguageModel()
        model.context = 1_500  // 700 tokens of room, less the question: two 300-word pages
        var pages = (1...10).map { [words(300, "filler\($0)")] }
        pages[6] = [words(290, "harbour") + " The lighthouse keeper is Arthur Penhallow"]
        let document = EvaluationFixtures.document(pages)
        model.onAnswer = { request in
            ModelAnswer(found: true, text: "Arthur Penhallow.", labels: request.passages.filter { $0.text.contains("Arthur") }.map(\.label))
        }
        let answer = try await DocumentQuestions(model: model).answer("Who is the lighthouse keeper?", in: document, language: english)
        #expect(answer == .answer(text: "Arthur Penhallow.", citations: [PageCitation(pageID: PageID(rawValue: "page-7"), number: 7)]))
        let shown = try #require(model.answers.first).passages
        #expect(shown.map(\.label).contains(7))
        #expect(shown.count < 10)
        let cost = shown.reduce(0) { $0 + FakeLanguageModel.tokens($1.text) + PassagePlanner.tokensPerPassage }
        #expect(cost <= 700 - FakeLanguageModel.tokens("Who is the lighthouse keeper?"))
    }

    @Test func anEmptyQuestionAsksNothing() async throws {
        let model = FakeLanguageModel()
        #expect(try await DocumentQuestions(model: model).answer("   ", in: letter, language: english) == .notInDocument)
        #expect(model.answers.isEmpty)
    }

    // MARK: - Names

    @Test func noTextGivesNoSuggestionAndAsksNothing() async throws {
        let model = FakeLanguageModel()
        let suggestion = try await NameSuggester(model: model)
            .suggest(for: EvaluationFixtures.document([[]]), currentName: "Scan 3", folders: [], language: english)
        #expect(suggestion == nil)
        #expect(model.names.isEmpty)
    }

    /// A title only: never a folder or a colour label, whatever the model
    /// says (2026-12-07).
    @Test func aSuggestionIsATitleOnly() async throws {
        let receipts = FolderChoice(id: FolderID(rawValue: "f-receipts"), name: "Receipts")
        let model = FakeLanguageModel()
        let cafe = EvaluationFixtures.document([EvaluationFixtures.details[0].lines])
        model.onName = { _ in ModelNameSuggestion(title: "Harbour Light Cafe receipt", folder: "Receipts", label: "Blue") }
        let suggestion = try #require(try await NameSuggester(model: model).suggest(for: cafe, currentName: "Scan", folders: [receipts], language: english))
        #expect(suggestion.title == "Harbour Light Cafe receipt")
        #expect(suggestion.folderID == nil && suggestion.label == nil)
    }

    /// Accents the model dropped are put back as the page writes them, in
    /// the title's capitals; none is added that the page does not have.
    @Test func aTitleTakesThePagesAccents() {
        func passages(_ lines: [String]) -> [Passage] { [Passage(label: 1, text: lines.joined(separator: "\n"))] }
        let card = passages(["Camille Durand", "Directrice commerciale", "Éditions du Phare"])
        #expect(NameSuggester.withAccents("Camille Durand, Editions du Phare", from: card) == "Camille Durand, Éditions du Phare")
        #expect(NameSuggester.withAccents("Contacto de Lucia Fernandez", from: passages(["Lucía Fernández", "Grupo Alameda"]))
                == "Contacto de Lucía Fernández")
        // A card's email line is no spelling of the name (QA (2), 2026-12-07).
        let card2 = passages(["Lucía Fernández", "Jefa de proyectos", "Grupo Alameda", "+34 912 345 678", "lucia.fernandez@alameda.example",
                              "www.lucia-fernandez.example"])
        #expect(NameSuggester.withAccents("Lucia Fernandez Jefa de proyectos Grupo Alameda", from: card2)
                == "Lucía Fernández Jefa de proyectos Grupo Alameda")
        #expect(NameSuggester.withAccents("Taller de primavera Jardines del Rio", from: passages(["la asociación Jardines del Río"]))
                == "Taller de primavera Jardines del Río")
        #expect(NameSuggester.withAccents("Compras en Panaderia La Espiga", from: passages(["PANADERÍA LA ESPIGA"]))
                == "Compras en Panadería La Espiga", "the page's accents, the title's capitals")
        #expect(NameSuggester.withAccents("Harbour Light Cafe", from: passages(["HARBOUR LIGHT CAFE"])) == "Harbour Light Cafe",
                "no accent the page does not have")
        #expect(NameSuggester.withAccents("Rio report", from: passages(["Río", "Rio Grande"])) == "Rio report",
                "the page writes it both ways: the title's stays")
        #expect(NameSuggester.withAccents("Resume", from: passages(["Résumé", "Resumé"])) == "Resume", "two accented spellings: left alone")
    }

    @Test func aTitleIsTidiedAndMustComeFromTheText() async throws {
        let model = FakeLanguageModel()
        let invoice = EvaluationFixtures.document([EvaluationFixtures.details[3].lines])
        model.onName = { _ in ModelNameSuggestion(title: "  “Invoice: Northwind/Joinery.” ") }
        let tidied = try await NameSuggester(model: model).suggest(for: invoice, currentName: "Scan", folders: [], language: english)
        #expect(tidied?.title == "Invoice - Northwind-Joinery")
        model.onName = { _ in ModelNameSuggestion(title: "Holiday Photos") }
        #expect(try await NameSuggester(model: model).suggest(for: invoice, currentName: "Scan", folders: [], language: english) == nil,
                "a title with no word from the page is made up")
        model.onName = { _ in ModelNameSuggestion(title: "Northwind " + String(repeating: "Joinery ", count: 20)) }
        let long = try await NameSuggester(model: model).suggest(for: invoice, currentName: "Scan", folders: [], language: english)
        #expect((long?.title.count ?? 0) <= NameSuggester.longestTitle)
        #expect(long?.title.hasSuffix("Joinery") == true, "cut at a word")
    }

    @Test func aNameIsReadFromTheFirstPagesOnly() async throws {
        let model = FakeLanguageModel()
        let document = EvaluationFixtures.document((1...8).map { ["Page \($0) of the minutes"] })
        model.onName = { _ in ModelNameSuggestion(title: "Minutes") }
        _ = try await NameSuggester(model: model).suggest(for: document, currentName: "Scan", folders: [], language: english)
        #expect(model.names.first?.passages.map(\.label) == [1, 2, 3])
    }

    // MARK: - Key details

    /// Only values in the text are kept, each with its page and boxes; a
    /// made-up value, a value inside a longer number, and a field that is not
    /// the kind's are dropped.
    @Test func onlyValuesInTheTextAreKeptWithWhereTheyAre() async throws {
        let model = FakeLanguageModel()
        let receipt = EvaluationFixtures.details[0]
        model.onDetails = { _ in ModelDetails(kind: .receipt, values: [
            .merchant: "Harbour Light Cafe", .date: "03/14/2026", .total: "7.56",
            .tax: "9.99", .currency: "56", .phone: "+44 20 7946 0321",
        ]) }
        let details = try #require(try await KeyDetailReader(model: model).read(EvaluationFixtures.document([receipt.lines]), language: english))
        #expect(details.kind == .receipt)
        #expect(Set(details.values.keys) == [.merchant, .date, .total], "\(details.values.keys)")
        let total = try #require(details.values[.total])
        #expect(total.citation.pageID.rawValue == "page-1")
        // "TOTAL 7.56" is the eighth line: its box is the line's.
        #expect(total.boxes.count == 1)
        #expect(abs((total.boxes.first?.y ?? 0) - (0.06 + 7 * 0.035)) < 1e-9)
        #expect(details.captured.values[.total]?.text == "7.56")
        #expect(details.captured.values[.total]?.confidence == 1)
    }

    @Test func nothingVerifiedOrNoKindIsNoDetails() async throws {
        let model = FakeLanguageModel()
        let receipt = EvaluationFixtures.document([EvaluationFixtures.details[0].lines])
        model.onDetails = { _ in ModelDetails(kind: .receipt, values: [.total: "12.40", .date: "15/03/2026"]) }
        #expect(try await KeyDetailReader(model: model).read(receipt, language: english) == nil)
        model.onDetails = { _ in ModelDetails(kind: nil, values: [.total: "7.56"]) }
        #expect(try await KeyDetailReader(model: model).read(receipt, language: english) == nil)
    }

    @Test func aValueOnTheSecondPageCitesIt() async throws {
        let model = FakeLanguageModel()
        let lines = EvaluationFixtures.details[3].lines
        let document = EvaluationFixtures.document([Array(lines.prefix(5)), Array(lines.dropFirst(5))])
        model.onDetails = { _ in ModelDetails(kind: .invoice, values: [.invoiceNumber: "NJ-2026-118", .total: "1,500.00"]) }
        let details = try #require(try await KeyDetailReader(model: model).read(document, language: english))
        #expect(details.values[.invoiceNumber]?.citation.number == 1)
        #expect(details.values[.total]?.citation.number == 2)
    }

    // MARK: - The scripted model behind the screens

    /// `-PaperTackDebugAI fake` runs these engines with the scripted model:
    /// what the screens get in UI tests, the same every run.
    @Test func theScriptedModelGivesTheScreensSomethingToShow() async throws {
        let model = ScriptedLanguageModel()
        let summary = try await Summarizer(model: model).summarize(letter, language: english)
        #expect(summary.points.count == 3)
        #expect(summary.points.map { $0.citations.map(\.number) } == [[1], [2], [3]])
        let answer = try await DocumentQuestions(model: model).answer("When is the workshop?", in: letter, language: english)
        guard case .answer(_, let citations) = answer else { Issue.record("no answer: \(answer)"); return }
        #expect(citations.map(\.number) == [1])
        #expect(try await DocumentQuestions(model: model).answer("What is the speaker's favourite plant?", in: letter, language: english) == .notInDocument)
        let receipt = EvaluationFixtures.document([EvaluationFixtures.details[0].lines])
        let details = try await KeyDetailReader(model: model).read(receipt, language: english)
        #expect(details?.kind == .receipt)
        #expect(details?.values[.total]?.text == "7.56")
        let name = try await NameSuggester(model: model).suggest(for: receipt, currentName: "Scan", folders: [], language: english)
        #expect(name?.title == "HARBOUR LIGHT CAFE")
    }
}

/// When a long document's sections give more points than wanted, every
/// section keeps its say (QA (3), 2026-12-09: summarising the points again
/// left an 11-page document's pages 6 to 10 with no point).
@Suite struct SummarySpreadTests {
    func points(_ section: Int, _ count: Int) -> [ModelSummaryPoint] {
        (1...max(count, 1)).prefix(count).map { ModelSummaryPoint(text: "s\(section) p\($0)", labels: [section]) }
    }

    @Test func everySectionContributesInTheDocumentsOrder() {
        let three = Summarizer.spread([points(1, 3), points(2, 3), points(3, 3)], maximum: 7).map(\.text)
        #expect(three == ["s1 p1", "s1 p2", "s1 p3", "s2 p1", "s2 p2", "s3 p1", "s3 p2"])
        let uneven = Summarizer.spread([points(1, 1), points(2, 5)], maximum: 4).map(\.text)
        #expect(uneven == ["s1 p1", "s2 p1", "s2 p2", "s2 p3"])
        let withAnEmptyOne = Summarizer.spread([points(1, 2), [], points(3, 2)], maximum: 3).map(\.text)
        #expect(withAnEmptyOne == ["s1 p1", "s1 p2", "s3 p1"])
        let four = Summarizer.spread([points(1, 2), points(2, 2), points(3, 2), points(4, 2)], maximum: 7).map(\.text)
        #expect(Set(four.map { $0.prefix(2) }) == ["s1", "s2", "s3", "s4"] && four.count == 7)
        #expect(Summarizer.spread([points(1, 2)], maximum: 7).count == 2)
    }
}

/// An invoice the model calls a receipt is read as an invoice when the page's
/// own words say so, and a receipt stays a receipt (PM, 2026-12-07: French
/// and Spanish invoices lost their number and due date).
@Suite struct InvoiceOrReceiptTests {
    let french = Locale(identifier: "fr_FR")

    @Test func anInvoiceCalledAReceiptIsReadAsAnInvoice() async throws {
        let model = FakeLanguageModel()
        // As Apple's model answered: a receipt, the sender under the shop,
        // the customer under the supplier.
        model.onDetails = { _ in ModelDetails(kind: .receipt, values: [
            .merchant: "Reliure Dumas", .supplier: "Librairie Voltaire", .invoiceNumber: "RD-2026-015", .date: "02/03/2026",
            .dueDate: "01/04/2026", .total: "360,00", .tax: "60,00", .currency: "EUR",
        ]) }
        let document = EvaluationFixtures.document([["Reliure Dumas", "12 rue des Carmes, Rouen", "Facture n° RD-2026-015", "Date : 02/03/2026",
                                                     "Échéance : 01/04/2026", "Client : Librairie Voltaire", "Reliure de 12 volumes   300,00",
                                                     "TVA 20 %   60,00", "Total TTC   360,00 €"]])
        let details = try #require(try await KeyDetailReader(model: model).read(document, language: french))
        #expect(details.kind == .invoice)
        #expect(details.values[.invoiceNumber]?.text == "RD-2026-015")
        #expect(details.values[.dueDate]?.text == "01/04/2026")
        #expect(details.values[.supplier]?.text == "Reliure Dumas", "the sender, not the customer after \"Client\"")
        #expect(details.values[.merchant] == nil)
    }

    @Test func aReceiptStaysAReceipt() async throws {
        let model = FakeLanguageModel()
        model.onDetails = { _ in ModelDetails(kind: .receipt, values: [.merchant: "LIBRAIRIE VOLTAIRE", .date: "02/03/2026", .total: "18,90"]) }
        // One sign of an invoice is not enough: a ticket's number, a
        // loyalty line, a simplified invoice.
        for lines in [["LIBRAIRIE VOLTAIRE", "Ticket n° 004512", "02/03/2026 16:42", "Roman poche   8,90", "Carnet   10,00", "TOTAL   18,90 €"],
                      ["LIBRAIRIE VOLTAIRE", "Client : 0042", "02/03/2026 16:42", "Roman poche   8,90", "Carnet   10,00", "TOTAL   18,90 €"],
                      ["LIBRAIRIE VOLTAIRE", "FACTURA SIMPLIFICADA Nº 004512", "Cliente: 0042", "02/03/2026 16:42", "TOTAL   18,90 €"],
                      ["LIBRAIRIE VOLTAIRE", "Facture n° 004512", "02/03/2026 16:42", "Roman poche   8,90", "Carnet   10,00", "TOTAL   18,90 €"]] {
            let details = try #require(try await KeyDetailReader(model: model).read(EvaluationFixtures.document([lines]), language: french))
            #expect(details.kind == .receipt, "\(lines)")
        }
    }

    /// Over every fixture: no receipt or card has an invoice's signs, so
    /// none can be turned into an invoice whatever the model says.
    @Test func noReceiptOrCardFixtureLooksLikeAnInvoice() {
        let all = EvaluationFixtures.details + EvaluationFixtures.heldOutDetails + EvaluationFixtures.variantDetails
            + EvaluationFixtures.trapDetails + EvaluationFixtures.dateDetails + EvaluationFixtures.canadaDetails + EvaluationFixtures.refusedDetails
        var invoices = 0, seen = 0
        for fixture in all {
            let looks = KeyDetailReader.looksLikeAnInvoice(EvaluationFixtures.document([fixture.lines]).pages)
            if fixture.kind == .invoice {
                invoices += 1
                if looks { seen += 1 }
            } else {
                #expect(!looks, "\(fixture.lines.prefix(2))")
            }
        }
        print("INVOICE SIGNS | \(seen) of \(invoices) invoice fixtures have two signs")
    }
}

/// The reader shows an amount with the currency the page prints beside it,
/// and its box takes the sign in (PM, 2026-12-07).
@Suite struct CurrencyBesideTheAmountTests {
    @Test func theTotalAndTheTaxCarryTheirSign() async throws {
        let model = FakeLanguageModel()
        model.onDetails = { _ in ModelDetails(kind: .receipt, values: [
            .merchant: "GREEN LANE DELI", .date: "18/03/2026", .total: "10.25", .tax: "1.71", .currency: "GBP",
        ]) }
        let document = EvaluationFixtures.document([["GREEN LANE DELI", "18/03/2026 12:41", "Soup of the day   £4.50", "Sandwich   £5.75",
                                                     "VAT 20%   £1.71", "TOTAL   £10.25"]])
        let details = try #require(try await KeyDetailReader(model: model).read(document, language: Locale(identifier: "en_GB")))
        #expect(details.values[.total]?.text == "£10.25")
        #expect(details.values[.tax]?.text == "£1.71")
        #expect(details.values[.total]?.boxes.count == 1)
        #expect(details.values[.currency]?.text == "£", "the currency on its own is still the page's sign")
        #expect(details.values[.date]?.text == "18/03/2026")
    }

    @Test func noSignWhereThePagePrintsNone() async throws {
        let model = FakeLanguageModel()
        model.onDetails = { _ in ModelDetails(kind: .receipt, values: [.merchant: "HARBOUR LIGHT CAFE", .total: "7.56", .currency: "USD"]) }
        let document = EvaluationFixtures.document([["HARBOUR LIGHT CAFE", "Flat white   3.80", "TOTAL   7.56"]])
        let details = try #require(try await KeyDetailReader(model: model).read(document, language: Locale(identifier: "en_US")))
        #expect(details.values[.total]?.text == "7.56")
        #expect(details.values[.currency] == nil, "USD is nowhere on the page")
    }
}
