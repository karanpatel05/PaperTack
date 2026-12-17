import Foundation
import Testing
import PaperTackCore
// In the package the lease comes from the test-support module; in the iOS
// app's canvas test target the file is compiled in alongside this one.
#if canImport(PaperTackTestSupport)
import PaperTackTestSupport
#endif
@testable import PaperTackAI

/// The four engines against a fake model that also says the wrong things.
/// What is checked is what the engines keep: only pages the words are on,
/// only folders that exist, only values in the text, and never an answer
/// without a citation from the model.
///
/// Where a request holds several pages, a fake point's words are its page's
/// own: there a page is cited where the point's words are found, not where
/// the model says.
@Suite struct EngineTests {
    let english = Locale(identifier: "en_US")
    var letter: DocumentText { EvaluationFixtures.document(EvaluationFixtures.letters[0].pages) }

    private func words(_ count: Int, _ word: String) -> String {
        Array(repeating: word, count: count).joined(separator: " ")
    }

    // MARK: - Summaries

    /// A short document is read a page at a time; a point cites its page,
    /// and empty and repeated points are dropped. (A point citing a page
    /// never shown: `inASectionOfSeveralPagesAPointCitesThePageItsWordsAreOn`.)
    @Test func pointsCiteTheirPagesAndTheModelsMistakesAreDropped() async throws {
        let model = FakeLanguageModel()
        let byPage: [Int: [ModelSummaryPoint]] = [
            1: [ModelSummaryPoint(text: "The workshop is on 18 April.", labels: [1]),
                ModelSummaryPoint(text: "   ", labels: [1]),
                ModelSummaryPoint(text: "The workshop is on 18 April.", labels: [3])],
            2: [ModelSummaryPoint(text: "About forty members will come.", labels: [2, 9])],
        ]
        model.onSummarize = { request in request.passages.flatMap { byPage[$0.label] ?? [] } }
        let summary = try await Summarizer(model: model).summarize(letter, language: english)
        #expect(summary.points.map(\.text) == ["The workshop is on 18 April.", "About forty members will come."])
        #expect(summary.points.map { $0.citations.map(\.pageID.rawValue) } == [["page-1"], ["page-2"]])
        #expect(model.summaries.map { $0.passages.map(\.label) } == [[1], [2], [3]])
    }

    /// A document longer than a request goes in parts, each within the
    /// budget; too many points are summarised again, each new point citing
    /// every page its sources cited. Fourteen pages, past the twelve read a
    /// page at a time.
    @Test func aLongDocumentGoesInPartsAndIsSummarisedAgainKeepingItsPages() async throws {
        let model = FakeLanguageModel()
        model.context = 1_600  // 500 tokens of room: one 300-word page a request
        let document = EvaluationFixtures.document((1...14).map { [words(300, "page\($0)")] })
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
        #expect(first.flatMap { $0.passages.map(\.label) } == Array(1...14), "every page once, in order")
        for request in model.summaries {
            let cost = request.passages.reduce(0) { $0 + FakeLanguageModel.tokens($1.text) + PassagePlanner.tokensPerPassage }
            #expect(cost <= 500, "a request of \(cost) tokens")
        }
        #expect(summary.points.count == 7)
        #expect(summary.points.first?.citations.map(\.number) == [1, 2])
        #expect(summary.points.last?.citations.map(\.number) == [13, 14])
    }

    /// The model says a request was too long after all: it is asked again
    /// on halves, and every page still answers. Seven pages, so that a
    /// request holds several.
    @Test func aRequestTheModelFindsTooLongIsSplitAndAskedAgain() async throws {
        let model = FakeLanguageModel()
        model.onSummarize = { request in
            guard request.passages.count == 1 else { throw AIError.contextExceeded }
            return [ModelSummaryPoint(text: "About: " + request.passages[0].text, labels: [request.passages[0].label])]
        }
        let document = EvaluationFixtures.document((1...7).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(summary.points.flatMap { $0.citations.map(\.number) } == Array(1...7))
        #expect(model.summaries.contains { $0.passages.count > 1 }, "a request of several pages was tried")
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
        model.onSummarize = { request in
            [ModelSummaryPoint(text: request.passages.map(\.text).joined(separator: " "), labels: request.passages.map(\.label))]
        }
        let document = EvaluationFixtures.document((1...20).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(model.summaries.count == 4, "four sections of five pages")
        #expect(model.summaries.allSatisfy { Set($0.passages.map(\.label)).count <= 5 })
        #expect(model.summaries.allSatisfy { $0.maximumPoints == 2 }, "each section gives its share of seven")
        #expect(Set(summary.points.flatMap { $0.citations.map { ($0.number - 1) / 5 } }) == Set(0..<4), "every section cited")
        #expect(summary.unsummarisedPages.isEmpty)
    }

    /// A section whose answer fails is left out, its pages said, and the
    /// others' points kept; only when every section fails is it an error.
    @Test func aFailedSectionIsLeftOutAndTheOthersKept() async throws {
        let model = FakeLanguageModel()
        model.context = 100_000
        model.onSummarize = { request in
            if request.passages.contains(where: { $0.label == 12 }) { throw AIError.failed("decodingFailure") }
            return [ModelSummaryPoint(text: request.passages[0].text, labels: [request.passages[0].label])]
        }
        let document = EvaluationFixtures.document((1...20).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(summary.points.map { $0.citations.map(\.number) } == [[1], [6], [16]])
        #expect(summary.unsummarisedPages.map(\.number) == Array(11...15))

        model.onSummarize = { _ in throw AIError.failed("decodingFailure") }
        await #expect(throws: AIError.failed("decodingFailure")) { try await Summarizer(model: model).summarize(document, language: english) }
    }

    // MARK: - A short document page by page; pages from the page text

    var lease: DocumentText { EvaluationFixtures.document(SyntheticLease.pages) }

    /// The lease's points as Apple's model numbered them on Video Engine's
    /// lease (2026-12-16): 1, 2, 3 in the order written, whatever page they
    /// are from. Each request gets the points of the pages in it.
    private func leaseModel() -> FakeLanguageModel {
        let byPage: [Int: [String]] = [
            1: ["This is a lease between Harbourview Lettings Ltd and Mara Quill.",
                "The lease begins on 1 February 2027 and ends on 31 January 2028.",
                "The rent is $1,450 a month, due on the first day of each month."],
            2: ["Pets need the Landlord's written consent; one cat is allowed with a $300 pet deposit.",
                "The Tenant pays for electricity, gas and internet."],
            3: ["The Tenant may not sublet the flat without the Landlord's written consent.",
                "The lease was signed by Mara Quill and Owen Pryce on 12 January 2027."],
        ]
        let model = FakeLanguageModel()
        model.onSummarize = { request in
            request.passages.flatMap { byPage[$0.label] ?? [] }.prefix(request.maximumPoints).enumerated()
                .map { ModelSummaryPoint(text: $0.element, labels: [$0.offset + 1]) }
        }
        return model
    }

    /// A document of up to six pages is read a page at a time, so every page
    /// has its say: in one request of the lease's three pages, Apple's model
    /// wrote every point from page 1 (Video Engine, 2026-12-16; the PM: a
    /// short document's summary covers all of it).
    @Test func aShortDocumentIsReadAPageAtATimeAndEveryPageHasItsSay() async throws {
        let model = leaseModel()
        let summary = try await Summarizer(model: model).summarize(lease, language: english)
        #expect(model.summaries.map { $0.passages.map(\.label) } == [[1], [2], [3]])
        #expect(model.summaries.allSatisfy { $0.maximumPoints == 3 }, "nine points for three pages, three a page")
        #expect(Set(summary.points.flatMap { $0.citations.map(\.number) }) == [1, 2, 3])
    }

    /// A point cites the page it came from, whatever number the model gives:
    /// on the lease the model numbered its points 1, 2, 3, and the dates were
    /// shown as page 2 and the rent as page 3.
    @Test func aPointCitesThePageItCameFromWhateverNumberTheModelGives() async throws {
        let summary = try await Summarizer(model: leaseModel()).summarize(lease, language: english)
        #expect(summary.points.map(\.text) == [
            "This is a lease between Harbourview Lettings Ltd and Mara Quill.",
            "The lease begins on 1 February 2027 and ends on 31 January 2028.",
            "The rent is $1,450 a month, due on the first day of each month.",
            "Pets need the Landlord's written consent; one cat is allowed with a $300 pet deposit.",
            "The Tenant pays for electricity, gas and internet.",
            "The Tenant may not sublet the flat without the Landlord's written consent.",
            "The lease was signed by Mara Quill and Owen Pryce on 12 January 2027.",
        ])
        #expect(summary.points.map { $0.citations.map(\.number) } == [[1], [1], [1], [2], [2], [3], [3]])
    }

    /// The points allowed grow with the pages: seven for one page, one more
    /// for each further page up to six, and twelve from six to twelve pages,
    /// each page asked for its share and every page keeping at least one.
    /// From thirteen pages, sections of five and seven points, as before
    /// (the PM's ruling A, 2026-12-16).
    @Test(arguments: [(1, 7), (2, 8), (3, 9), (4, 10), (5, 11), (6, 12), (7, 12), (11, 12), (12, 12), (13, 7)])
    func thePointsAllowedGrowWithThePages(_ pages: Int, _ allowed: Int) async throws {
        let model = FakeLanguageModel()
        let names = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        model.onSummarize = { request in
            (0..<request.maximumPoints).map { index in
                let page = request.passages[index % request.passages.count].label
                return ModelSummaryPoint(text: "Day \(page) on site, point \(names[index]).", labels: [page])
            }
        }
        // Pages with real text, so none is passed over as nearly empty.
        let document = EvaluationFixtures.document((1...pages).map {
            ["Day \($0) on site: the crew poured the concrete, set the columns and laid the blocks before the rain."]
        })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(summary.points.count == allowed)
        let cited = Set(summary.points.flatMap { $0.citations.map(\.number) })
        if pages <= 12 {
            #expect(model.summaries.map { $0.passages.map(\.label) } == (1...pages).map { [$0] }, "a request a page")
            #expect(cited == Set(1...pages), "every page has its say")
            if pages >= 6 {
                let perPage = Dictionary(grouping: summary.points.flatMap { $0.citations.map(\.number) }, by: { $0 }).mapValues(\.count)
                #expect(perPage.values.min() ?? 0 >= 1, "no page left out under the cap of twelve")
            }
        } else {
            #expect(model.summaries.map(\.passages.count) == [5, 5, 3])
        }
    }

    /// In a request of several pages (a long document's sections), a point
    /// cites the page its words are on, not the page the model names; a
    /// point whose words are on none of them is kept with no page, rather
    /// than a wrong one (PM, 2026-12-16); a point citing only a page never
    /// shown is dropped, as before.
    @Test func inASectionOfSeveralPagesAPointCitesThePageItsWordsAreOn() async throws {
        let model = FakeLanguageModel()
        model.context = 100_000
        model.onSummarize = { request in
            guard request.passages.first?.label == 1 else {
                return [ModelSummaryPoint(text: request.passages[0].text, labels: [request.passages[0].label])]
            }
            return [
                ModelSummaryPoint(text: "Day 3 on site.", labels: [1]),
                ModelSummaryPoint(text: "The crew stopped for a parking inspection.", labels: [2]),
                ModelSummaryPoint(text: "A point about a page never shown.", labels: [9]),
            ]
        }
        let document = EvaluationFixtures.document((1...20).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(Array(summary.points.map(\.text).prefix(2)) == ["Day 3 on site.", "The crew stopped for a parking inspection."])
        #expect(Array(summary.points.map { $0.citations.map(\.number) }.prefix(2)) == [[3], []])
        #expect(!summary.points.map(\.text).contains("A point about a page never shown."))
    }

    /// A nearly empty page (a title, a page left blank) is not asked about on
    /// its own: shown alone, Apple's model writes a point about nothing (PM,
    /// 2026-12-16). The handbook's six pages are a title, three subjects, a
    /// blank page and the signatures; four are asked about, with ten points
    /// between them.
    @Test func aNearlyEmptyPageIsNotAskedAboutOnItsOwn() async throws {
        let model = FakeLanguageModel()
        model.onSummarize = { request in request.passages.map { ModelSummaryPoint(text: $0.text, labels: [$0.label]) } }
        let summary = try await Summarizer(model: model).summarize(EvaluationFixtures.document(SyntheticHandbook.pages(6)), language: english)
        #expect(model.summaries.map { $0.passages.map(\.label) } == [[2], [3], [4], [6]])
        #expect(model.summaries.allSatisfy { $0.maximumPoints == 3 }, "ten points for four pages with text")
        #expect(Set(summary.points.flatMap { $0.citations.map(\.number) }) == [2, 3, 4, 6])
        #expect(summary.unsummarisedPages.isEmpty, "a page passed over is not a page left unsummarised")
    }

    /// Up to twelve pages with text are read a page at a time, the pages
    /// passed over not counting: the handbook in fourteen pages (a title, a
    /// blank page, eleven subjects and the signatures) is asked about on its
    /// twelve pages with text, each keeping one of twelve points. In fifteen
    /// pages it has thirteen, and goes in sections of five as before (the
    /// PM's ruling A, 2026-12-16).
    @Test func twelvePagesWithTextAreReadAPageAtATimeAndThirteenInSections() async throws {
        let model = FakeLanguageModel()
        model.context = 100_000
        model.onSummarize = { request in
            request.passages.flatMap { passage in
                [ModelSummaryPoint(text: passage.text, labels: [passage.label]),
                 ModelSummaryPoint(text: passage.text.split(separator: "\n").dropFirst().joined(separator: "\n"), labels: [passage.label])]
            }
        }
        let twelve = try await Summarizer(model: model).summarize(EvaluationFixtures.document(SyntheticHandbook.pages(14)), language: english)
        #expect(model.summaries.map { $0.passages.map(\.label) } == (2...12).map { [$0] } + [[14]])
        #expect(twelve.points.count == 12)
        #expect(twelve.points.map { $0.citations.map(\.number) } == (2...12).map { [$0] } + [[14]], "one point a page, in order")

        let model13 = FakeLanguageModel()
        model13.context = 100_000
        model13.onSummarize = model.onSummarize
        let thirteen = try await Summarizer(model: model13).summarize(EvaluationFixtures.document(SyntheticHandbook.pages(15)), language: english)
        #expect(model13.summaries.map { $0.passages.map(\.label) } == [Array(1...5), Array(6...10), Array(11...15)])
        #expect(thirteen.points.count == 7)
    }

    /// A page of short lines that are its content (an invoice's items, a
    /// form, a list) is no nearly empty page: it is asked about on its own.
    /// Only a page with little text in all is passed over (QA 3,
    /// 2026-12-16: an invoice's page of items was never summarised).
    @Test func aPageOfShortLinesIsStillAskedAbout() async throws {
        let model = FakeLanguageModel()
        model.onSummarize = { request in request.passages.map { ModelSummaryPoint(text: $0.text, labels: [$0.label]) } }
        let items = ["Milk", "Bread", "Eggs", "Butter", "Cheese", "Apples", "Pears", "Rice", "Pasta", "Coffee", "Tea", "Sugar", "Flour",
                     "Oats", "Honey", "Jam", "Soap", "Salt", "Beans", "Lentils", "Yogurt", "Cream", "Juice", "Water", "Olives"]
        let document = EvaluationFixtures.document([
            ["INVOICE 2041", "Northwind Grocers Ltd, 8 Mill Street, Fairhaven, invoices Harbour Lane Café for the goods below.",
             "The goods were delivered on 3 March 2027 to the café's kitchen door, as agreed."],
            items.enumerated().map { "\($0.element) \($0.offset + 1) x \($0.offset + 2).10" },
            ["Total due: £412.60, payable within 30 days by bank transfer to Northwind Grocers Ltd.",
             "Late payment carries interest of 2% a month on the amount still owed."],
        ])
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(model.summaries.map { $0.passages.map(\.label) } == [[1], [2], [3]])
        #expect(Set(summary.points.flatMap { $0.citations.map(\.number) }) == [1, 2, 3])
    }

    /// A document whose pages all have little text is still summarised: its
    /// pages are read together, in one request.
    @Test func aDocumentOfShortPagesIsReadInOneRequest() async throws {
        let model = FakeLanguageModel()
        model.onSummarize = { request in request.passages.map { ModelSummaryPoint(text: $0.text, labels: [$0.label]) } }
        let document = EvaluationFixtures.document([["Quarterly report", "Sales grew in the north."], ["Notes", "Nothing to add this week."],
                                                    ["The launch moves to March.", "The budget is approved."]])
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        #expect(model.summaries.map { $0.passages.map(\.label) } == [[1, 2, 3]])
        #expect(summary.points.map { $0.citations.map(\.number) } == [[1], [2], [3]])
    }

    /// In a long document's section of pages 6 to 10, a point the model
    /// numbers 1, 2 (its own order, as on Video Engine's lease) is kept and
    /// cited where its words are; it used to be dropped as citing nothing
    /// shown (PM, 2026-12-16). One whose words are on none of the pages, and
    /// whose numbers are none of them either, is still dropped.
    @Test func aPointNumberedOutsideItsSectionIsKeptByItsWords() async throws {
        let model = FakeLanguageModel()
        model.context = 100_000
        model.onSummarize = { request in
            guard request.passages.first?.label == 6 else {
                return [ModelSummaryPoint(text: request.passages[0].text, labels: [request.passages[0].label])]
            }
            return [
                ModelSummaryPoint(text: "Day 8 on site.", labels: [1, 2]),
                ModelSummaryPoint(text: "Day 10 on site.", labels: []),
                ModelSummaryPoint(text: "The crew stopped for a parking inspection.", labels: [3]),
            ]
        }
        let document = EvaluationFixtures.document((1...20).map { ["Day \($0) on site."] })
        let summary = try await Summarizer(model: model).summarize(document, language: english)
        let section = summary.points.filter { $0.text.hasPrefix("Day 8") || $0.text.hasPrefix("Day 10") || $0.text.contains("crew") }
        #expect(section.map(\.text) == ["Day 8 on site.", "Day 10 on site."])
        #expect(section.map { $0.citations.map(\.number) } == [[8], [10]])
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

    /// An answer cites the page its words are on, not the one the model
    /// names. An answer with no words to find ("No.") is found by the
    /// question's, and one found on no page is shown with no page rather
    /// than a wrong one (PM, 2026-12-16).
    @Test(arguments: [
        ("When does the lease end?", ModelAnswer(found: true, text: "On 31 January 2028.", labels: [3]), [1]),
        // The model named pages 1 and 2 on Video Engine's lease (QA 3, 2026-12-16): page 2's pet deposit is not this one.
        ("When is the deposit due?", ModelAnswer(found: true, text: "$2,900, before moving in.", labels: [1, 2]), [1]),
        ("Are pets allowed?", ModelAnswer(found: true, text: "Only one cat, with the Landlord's written consent.", labels: [1]), [2]),
        ("May the Tenant sublet the flat?", ModelAnswer(found: true, text: "No.", labels: [1]), [3]),
        ("Is there a garden?", ModelAnswer(found: true, text: "Yes, a small one.", labels: [2]), [Int]()),
    ])
    func anAnswerCitesThePageItsWordsAreOn(_ question: String, _ given: ModelAnswer, _ pages: [Int]) async throws {
        let model = FakeLanguageModel()
        model.onAnswer = { _ in given }
        let answer = try await DocumentQuestions(model: model).answer(question, in: lease, language: english)
        guard case .answer(let text, let citations) = answer else { Issue.record("no answer: \(answer)"); return }
        #expect(text == given.text)
        #expect(citations.map(\.number) == pages)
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

    /// The two papers the Key Details screen's UI tests seed to see its
    /// "another language" sentence (feature engineer 2, 2026-12-10), as the
    /// scripted model and the reader take them. A German till receipt whose
    /// total stands under a label of known words: rows, and said to be in
    /// another language. The same with "Datum:" and "Total inkl. MwSt": said
    /// to be in another language, with no row at all.
    ///
    /// The scripted model gives a kind only for a line that says "total",
    /// for the word invoice, facture or factura, or for a phone or an
    /// email: a receipt whose total stands under "SUMME" is nothing to it,
    /// and the screen then gets no answer and no hint. If the word lists
    /// here ever learn "inkl" or "Datum", the second paper needs other
    /// words; plain letters keep a seeded PDF's text out of the question.
    @Test func theScriptedModelShowsAPaperInAnotherLanguageWithAndWithoutRows() async throws {
        let reader = KeyDetailReader(model: ScriptedLanguageModel())
        let withRows = ["BACKHAUS HOFMANN", "Marktplatz 12, 86150 Augsburg", "16.04.2026", "2x Brezel 1,80", "Roggenbrot 3,90", "Kaffee 2,50",
                        "TOTAL EUR 8,20", "Bar EUR 10,00", "Wechselgeld EUR 1,80", "MwSt 7 % netto 7,66 Steuer 0,54", "Bon-Nr. 004512 Kasse 2",
                        "Vielen Dank und auf Wiedersehen!"]
        let shown = try #require(try await reader.read(EvaluationFixtures.document([withRows]), language: english))
        #expect(shown.kind == .receipt)
        #expect(shown.seemsToBeInAnotherLanguage)
        #expect(Set(shown.values.keys) == [.total, .date], "\(shown.values.mapValues(\.text))")
        #expect(shown.values[.total]?.text == "EUR 8,20")
        #expect(shown.values[.date]?.text == "16.04.2026")
        var withoutRows = withRows
        withoutRows[2] = "Datum: 16.04.2026"
        withoutRows[6] = "Total inkl. MwSt EUR 8,20"
        let bare = try #require(try await reader.read(EvaluationFixtures.document([withoutRows]), language: english))
        #expect(bare.kind == .receipt)
        #expect(bare.seemsToBeInAnotherLanguage)
        #expect(bare.values.isEmpty, "\(bare.values.mapValues(\.text))")
        // Under "SUMME" the scripted model sees no receipt: no answer.
        var summe = withRows
        summe[6] = "SUMME EUR 8,20"
        #expect(try await reader.read(EvaluationFixtures.document([summe]), language: english) == nil)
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

/// An invoice the model calls a receipt is read as an invoice only when the
/// page says it is still to be paid and carries an invoice's number or who
/// it is billed to; a till receipt stays a receipt whatever words it
/// carries, and shows no row that is not its own. PM, 2026-12-07: French and
/// Spanish invoices lost their number and due date. QA (3), 2026-12-09: the
/// rule's first form (`cf416d2`, taken out in `35157c3`) showed six till
/// receipts as invoices. The papers are `EvaluationFixtures.tillDetails`.
@Suite struct InvoiceOrReceiptTests {
    private func read(_ lines: [String], language: String, kind: DetailKind, _ values: [DetailField: String]) async throws -> KeyDetails? {
        let model = FakeLanguageModel()
        model.onDetails = { _ in ModelDetails(kind: kind, values: values) }
        return try await KeyDetailReader(model: model).read(EvaluationFixtures.document([lines]), language: Locale(identifier: language))
    }

    @Test func aTillReceiptStaysAReceipt() async throws {
        let receipts = EvaluationFixtures.tillDetails.filter { $0.kind == .receipt }
        #expect(receipts.count == 9)
        for fixture in receipts {
            #expect(!KeyDetailReader.looksLikeAnInvoice(EvaluationFixtures.document([fixture.lines]).pages), "\(fixture.lines[0])")
            let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .receipt, [.merchant: fixture.lines[0]]),
                                       "\(fixture.lines[0])")
            #expect(details.kind == .receipt, "\(fixture.lines[0])")
            #expect(details.values[.merchant]?.text == fixture.lines[0])
        }
    }

    /// As Apple's model answered such papers: a receipt, the sender under
    /// the shop, the customer under the supplier.
    @Test func anInvoiceCalledAReceiptIsReadAsAnInvoice() async throws {
        let invoices = EvaluationFixtures.tillDetails.filter { $0.kind == .invoice && $0.expected[.invoiceNumber] != nil }
        #expect(invoices.count == 5)
        #expect(Set(invoices.map(\.language)) == ["en", "fr", "es"])
        for fixture in invoices {
            var given = fixture.expected
            given[.merchant] = given.removeValue(forKey: .supplier)
            let customer = try #require(fixture.notTheSeller.first, "\(fixture.lines[0]) names its customer")
            given[.supplier] = customer
            let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .receipt, given), "\(fixture.lines[0])")
            #expect(details.kind == .invoice, "\(fixture.lines[0])")
            #expect(details.values[.merchant] == nil, "\(fixture.lines[0])")
            for field in [DetailField.supplier, .invoiceNumber, .dueDate] {
                #expect(details.values[field]?.text == fixture.expected[field], "\(fixture.lines[0]): \(field)")
            }
        }
    }

    /// Each part of the bar, on its own lines.
    @Test func whatMakesAPageAnInvoice() {
        let cases: [(String, [String], Bool)] = [
            ("a number and a date to pay by", ["Atelier Morin", "Facture n° 2026-17", "Échéance : 30/04/2026", "Total 120,00 €"], true),
            ("a number and payment terms", ["OAKLEAF JOINERY", "INVOICE 2291", "Terms: Net 30", "Total $410.00"], true),
            ("billed to and a date to pay by", ["Viveros Sol", "Facturar a: Hotel Mirador", "Vencimiento: 30/04/2026", "Total 95,00 €"], true),
            ("billed to and to pay within 30 days", ["Oakleaf Joinery", "Billed to: Larch House", "Please pay within 30 days.", "Total $410.00"], true),
            ("a number and a named customer, nothing left to pay",
             ["LIBRAIRIE DU PORT", "Facture n° 004512", "Client : Luc Tremblay", "02/03/2026", "TOTAL 18,90 €"], false),
            ("a date to pay by and a customer line, no number and no billed-to",
             ["Oakleaf Joinery", "Customer: Larch House", "Due date: 04/30/2026", "Total $410.00"], false),
            ("a folio and a date to pay by, no invoice word", ["ABARROTES LUPITA", "Folio: 20417", "Vence: 30/04/2026", "TOTAL $95.00"], false),
            ("a simplified invoice", ["BAR CENTRAL", "Factura simplificada N.º 004512", "Vence: 30/04/2026", "TOTAL 9,50 €"], false),
            ("a ticket's number", ["CINÉ LUMIÈRE", "Ticket n° 004512", "Payable avant le 30/04/2026", "TOTAL 9,50 €"], false),
            ("an invoice number and a date to pay by, paid in cash at the till",
             ["OAKLEAF HARDWARE", "Invoice #: 48213", "Due date: 04/20/2026", "Total 20.51", "Cash 25.00", "Change 4.49"], false),
            ("an invoice number and a date to pay by, paid by a masked card",
             ["OAKLEAF HARDWARE", "Invoice #: 48213", "Due date: 04/20/2026", "Total 20.51", "VISA ************2291"], false),
            ("returns within 30 days is no payment term",
             ["OAKLEAF HARDWARE", "Invoice #: 48213", "Bill to: Larch House", "Total 20.51", "Returns within 30 days with this receipt"], false),
            ("a date to return by is no date to pay by",
             ["OAKLEAF HARDWARE", "Invoice #: 48213", "Total 20.51", "Returns due by 05/20/2026"], false),
            ("a date to exchange by is no date to pay by",
             ["BOUTIQUE LILAS", "Facture n° 48213", "Total 20,51 €", "Échange ou remboursement : date limite 20/05/2026"], false),
            ("a part's change is not change given", ["Taller Ruiz", "Factura n.º 77", "Cambio de aceite 450.00", "Vence: 30/04/2026"], true),
        ]
        for (label, lines, want) in cases {
            #expect(KeyDetailReader.looksLikeAnInvoice(EvaluationFixtures.document([lines]).pages) == want, "\(label)")
        }
    }

    /// Three signs the bar takes since 2026-12-10, and the tickets that
    /// carry them and stay receipts.
    @Test func aHeadingAReceptorAndPayableOnReceipt() async throws {
        let cases: [(String, [String], Bool)] = [
            ("FACTURA alone, a Folio, a Receptor and a date to pay by",
             ["FACTURA", "Papelería El Faro", "Folio: PF-2291", "Receptor: Colegio Las Lomas", "Total $1,392.00",
              "Fecha límite de pago: 23/04/2026"], true),
            ("a Receptor and a date to pay by, no heading", ["Papelería El Faro", "Receptor: Colegio Las Lomas", "Vence: 23/04/2026"], true),
            ("INVOICE alone and due on receipt", ["INVOICE", "Harlow Window Cleaning", "No. 2209", "Total $60.00", "Due on receipt"], true),
            ("a number and payable on receipt, French", ["Plomberie Girard", "Facture n° PG-0412", "Total 104,50 €", "Payable à réception"], true),
            ("a number and payable as soon as received, French",
             ["Plomberie Girard", "Facture n° PG-0412", "Total 104,50 €", "Paiement dès réception de la facture"], true),
            ("a number and payment on receipt of the invoice, Spanish",
             ["Jardinería Los Sauces", "Factura n.º JS-0177", "Total 217,80 €", "Pago a la recepción de la factura"], true),
            ("a simplified invoice, even with a date to pay by",
             ["FACTURA SIMPLIFICADA", "BAR LA PLAZA", "N.º T-0048812", "TOTAL 25,00 €", "Vence: 23/04/2026"], false),
            ("a simplified invoice in French, payable on receipt",
             ["Facture simplifiée", "BOULANGERIE DU PONT", "N° 004418", "TOTAL 2,60 €", "Payable à réception"], false),
            ("a ticket headed FACTURA, paid in cash", ["FACTURA", "FARMACIA SAN MARTÍN", "TOTAL Bs 38.00", "Efectivo Bs 50.00", "Cambio Bs 12.00",
                                                       "Vence: 23/04/2026"], false),
            ("a ticket headed FACTURE, paid by card", ["FACTURE", "TABAC DU CENTRE", "TOTAL 9,50 €", "Payé CB", "Payable à réception"], false),
            ("a ticket headed FACTURA, a card's line with its amount",
             ["FACTURA", "BAR LA PLAZA", "TOTAL 25,00 €", "Tarjeta   25,00 €", "Vence: 23/04/2026"], false),
            ("a ticket headed INVOICE with a card's approval", ["INVOICE", "CITY ELECTRONICS", "Total 25.92", "VISA ****7710 APPROVED",
                                                                "Due on receipt"], false),
            ("a ticket headed FACTURA with nothing to pay", ["FACTURA", "FARMACIA SAN MARTÍN", "N.º 001-004-0088123", "TOTAL Bs 38.00"], false),
            ("a ticket headed FACTURA and the day its warranty runs out",
             ["FACTURA", "ELECTRO SUR", "N.º 001-0088123", "TOTAL Bs 380.00", "Garantía vence: 15/04/2027"], false),
            ("a ticket headed INVOICE and the day a coupon runs out",
             ["INVOICE", "CITY ELECTRONICS", "No. 88-20417", "Total 25.92", "Coupon due to expire 05/15/2026"], false),
            ("a ticket headed FACTURE and points that run out",
             ["FACTURE", "TABAC DU CENTRE", "TOTAL 9,50 €", "Vos points fidélité : échéance 31/12/2026"], false),
            ("a ticket headed FACTURA and the day its tax code runs out, as Argentina's tills print",
             ["FACTURA", "KIOSCO EL SOL", "TOTAL $ 1.500,00", "CAE N°: 74123456789012", "Vencimiento CAE: 25/04/2026"], false),
            ("a ticket headed FACTURA and the last day its numbers may be issued, as Honduras's tills print",
             ["FACTURA", "PULPERÍA LA BENDICIÓN", "CAI: 35B1A2-9F0C11", "Fecha límite de emisión: 30/06/2026", "TOTAL L 120.00"], false),
            ("a Receptor on a paid ticket", ["OXXO SUC. CENTRO", "Receptor: PUBLICO EN GENERAL", "TOTAL $18.00", "Efectivo $20.00",
                                              "Cambio $2.00"], false),
            ("a Receptor that is a till's placeholder, with a date to pay by",
             ["OXXO SUC. CENTRO", "Receptor: PUBLICO EN GENERAL", "TOTAL $18.00", "Vence: 23/04/2026"], false),
            ("the word inside a sentence is no heading",
             ["TIENDAS LA PALMA", "Si requiere factura, solicítela en caja", "TOTAL $37.50", "Vence: 23/04/2026"], false),
        ]
        for (label, lines, want) in cases {
            #expect(KeyDetailReader.looksLikeAnInvoice(EvaluationFixtures.document([lines]).pages) == want, "\(label)")
        }
        // The fixtures: every ticket stays a receipt and every invoice
        // becomes one, the model calling each a receipt.
        #expect(EvaluationFixtures.headedDetails.filter { $0.kind == .receipt }.count == 4)
        for fixture in EvaluationFixtures.headedDetails {
            let name = try #require(fixture.expected[.merchant] ?? fixture.expected[.supplier])
            let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .receipt, [.merchant: name]),
                                       "\(name)")
            #expect(details.kind == fixture.kind, "\(name)")
        }
        // And the model calling each ticket an invoice, as it does for a
        // heading that says so: the till's own lines make it a receipt.
        for fixture in EvaluationFixtures.headedDetails where fixture.kind == .receipt {
            let name = try #require(fixture.expected[.merchant])
            let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .invoice, [.supplier: name]), "\(name)")
            #expect(details.kind == .receipt, "\(name), called an invoice")
        }
    }

    /// What a till prints when it is paid: cash with a currency's letters
    /// before the figure, and a card's own line with its amount.
    @Test func cashAndACardsLineAreATills() {
        let paid = ["Efectivo   Bs 50.00", "Cash USD 20.00", "Efectivo: S/ 50.00", "Cambio RD$ 12.00", "Tarjeta   25,00 €", "Carte bancaire 5,50 €",
                    "CB 12,40", "VISA                  7.56", "Credit card 25.92", "Tarjeta de crédito 1.250,00", "Cash 25.00", "Rendu 2,40 €"]
        for line in paid {
            #expect(KeyDetailReader.wasPaidAtATill([DetailMatching.foldedText(line)]), "\(line)")
        }
        let not = ["Cambio de aceite 450.00", "Card ending 4417", "Carte fidélité n° 300418", "Carteles A3 x200 160,00", "Card fee 2.00",
                   "Tarjeta regalo 25,00", "Cartes de visite x100 45,00", "Visa application fee 160.00", "Cash on delivery: 20.00 extra",
                   "Change of address fee 5.00"]
        for line in not {
            #expect(!KeyDetailReader.wasPaidAtATill([DetailMatching.foldedText(line)]), "\(line)")
        }
    }

    /// The worst case: the model itself calls a ticket an invoice and gives
    /// its misleading lines as an invoice's values. No such row is shown.
    @Test func aTicketCalledAnInvoiceShowsNoWrongRow() async throws {
        let cases: [(shop: String, language: String, number: String?, due: String?)] = [
            ("TIENDAS LA PALMA", "es", "5520187", nil),
            ("MERCADO SAN ANTÓN", "es", "77120", "09/05/2026"),
            ("LIBRAIRIE DES ARCADES", "fr", "300418", "11/05/2026"),
            ("GREENFIELD GARDEN CENTRE", "en", "0091-4471", "05/11/2026"),
            ("RIVERSIDE CAR PARK", "en", "118204", "04/13/2026"),
            ("CAFETERÍA EL PUENTE", "es", "0031", nil),
            ("QUINCAILLERIE DU FAUBOURG", "fr", "5501827", nil),
        ]
        for item in cases {
            let fixture = try #require(EvaluationFixtures.tillDetails.first(where: { $0.lines[0] == item.shop }))
            var given: [DetailField: String] = [.supplier: item.shop]
            given[.invoiceNumber] = item.number
            given[.dueDate] = item.due
            let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .invoice, given), "\(item.shop)")
            #expect(details.values[.invoiceNumber] == nil, "\(item.shop): \(details.values[.invoiceNumber]?.text ?? "")")
            #expect(details.values[.dueDate] == nil, "\(item.shop): \(details.values[.dueDate]?.text ?? "")")
        }
    }

    /// As Apple's model answered a restaurant's bill that prints "Invoice
    /// #": an invoice, with the card's line as the supplier. It was paid at
    /// the till, so it is a receipt, and a card's line is never a name.
    @Test func anInvoicePaidAtATillIsAReceipt() async throws {
        let fixture = try #require(EvaluationFixtures.tillDetails.first(where: { $0.lines[0] == "THE OLD MILL KITCHEN" }))
        let said: [DetailField: String] = [.date: "04/12/2026", .invoiceNumber: "20417", .merchant: "THE OLD MILL KITCHEN",
                                           .supplier: "MASTERCARD **** 3305 AUTH 91K204", .tax: "1.88", .total: "25.38"]
        let details = try #require(try await read(fixture.lines, language: "en_US", kind: .invoice, said))
        #expect(details.kind == .receipt)
        #expect(details.values[.merchant]?.text == "THE OLD MILL KITCHEN")
        #expect(details.values[.supplier] == nil)
        #expect(details.values[.invoiceNumber] == nil)
        #expect(details.values[.total]?.text == "25.38")
        // Even where the paper stays an invoice, the card's line is no name.
        let lines = ["Oakleaf Joinery", "Invoice no. NE-30218", "Due date: 04/30/2026", "Total $410.00", "Paid VISA ************2291"]
        let invoice = try #require(try await read(lines, language: "en_US", kind: .invoice,
                                                  [.supplier: "VISA ************2291", .merchant: "Oakleaf Joinery", .invoiceNumber: "NE-30218"]))
        #expect(invoice.kind == .invoice, "it names a date to pay by")
        #expect(invoice.values[.supplier]?.text == "Oakleaf Joinery")
        // No invoice among the fixtures was paid at a till with nothing left to pay.
        let all = EvaluationFixtures.details + EvaluationFixtures.heldOutDetails + EvaluationFixtures.variantDetails
            + EvaluationFixtures.trapDetails + EvaluationFixtures.dateDetails + EvaluationFixtures.canadaDetails + EvaluationFixtures.refusedDetails
            + EvaluationFixtures.tillDetails
        for fixture in all where fixture.kind == .invoice {
            #expect(KeyDetailReader.kind(.invoice, on: EvaluationFixtures.document([fixture.lines]).pages) == .invoice, "\(fixture.lines.prefix(2))")
        }
    }

    /// A Mexican invoice's number is its Folio, under the heading FACTURA;
    /// a ticket's Folio is the ticket's.
    @Test func aFolioIsTheNumberOnlyUnderAnInvoicesHeading() async throws {
        let headed = ["FACTURA", "Ferretería El Roble", "Folio: FR-0719", "Fecha: 06/04/2026", "Total $1,160.00"]
        let invoice = try #require(try await read(headed, language: "es_MX", kind: .invoice,
                                                  [.supplier: "Ferretería El Roble", .invoiceNumber: "FR-0719"]))
        #expect(invoice.values[.invoiceNumber]?.text == "FR-0719")
        let ticket = ["ABARROTES LUPITA", "Folio: 20417", "Si requiere factura, solicítela en caja", "TOTAL $95.00"]
        let other = try #require(try await read(ticket, language: "es_MX", kind: .invoice,
                                                [.supplier: "ABARROTES LUPITA", .invoiceNumber: "20417"]))
        #expect(other.values[.invoiceNumber] == nil)
        // A member's number stays out even under the heading.
        let member = ["FACTURA", "Ferretería El Roble", "Socio folio: 5520", "Total $1,160.00"]
        let third = try #require(try await read(member, language: "es_MX", kind: .invoice,
                                                [.supplier: "Ferretería El Roble", .invoiceNumber: "5520"]))
        #expect(third.values[.invoiceNumber] == nil)
    }

    /// A statement of account keeps its account number to itself, whatever
    /// the model calls the paper.
    @Test func aStatementsAccountNumberIsNotAnInvoiceNumber() async throws {
        let fixture = try #require(EvaluationFixtures.tillDetails.first(where: { $0.lines[0] == "STATEMENT OF ACCOUNT" }))
        for kind in [DetailKind.invoice, .receipt] {
            let details = try #require(try await read(fixture.lines, language: "en_US", kind: kind, [
                .merchant: "Cedar Ridge Lawn Care", .supplier: "Cedar Ridge Lawn Care", .invoiceNumber: "2207-31", .date: "04/01/2026",
                .total: "90.00",
            ]))
            #expect(details.values[.invoiceNumber] == nil)
            #expect(details.values[.total]?.text.contains("90.00") == true)
        }
    }

    /// Whatever the paper's kind: a date to send goods back by is not when
    /// to pay.
    @Test func aDateToReturnByIsNotTheDueDate() async throws {
        for (line, given, language) in [("Returns due by 05/20/2026 with this invoice", "05/20/2026", "en_US"),
                                        ("Fecha límite de devolución: 20/05/2026", "20/05/2026", "es_ES"),
                                        ("Fecha límite para devoluciones: 20/05/2026", "20/05/2026", "es_ES"),
                                        ("Échange ou remboursement : date limite 20/05/2026", "20/05/2026", "fr_FR"),
                                        ("Retours avant le 20/05/2026", "20/05/2026", "fr_FR")] {
            let details = try #require(try await read(["Oakleaf Hardware", "Invoice #: 48213", "Total 20.51", line], language: language,
                                                      kind: .invoice, [.supplier: "Oakleaf Hardware", .dueDate: given, .total: "20.51"]))
            #expect(details.values[.dueDate] == nil, "\(line)")
        }
        // The date to pay by on the same paper is still shown.
        let details = try #require(try await read(
            ["Oakleaf Hardware", "Invoice #: 48213", "Due date: 04/20/2026", "Total 20.51", "Returns due by 05/20/2026 with this invoice"],
            language: "en_US", kind: .invoice, [.supplier: "Oakleaf Hardware", .dueDate: "04/20/2026"]))
        #expect(details.values[.dueDate]?.text == "04/20/2026")
    }

    /// A date tied to a discount, an early-payment offer or a penalty is
    /// not the day the invoice is due (PM, 2026-12-11; QA (3)'s scripted
    /// case: "2% discount if you pay by 04/20/2026" was shown as the Due
    /// date when the model named it). When that date is all the model
    /// gives, there is no Due date row. Before the date, a word of any of
    /// the three kinds ties it; after the date only an offer does ("Pay by
    /// 04/20/2026 and save 2%"): "due 04/30/2026, a late fee applies after
    /// that" is still the day it is due.
    @Test func aDateTiedToADiscountOrAPenaltyIsNotTheDueDate() async throws {
        let tied: [(language: String, line: String, date: String)] = [
            ("en_US", "2% discount if you pay by 04/20/2026", "04/20/2026"),
            ("en_US", "Discount of 2% for payment by 04/20/2026", "04/20/2026"),
            ("en_US", "Pay by 04/20/2026 and save 2%", "04/20/2026"),
            ("en_US", "Pay by 04/20/2026 for 2% off", "04/20/2026"),
            ("en_US", "2% off if you pay by 04/20/2026", "04/20/2026"),
            ("en_US", "Early payment by 04/20/2026: 2% off", "04/20/2026"),
            ("en_US", "Late fee on any payment after 05/20/2026", "05/20/2026"),
            ("en_US", "Interest on payment after 05/20/2026", "05/20/2026"),
            ("fr", "Remise de 2 % pour tout paiement avant le 20/04/2026", "20/04/2026"),
            ("fr", "Escompte de 2 % pour paiement avant le 20/04/2026", "20/04/2026"),
            ("fr", "À régler avant le 20/04/2026 pour bénéficier de 2 % d’escompte", "20/04/2026"),
            ("fr", "Pénalités de retard pour tout paiement après le 30/04/2026", "30/04/2026"),
            ("es", "Descuento del 2 % por pago antes del 20/04/2026", "20/04/2026"),
            ("es", "Pagar antes del 20/04/2026 para obtener un descuento del 2 %", "20/04/2026"),
            ("es", "Pago anticipado antes del 20/04/2026: 2 % de descuento", "20/04/2026"),
            ("es", "Recargo del 5 % por pago después del 30/04/2026", "30/04/2026"),
            // No word of a due date here: these were the paper's Date.
            ("en_US", "Early booking discount until 04/20/2026", "04/20/2026"),
            ("fr", "Remise fidélité valable jusqu’au 20/04/2026", "20/04/2026"),
        ]
        var shown: [String] = []
        for item in tied {
            let lines = ["Oakleaf Joinery", "Invoice no. NE-30218", "Total $410.00", item.line]
            // As the Due date, and as the paper's date.
            for field in [DetailField.dueDate, .date] {
                let details = try #require(try await read(lines, language: item.language, kind: .invoice,
                                                          [.supplier: "Oakleaf Joinery", field: item.date, .total: "410.00"]), "\(item.line)")
                if details.values[field] != nil { shown.append("\(item.line) as \(field.rawValue)") }
                #expect(details.values[.total] != nil, "the other rows stay")
            }
        }
        print("OFFERS AND PENALTIES | \(tied.count) lines, each as the Due date and as the Date | shown \(shown.count): \(shown)")
        #expect(shown.isEmpty, "\(shown)")
        // The day it is due is still shown: with a penalty named after it on
        // its line, and with an offer on another line.
        let due: [(language: String, lines: [String], date: String)] = [
            ("en_US", ["Payment due by 04/30/2026; a late fee of 1.5% applies after that date"], "04/30/2026"),
            ("fr", ["Échéance : 30/04/2026 (pénalités de retard au-delà)"], "30/04/2026"),
            ("es", ["Vencimiento: 30/04/2026. Recargo por mora del 5 %"], "30/04/2026"),
            ("en_US", ["2% discount if you pay by 04/20/2026", "Due date: 05/20/2026"], "05/20/2026"),
            ("fr", ["Escompte de 2 % pour paiement avant le 20/04/2026", "Date d’échéance : 20/05/2026"], "20/05/2026"),
            ("es", ["Descuento del 2 % por pago antes del 20/04/2026", "Fecha de vencimiento: 20/05/2026"], "20/05/2026"),
        ]
        for item in due {
            let lines = ["Oakleaf Joinery", "Invoice no. NE-30218", "Total $410.00"] + item.lines
            let details = try #require(try await read(lines, language: item.language, kind: .invoice,
                                                      [.supplier: "Oakleaf Joinery", .dueDate: item.date]), "\(item.lines)")
            #expect(details.values[.dueDate]?.text == item.date, "\(item.lines)")
        }
    }

    /// "Please pay by …" and "Pay before …" name the due date; how to pay
    /// does not.
    @Test func payByNamesTheDueDate() async throws {
        for (line, date) in [("Please pay by 04/20/2026", "04/20/2026"), ("Pay before 20 April 2026", "20 April 2026"),
                             ("Please pay by the 20 April 2026", "20 April 2026"), ("PLEASE PAY BY: 04/20/2026", "04/20/2026")] {
            let lines = ["Oakleaf Joinery", "Invoice no. NE-30218", "Date: 04/01/2026", "Total $410.00", line]
            let details = try #require(try await read(lines, language: "en_US", kind: .invoice,
                                                      [.supplier: "Oakleaf Joinery", .date: "04/01/2026", .dueDate: date]), "\(line)")
            #expect(details.values[.dueDate]?.text == date, "\(line)")
            #expect(details.values[.date]?.text == "04/01/2026", "\(line)")
            // And it is never the paper's own date.
            let other = try #require(try await read(lines, language: "en_US", kind: .invoice, [.supplier: "Oakleaf Joinery", .date: date]),
                                     "\(line)")
            #expect(other.values[.date] == nil, "\(line)")
        }
        for line in ["Pay by card on 04/20/2026", "You can pay by cheque dated 04/20/2026", "Paid by card 04/20/2026",
                     "Returns: pay by 04/20/2026 for a refund"] {
            let lines = ["Oakleaf Joinery", "Invoice no. NE-30218", "Total $410.00", line]
            let details = try #require(try await read(lines, language: "en_US", kind: .invoice,
                                                      [.supplier: "Oakleaf Joinery", .dueDate: "04/20/2026"]), "\(line)")
            #expect(details.values[.dueDate] == nil, "\(line)")
        }
        // The statement of account among the fixtures: read as an invoice,
        // its "Please pay by 04/20/2026" is the due date.
        let statement = try #require(EvaluationFixtures.tillDetails.first(where: { $0.lines[0] == "STATEMENT OF ACCOUNT" }))
        let details = try #require(try await read(statement.lines, language: "en_US", kind: .invoice,
                                                  [.supplier: "Cedar Ridge Lawn Care", .dueDate: "04/20/2026"]))
        #expect(details.values[.dueDate]?.text == "04/20/2026")
    }

    /// An account's, a member's, a ticket's or an order's number is not the
    /// invoice's.
    @Test func anotherNumberIsNotTheInvoiceNumber() async throws {
        for (line, given) in [("Account no. 2207-31", "2207-31"), ("N° de compte : 88-104", "88-104"), ("Carte fidélité n° 300418", "300418"),
                              ("Socio Club Ahorro: 77120", "77120"), ("Folio: 5520187", "5520187"), ("Ticket no. 118204", "118204"),
                              ("Order no. 7731", "7731"), ("Customer no. 7731", "7731"), ("No de membre : 5501827", "5501827"),
                              ("Receipt 0091-4471", "0091-4471"), ("Cliente: 0031", "0031")] {
            let details = try #require(try await read(["Oakleaf Joinery", line, "Total $410.00"], language: "en_US", kind: .invoice,
                                                      [.supplier: "Oakleaf Joinery", .invoiceNumber: given]))
            #expect(details.values[.invoiceNumber] == nil, "\(line)")
        }
        // The invoice's own number is, on its line or under its label, and
        // beside a customer's on the same line.
        for lines in [["Invoice no. NE-30218"], ["Customer invoice no. NE-30218"], ["Invoice number", "NE-30218"],
                      ["Factura Folio: NE-30218"], ["Client n° 0042   Facture n° NE-30218"]] {
            let details = try #require(try await read(["Oakleaf Joinery"] + lines + ["Total $410.00"], language: "en_US", kind: .invoice,
                                                      [.supplier: "Oakleaf Joinery", .invoiceNumber: "NE-30218"]))
            #expect(details.values[.invoiceNumber]?.text == "NE-30218", "\(lines)")
        }
    }

    /// Over every fixture: no receipt or card reads as an invoice, whatever
    /// the model says.
    @Test func noReceiptOrCardFixtureLooksLikeAnInvoice() {
        let all = EvaluationFixtures.details + EvaluationFixtures.heldOutDetails + EvaluationFixtures.variantDetails
            + EvaluationFixtures.trapDetails + EvaluationFixtures.dateDetails + EvaluationFixtures.canadaDetails + EvaluationFixtures.refusedDetails
            + EvaluationFixtures.tillDetails + EvaluationFixtures.customerDetails + EvaluationFixtures.headedDetails
        var invoices = 0, seen = 0
        for fixture in all {
            let looks = KeyDetailReader.looksLikeAnInvoice(EvaluationFixtures.document([fixture.lines]).pages)
            if fixture.kind == .invoice {
                invoices += 1
                if looks { seen += 1 } else { print("INVOICE SIGNS | not seen | \(fixture.lines.prefix(3))") }
            } else {
                #expect(!looks, "\(fixture.lines.prefix(2))")
            }
        }
        print("INVOICE SIGNS | \(seen) of \(invoices) invoice fixtures pass the bar")
    }
}

/// A page's amounts are read in the paper's language, not the app's.
@Suite struct PaperLanguageTests {
    static let all = EvaluationFixtures.details + EvaluationFixtures.heldOutDetails + EvaluationFixtures.variantDetails
        + EvaluationFixtures.trapDetails + EvaluationFixtures.dateDetails + EvaluationFixtures.canadaDetails + EvaluationFixtures.refusedDetails
        + EvaluationFixtures.tillDetails + EvaluationFixtures.customerDetails + EvaluationFixtures.plainCustomerDetails

    private func read(_ lines: [String], app: String, kind: DetailKind, _ values: [DetailField: String]) async throws -> KeyDetails? {
        let model = FakeLanguageModel()
        model.onDetails = { _ in ModelDetails(kind: kind, values: values) }
        return try await KeyDetailReader(model: model).read(EvaluationFixtures.document([lines]), language: Locale(identifier: app))
    }

    /// "1.234" is 1234 on a Spanish invoice. Read the English way it is
    /// smaller than "950,00", and the model's "Total materiales" stood as
    /// the Total though a larger total follows it.
    @Test func aWholeAmountIsReadInThePapersLanguage() async throws {
        let lines = ["Muebles Ortega S.L.", "Calle del Carmen 8, Sevilla", "Factura n.º 2026-118", "Fecha: 12 de abril de 2026",
                     "Cliente: Hotel La Giralda", "Total materiales 950,00 €", "Mano de obra 284 €", "Total factura 1.234 €",
                     "Gracias por su confianza. Pago por transferencia bancaria."]
        #expect(PaperLanguage.read(lines.joined(separator: "\n")).top == "es")
        for app in ["en", "en_US", "fr", "es", "es_ES"] {
            let details = try #require(try await read(lines, app: app, kind: .invoice, [.supplier: "Muebles Ortega S.L.", .total: "950,00"]),
                                       "the app in \(app)")
            #expect(details.values[.total] == nil, "the app in \(app): \(details.values[.total]?.text ?? "")")
        }
        // The page's own total is shown when the model gives it.
        let details = try #require(try await read(lines, app: "en", kind: .invoice, [.supplier: "Muebles Ortega S.L.", .total: "1.234"]))
        #expect(details.values[.total]?.text == "1.234 €")
    }

    /// Fourteen lines of German, Italian and Portuguese papers, each given
    /// to the reader as the model gave or could give it. Six were shown as
    /// the wrong row before: an amount before tax as the Total, a date to
    /// pay by as the Date, a customer's or an order's number as the Invoice
    /// number. A label with a word the checks do not know shows no row: an
    /// amount's and a number's on any page, a date's on a paper that seems
    /// to be in another language, which each of these papers does.
    @Test func aLabelWithAWordOfAnotherLanguageShowsNoRow() async throws {
        let traps: [(String, String, DetailField)] = [
            ("Totale imponibile           1.800,00", "1.800,00", .total), ("Total sem IVA   220,00", "220,00", .total),
            ("Zwischensumme (netto)   1.250,00", "1.250,00", .total), ("Total exkl. MwSt   1.250,00", "1.250,00", .total),
            ("Kundennummer: 10482", "10482", .invoiceNumber), ("Bestellnummer 7731", "7731", .invoiceNumber),
            ("N. cliente 0042", "0042", .invoiceNumber), ("Pagamento contante    5,00", "5,00", .total),
            ("Numerário               5,00", "5,00", .total), ("Bar              EUR 10,00", "10,00", .total),
        ]
        for (line, value, field) in traps {
            let details = try await read(["Ditta Esempio", line], app: "en", kind: .invoice, [.supplier: "Ditta Esempio", field: value])
            #expect(details?.values[field] == nil, "\(line): \(details?.values[field]?.text ?? "")")
        }
        // The dates to pay by, each on a whole paper of its language.
        let dates: [(paper: String, line: String, date: String)] = [
            ("Idraulica Rossi di Marco Rossi", "Scadenza: 14/05/2026", "14/05/2026"),
            ("Malerbetrieb Schneider GmbH", "Fällig am 28.04.2026", "28.04.2026"),
            ("Malerbetrieb Schneider GmbH", "Zahlbar bis 28.04.2026 ohne Abzug", "28.04.2026"),
            ("Canalizações Ferreira, Lda", "Data de vencimento: 14-05-2026", "14-05-2026"),
        ]
        for item in dates {
            let fixture = try #require(EvaluationFixtures.otherLanguageDetails.first(where: { $0.lines[0] == item.paper }))
            // The paper's own line of that kind gives way to the trap's.
            let lines = fixture.lines.filter { !$0.contains(item.date) } + [item.line]
            let details = try #require(try await read(lines, app: "en", kind: .invoice, [.supplier: item.paper, .date: item.date]), "\(item.line)")
            #expect(details.seemsToBeInAnotherLanguage, "\(item.paper)")
            #expect(details.values[.date] == nil, "\(item.line): \(details.values[.date]?.text ?? "")")
        }
        // The same words on a foreign paper's own lines, with the model
        // giving the wrong value: the row stays empty.
        let invoice = try #require(EvaluationFixtures.otherLanguageDetails.first(where: { $0.lines[0] == "Idraulica Rossi di Marco Rossi" }))
        let onPaper = try await read(invoice.lines, app: "en", kind: .invoice, [.supplier: "Idraulica Rossi di Marco Rossi", .total: "1.800,00",
                                                                                .date: "14/05/2026"])
        #expect(onPaper?.values[.total] == nil)
        #expect(onPaper?.values[.date] == nil, "the Scadenza is not the paper's date")
    }

    /// A currency's letters before an amount are no label word: the total
    /// under "TOTAL Bs", "Total S/" or "Total US$" is shown. QA (3),
    /// 2026-12-10: for 60 of 79 currencies it was not, the first release
    /// being sold in every country. By kind: a code; a region's own sign; a
    /// foreign sign as our regions write it; a dollar sign with a country's
    /// letters; a short form people write. The rest of the label must still
    /// be made of known words, and the letters are let through only right
    /// before the amount.
    @Test func aCurrencysLettersBeforeAnAmountAreNoLabelWord() async throws {
        let shown: [(language: String, line: String, total: String)] = [
            ("es", "TOTAL Bs 38.00", "38.00"), ("es", "Total S/ 25.00", "25.00"), ("es", "TOTAL RD$ 500.00", "500.00"),
            ("es", "Total a pagar COP 45.000,00", "45.000,00"), ("es", "Total COP $ 45.000,00", "45.000,00"), ("es", "Total Q 120.00", "120.00"),
            ("es", "TOTAL L 120.00", "120.00"), ("es", "Total: Bs. 38.00", "38.00"),
            ("en", "Total US$ 15.00", "15.00"), ("en", "TOTAL CA$ 12.00", "12.00"), ("en", "Total R 250.00", "250.00"),
            ("en", "Total RM 25.00", "25.00"), ("en", "Total Rs. 500.00", "500.00"), ("en", "Amount due NZD 64.20", "64.20"),
            ("en", "Total KSh 1,250.00", "1,250.00"), ("en", "Total JPY 4,500.00", "4,500.00"), ("en", "Total SEK 450.00", "450.00"),
            ("en", "Total AED 450.00", "450.00"), ("en", "Total kr 450.00", "450.00"), ("en", "Total kr. 450.00", "450.00"),
            ("en", "Total zł 450.00", "450.00"), ("en", "Total Kč 450.00", "450.00"), ("en", "Total R$ 450.00", "450.00"),
            ("en", "Total Rp 450.00", "450.00"), ("en", "Total NZ$ 450.00", "450.00"), ("en", "Total HK$ 450.00", "450.00"),
            ("en", "Total NT$ 450.00", "450.00"), ("en", "Total MX$ 450.00", "450.00"), ("en", "Total A$ 450.00", "450.00"),
            ("en", "TOTAL CAD$ 45.00", "45.00"), ("en", "Total AU$ 450.00", "450.00"), ("en", "Total S$ 450.00", "450.00"),
            ("en", "Total RMB 450.00", "450.00"), ("en", "Total Fr. 450.00", "450.00"), ("en", "Total Dhs 450.00", "450.00"),
            ("en", "Total TL 450.00", "450.00"),
            ("fr", "Total TTC MAD 120,00", "120,00"), ("fr", "Total DA 1 200,00", "1 200,00"), ("fr", "Net à payer FCFA 5 000,00", "5 000,00"),
            // Joined to the amount by its sign or a point, where the row
            // was shown before the rule.
            ("en", "Total R$450.00", "450.00"), ("en", "Total US$15.00", "15.00"), ("en", "Total Rs.500.00", "500.00"),
            ("en", "Total kr.450.00", "450.00"), ("es", "Total S/25.00", "25.00"),
        ]
        var lost: [String] = []
        for item in shown {
            let details = try await read(["KIOSCO EL SOL", item.line], app: item.language, kind: .receipt,
                                         [.merchant: "KIOSCO EL SOL", .total: item.total])
            if details?.values[.total]?.text.contains(item.total) != true { lost.append(item.line) }
        }
        print("CURRENCIES | \(shown.count) totals with a currency's letters before the amount | lost \(lost.count): \(lost)")
        #expect(lost.isEmpty, "\(lost)")
        // A tax's amount the same way.
        let taxed = try #require(try await read(["KIOSCO EL SOL", "IVA 13% Bs 4.37", "TOTAL Bs 38.00"], app: "es", kind: .receipt,
                                                [.merchant: "KIOSCO EL SOL", .tax: "4.37", .total: "38.00"]))
        #expect(taxed.values[.tax]?.text.contains("4.37") == true)
        // Still no row: a word of another language is no currency, and a
        // currency's letters anywhere else are no label.
        for line in ["Totale imponibile kr 100,00", "Gesamt Bs 38.00", "Total inkl. Bs 38.00", "Bs total neto 38.00"] {
            let amount = String(line.split(separator: " ").last ?? "")
            let details = try #require(try await read(["KIOSCO EL SOL", line], app: "es", kind: .receipt,
                                                      [.merchant: "KIOSCO EL SOL", .total: amount]), "\(line)")
            #expect(details.values[.total] == nil, "\(line): \(details.values[.total]?.text ?? "")")
        }
        // Cash handed over is still no total, with its currency or without.
        let till = ["FARMACIA SAN MARTÍN", "Ibuprofeno 400   38.00", "TOTAL   Bs 38.00", "Efectivo   Bs 50.00", "Cambio   Bs 12.00"]
        let paid = try #require(try await read(till, app: "es", kind: .receipt, [.merchant: "FARMACIA SAN MARTÍN", .total: "50.00"]))
        #expect(paid.values[.total]?.text.contains("50.00") != true, "\(paid.values[.total]?.text ?? "")")
        let right = try #require(try await read(till, app: "es", kind: .receipt, [.merchant: "FARMACIA SAN MARTÍN", .total: "38.00"]))
        #expect(right.values[.total]?.text.contains("38.00") == true)
        // A due date's label is not touched: a currency has no place in it.
        let dated = try #require(try await read(["KIOSCO EL SOL", "Due kr 04/16/2026", "Total 38.00"], app: "en", kind: .invoice,
                                                [.supplier: "KIOSCO EL SOL", .dueDate: "04/16/2026", .total: "38.00"]))
        #expect(dated.values[.dueDate] == nil)
        #expect(dated.values[.total] != nil)
    }

    /// A count of things is not money. "Total qty 450.00" was shown as the
    /// Total when the model gave it (QA (3)'s scripted probe, 2026-12-10),
    /// though "Total items" was not: "items" and "articles" were among the
    /// words that make an amount no total since 2026-12-07, "qty",
    /// "quantity", "units" and "pieces" were not. Now every word for what a
    /// paper counts is, in the three languages, with its usual short forms.
    @Test func aCountOfThingsIsNoTotal() async throws {
        let counts: [(String, String)] = [
            ("en", "Total qty 450.00"), ("en", "Total quantity 12.00"), ("en", "Total units 12.00"), ("en", "Total pieces 12.00"),
            ("en", "Total pcs 12.00"), ("en", "Total items 12.00"), ("en", "Total articles 12.00"), ("en", "Total qty 3.00"),
            ("fr", "Quantité totale 12,00"), ("fr", "Total qté 12,00"), ("fr", "Total unités 12,00"), ("fr", "Total pièces 12,00"),
            ("fr", "Total articles 12,00"), ("fr", "Total quantités 12,00"),
            ("es", "Cantidad total 12,00"), ("es", "Total cant. 12,00"), ("es", "Total unidades 12,00"), ("es", "Total uds. 12,00"),
            ("es", "Total piezas 12,00"), ("es", "Total pzas 12,00"), ("es", "Total artículos 12,00"), ("es", "Total cantidades 12,00"),
        ]
        var shown: [String] = []
        for (language, line) in counts {
            let amount = String(line.split(separator: " ").last ?? "")
            let details = try #require(try await read(["KIOSCO EL SOL", line], app: language, kind: .receipt,
                                                      [.merchant: "KIOSCO EL SOL", .total: amount]), "\(line)")
            if details.values[.total] != nil { shown.append(line) }
        }
        print("COUNTS | \(counts.count) lines | shown as the Total \(shown.count): \(shown)")
        #expect(shown.isEmpty, "\(shown)")
        // A count not written as money was never a total (the PM's two lines).
        for (line, amount) in [("Total items: 12", "12"), ("Total qty 3", "3")] {
            let details = try #require(try await read(["KIOSCO EL SOL", line], app: "en", kind: .receipt,
                                                      [.merchant: "KIOSCO EL SOL", .total: amount]), "\(line)")
            #expect(details.values[.total] == nil, "\(line): \(details.values[.total]?.text ?? "")")
        }
        // The total on its own line beside a count's is still the total.
        let slip = ["KIOSCO EL SOL", "Qty 3", "Total 45.00"]
        let details = try #require(try await read(slip, app: "en", kind: .receipt, [.merchant: "KIOSCO EL SOL", .total: "45.00"]))
        #expect(details.values[.total]?.text.contains("45.00") == true)
    }

    /// A total that also says how many things it is for is a total: the
    /// count's own figure stands in the label, after the total's word, so
    /// the amount is the money and not the count. QA (3), 2026-12-11: nine
    /// such lines showed no Total, seven of them since 2026-12-07. A count
    /// with no figure of its own still labels the amount as a count, and an
    /// item's row, whose count stands before the total's word, is not the
    /// paper's total.
    @Test func aTotalThatSaysHowManyThingsIsATotal() async throws {
        let totals: [(String, String, String)] = [
            ("en", "Total (3 items) 64.20", "64.20"), ("en", "TOTAL 3 ITEMS 64.20", "64.20"), ("en", "Order total (2 pcs) 64.20", "64.20"),
            ("en", "Total for 2 units 64.20", "64.20"), ("en", "Total items: 3   $64.20", "64.20"),
            ("fr", "Total, 3 articles 64,20", "64,20"), ("fr", "TOTAL 3 ARTICLES 64,20", "64,20"), ("fr", "Total (3 articles) 64,20 €", "64,20"),
            ("es", "Total 2 artículos 64,20", "64,20"), ("es", "Total (2 unidades) 64,20", "64,20"), ("es", "TOTAL 3 PZAS $64.20", "64.20"),
        ]
        var lost: [String] = []
        for (language, line, amount) in totals {
            let details = try await read(["KIOSCO EL SOL", line], app: language, kind: .receipt, [.merchant: "KIOSCO EL SOL", .total: amount])
            if details?.values[.total]?.text.contains(amount) != true { lost.append(line) }
        }
        print("TOTALS WITH A COUNT | \(totals.count) lines | lost \(lost.count): \(lost)")
        #expect(lost.isEmpty, "\(lost)")
        // Still no total: a count with no figure of its own, a count before
        // the total's word, and an item's row.
        for (line, amount) in [("Total items 12.00", "12.00"), ("Total qty 450.00", "450.00"), ("Items total 64.20", "64.20"),
                               ("3 items total 64.20", "64.20"), ("Service charge Qty 2 Total 30.00", "30.00"),
                               ("Qty 2   Unit 15.00   Total 30.00", "30.00")] {
            let details = try #require(try await read(["KIOSCO EL SOL", line], app: "en", kind: .receipt,
                                                      [.merchant: "KIOSCO EL SOL", .total: amount]), "\(line)")
            #expect(details.values[.total] == nil, "\(line): \(details.values[.total]?.text ?? "")")
        }
    }

    /// Local short forms of currencies that the system's lists do not have
    /// (QA (3), 2026-12-10: the dinars, the riyals, the taka, the shekel,
    /// the lev). They are let through only right before the amount: the
    /// same letters anywhere else in a label are a word nobody knows, and
    /// the row is not shown.
    @Test func localShortFormsAreCurrenciesOnlyRightBeforeTheAmount() async throws {
        var lost: [String] = [], through: [String] = []
        for form in ["JD", "KD", "BD", "LD", "QR", "RO", "Tk", "NIS", "din", "лв"] {
            let before = try await read(["KIOSCO EL SOL", "Total \(form) 45.50"], app: "en", kind: .receipt,
                                        [.merchant: "KIOSCO EL SOL", .total: "45.50"])
            if before?.values[.total]?.text.contains("45.50") != true { lost.append(form) }
            for line in ["\(form) total 45.50", "Total \(form) due 45.50"] {
                let elsewhere = try await read(["KIOSCO EL SOL", line], app: "en", kind: .receipt, [.merchant: "KIOSCO EL SOL", .total: "45.50"])
                if elsewhere?.values[.total] != nil { through.append(line) }
            }
        }
        print("LOCAL SHORT FORMS | lost \(lost.count): \(lost) | let through as a label's word \(through.count): \(through)")
        #expect(lost.isEmpty, "\(lost)")
        #expect(through.isEmpty, "\(through)")
    }

    /// Money handed over is not the total (PM, 2026-12-11). A receipt reads
    /// "Total 34.50", "Amount received 50.00", "Change 15.50"; the model
    /// names 50.00 as the total. "Cash 50.00" was never shown: its label has
    /// no word a total is labelled with. "Amount received" has one,
    /// "Amount", and "received" was a known word that did not bar a total,
    /// so the cash handed over stood as the Total.
    @Test func moneyHandedOverIsNoTotal() async throws {
        let handed: [(String, String, String, String)] = [
            ("en", "Total 34.50", "Amount received 50.00", "50.00"), ("en", "Total 34.50", "Amount tendered 50.00", "50.00"),
            ("en", "Total 34.50", "Total received 50.00", "50.00"), ("en", "Total 34.50", "Amount given 50.00", "50.00"),
            ("en", "Total 34.50", "Total cash 50.00", "50.00"), ("en", "Total 34.50", "Cash amount 50.00", "50.00"),
            ("en", "Total 34.50", "Amount handed over 50.00", "50.00"),
            ("fr", "Total 34,50 €", "Montant reçu 50,00 €", "50,00"), ("fr", "Total 34,50 €", "Montant remis 50,00 €", "50,00"),
            ("fr", "Total 34,50 €", "Montant espèces 50,00 €", "50,00"), ("fr", "Total 34,50 €", "Total reçu 50,00 €", "50,00"),
            ("fr", "Total 34,50 €", "Montant donné 50,00 €", "50,00"),
            ("es", "Total 34,50 €", "Importe recibido 50,00 €", "50,00"), ("es", "Total 34,50 €", "Importe entregado 50,00 €", "50,00"),
            ("es", "Total 34,50 €", "Total efectivo 50,00 €", "50,00"), ("es", "Total 34,50 €", "Total recibido 50,00 €", "50,00"),
            ("es", "Total 34,50 €", "Suma entregada 50,00 €", "50,00"),
        ]
        var shown: [String] = []
        for (language, total, line, amount) in handed {
            let page = ["CORNER SHOP", total, line]
            let details = try #require(try await read(page, app: language, kind: .receipt, [.merchant: "CORNER SHOP", .total: amount]), "\(line)")
            if let text = details.values[.total]?.text, text.contains(amount) { shown.append(line) }
        }
        print("MONEY HANDED OVER | \(handed.count) lines | shown as the Total \(shown.count): \(shown)")
        #expect(shown.isEmpty, "\(shown)")
        // The PM's receipt, whole: the cash handed over is never the Total,
        // and the total the model names rightly is.
        let receipt = ["CORNER SHOP", "Milk 2.50", "Bread 32.00", "Total 34.50", "Amount received 50.00", "Change 15.50"]
        let wrong = try #require(try await read(receipt, app: "en", kind: .receipt, [.merchant: "CORNER SHOP", .total: "50.00"]))
        #expect(wrong.values[.total]?.text.contains("50.00") != true, "\(wrong.values[.total]?.text ?? "")")
        let right = try #require(try await read(receipt, app: "en", kind: .receipt, [.merchant: "CORNER SHOP", .total: "34.50"]))
        #expect(right.values[.total]?.text.contains("34.50") == true)
    }

    /// Two closed kinds of words more, after QA (3)'s unseen papers
    /// (2026-12-10): forms of the paying, including and issuing verbs the
    /// lists already had ("Total charged", "Includes GST of", "Emitido
    /// el"), and words for when ("Amount now due").
    @Test func formsOfThePayingVerbsAndTimeWordsKeepTheirRows() async throws {
        let rows: [(String, String, String, DetailField)] = [
            ("en", "Total charged 64.20", "64.20", .total), ("en", "Amount charged: $64.20", "64.20", .total),
            ("en", "Amount now due $588.00", "588.00", .total), ("en", "Total now due 588.00", "588.00", .total),
            ("en", "Total due today $588.00", "588.00", .total), ("en", "Includes GST of 1.91", "1.91", .tax),
            ("en", "of which VAT 1.91", "1.91", .tax), ("en", "Total includes VAT 25.38", "25.38", .total),
            ("fr", "Montant dû ce jour 104,50 €", "104,50", .total), ("fr", "Total à payer aujourd’hui 104,50 €", "104,50", .total),
            ("fr", "Total incluant la TVA 104,50 €", "104,50", .total),
            ("es", "Total cobrado $150.00", "150.00", .total), ("es", "Total a pagar hoy 217,80 €", "217,80", .total),
            ("es", "Importe adeudado 217,80 €", "217,80", .total), ("es", "Incluye IVA de 37,80", "37,80", .tax),
        ]
        var lost: [String] = []
        for (language, line, value, field) in rows {
            let details = try await read(["Oakleaf Joinery", line], app: language, kind: .invoice, [.supplier: "Oakleaf Joinery", field: value])
            if details?.values[field]?.text.contains(value) != true { lost.append(line) }
        }
        print("VERB FORMS AND TIME WORDS | \(rows.count) rows | lost \(lost.count): \(lost)")
        #expect(lost.isEmpty, "\(lost)")
        // What was paid is no total, in whichever form: "pagada" was a
        // known word and not among those, so "Suma pagada" stood as one.
        for (language, line, value) in [("es", "Suma pagada 50,00", "50,00"), ("es", "Importe pagado 50,00", "50,00"),
                                        ("fr", "Montant payé 50,00 €", "50,00"), ("en", "Amount paid 50.00", "50.00")] {
            let details = try #require(try await read(["Oakleaf Joinery", line], app: language, kind: .invoice,
                                                      [.supplier: "Oakleaf Joinery", .total: value]), "\(line)")
            #expect(details.values[.total] == nil, "\(line): \(details.values[.total]?.text ?? "")")
        }
    }

    /// On a paper of ours a date's label is an open class, and it is not
    /// held to known words: what happened that day ("Dropped off",
    /// "Printed", "Entrada"), or what the paper is for ("Date du don"). QA
    /// (3)'s unseen papers lost three right dates to the rule (2026-12-10).
    /// An amount's label is held everywhere: "Montant du don" shows no
    /// Total, which is the accepted cost.
    @Test func onAPaperOfOursADatesLabelIsAnOpenClass() async throws {
        let papers: [(language: String, lines: [String], dates: [(line: String, date: String)])] = [
            ("en", ["HARBOUR DRY CLEANERS", "12 Quay Road, Portsmouth", "", "Shirts x3   9.00", "Total   $9.00", "Thank you for your custom"],
             [("Dropped off 03/27/2026", "03/27/2026"), ("Printed 03/27/2026 14:02", "03/27/2026"), ("Transaction date 03/27/2026", "03/27/2026"),
              ("Sale date: 03/27/2026", "03/27/2026"), ("Served 03/27/2026", "03/27/2026"), ("Checked in 03/27/2026", "03/27/2026")]),
            ("fr", ["ASSOCIATION DES AMIS DU PARC", "12 rue des Lilas, 69003 Lyon", "", "Montant du don   150,00 €", "Merci pour votre soutien"],
             [("Date du don : 2 avril 2026", "2 avril 2026"), ("Imprimé le 02/04/2026", "02/04/2026"),
              ("Date de la visite : 02/04/2026", "02/04/2026")]),
            ("es", ["APARCAMIENTO CENTRO", "Calle Mayor 4, 28013 Madrid", "", "Importe   3,60 €", "Gracias por su visita"],
             [("Entrada 29/03/2026 09:12", "29/03/2026"), ("Emitido el 29/03/2026", "29/03/2026"), ("Salida: 29/03/2026 11:40", "29/03/2026")]),
        ]
        var lost: [String] = []
        for paper in papers {
            for item in paper.dates {
                var lines = paper.lines
                lines[2] = item.line
                let details = try #require(try await read(lines, app: paper.language, kind: .receipt, [.merchant: lines[0], .date: item.date]),
                                           "\(item.line)")
                #expect(!details.seemsToBeInAnotherLanguage, "\(lines[0])")
                if details.values[.date]?.text != item.date { lost.append(item.line) }
            }
        }
        print("DATES ON OUR PAPERS | lost \(lost.count): \(lost)")
        #expect(lost.isEmpty, "\(lost)")
        // A date to pay by is still not the paper's date, and a date to
        // return by still not the Due date.
        let invoice = ["HARBOUR DRY CLEANERS", "12 Quay Road, Portsmouth", "Invoice no. 2209", "Due date: 04/26/2026", "Total   $9.00",
                       "Thank you for your custom"]
        let due = try #require(try await read(invoice, app: "en", kind: .invoice, [.supplier: "HARBOUR DRY CLEANERS", .date: "04/26/2026"]))
        #expect(due.values[.date] == nil)
        // The amount beside it is held to known words on any paper.
        var gift = papers[1].lines
        gift[2] = "Date du don : 2 avril 2026"
        let given = try #require(try await read(gift, app: "fr", kind: .receipt,
                                                [.merchant: gift[0], .date: "2 avril 2026", .total: "150,00"]))
        #expect(given.values[.date]?.text == "2 avril 2026")
        #expect(given.values[.total] == nil, "accepted cost (PM, 2026-12-10): \(given.values[.total]?.text ?? "")")
    }

    /// The hint takes a paper with two English, French or Spanish marker
    /// words for one of ours: here an Italian invoice that also prints
    /// "Thank you" (PM, 2026-12-10: "I would rather know than assume").
    /// Its amounts and its due date are still held to known words. Its Date
    /// is not: the date under "Data:" is shown, which is right, and so is
    /// any other date the model names as the paper's, as before the rule.
    ///
    /// KNOWN LIMIT, asserted so that it cannot change unseen: when the
    /// model gives the date under "Scadenza:" as the paper's date, the Date
    /// row shows the day the invoice is due.
    @Test func aForeignPaperTheHintMissesKeepsItsAmountsHeldButNotItsDate() async throws {
        let body = ["Trattoria Da Gino", "Via Roma 12, 50123 Firenze", "Fattura n. 118", "Data: 14/04/2026", "Scadenza: 14/05/2026",
                    "Coperto 2 x 2,00        4,00", "Totale imponibile      45,00", "IVA 10 %                4,50", "Totale                 49,50 €"]
        let lines = body + ["Grazie - Thank you"]
        #expect(!PaperLanguage.seemsOther(lines.joined(separator: "\n")), "two English marker words: taken for one of ours")
        // The model right about the date.
        let right = try #require(try await read(lines, app: "en", kind: .invoice,
                                                [.supplier: "Trattoria Da Gino", .date: "14/04/2026", .total: "49,50"]))
        #expect(!right.seemsToBeInAnotherLanguage)
        #expect(right.values[.date]?.text == "14/04/2026")
        #expect(right.values[.total]?.text.contains("49,50") == true)
        // The model wrong about the total, the due date and the date.
        let wrong = try #require(try await read(lines, app: "en", kind: .invoice,
                                                [.supplier: "Trattoria Da Gino", .date: "14/05/2026", .dueDate: "14/05/2026", .total: "45,00"]))
        #expect(wrong.values[.total]?.text.contains("45,00") != true, "an amount's label is held on every paper")
        #expect(wrong.values[.dueDate] == nil, "Scadenza is no word known here")
        #expect(wrong.values[.date]?.text == "14/05/2026", "KNOWN LIMIT: the due date is shown as the Date")
        // Without the English words the paper is flagged, and its Date is
        // held to known words like the rest.
        let flagged = body + ["Grazie e arrivederci"]
        #expect(PaperLanguage.seemsOther(flagged.joined(separator: "\n")))
        let held = try #require(try await read(flagged, app: "en", kind: .invoice,
                                               [.supplier: "Trattoria Da Gino", .date: "14/05/2026", .total: "49,50"]))
        #expect(held.seemsToBeInAnotherLanguage)
        #expect(held.values[.date] == nil)
        #expect(held.values[.total]?.text.contains("49,50") == true)
    }

    /// Labels in the three languages keep their rows: the usual words, a
    /// number's abbreviation, a weekday, a place before a date, an item's
    /// amount earlier on the line.
    @Test func aLabelInEnglishFrenchOrSpanishKeepsItsRow() async throws {
        let rows: [(String, String, String, DetailField)] = [
            ("en", "Total $410.00", "410.00", .total), ("en", "Total due   22.13", "22.13", .total),
            ("en", "Amount due   $90.00", "90.00", .total), ("en", "Grand total: 25.38", "25.38", .total),
            ("en", "Roast chicken 17.00   Total 25.38", "25.38", .total), ("en", "Sales tax (8.5%)   1.64", "1.64", .tax),
            ("en", "VAT 20%   128.00", "128.00", .tax), ("en", "Invoice date: 8 April 2026", "8 April 2026", .date),
            ("en", "Date: 04/01/2026", "04/01/2026", .date), ("en", "Due date: 04/20/2026", "04/20/2026", .dueDate),
            ("en", "Payment due by Monday 20 April 2026", "20 April 2026", .dueDate), ("en", "Invoice no. NE-30218", "NE-30218", .invoiceNumber),
            ("en", "Invoice #MS-7781", "MS-7781", .invoiceNumber), ("en", "Ref. 2026/17", "2026/17", .invoiceNumber),
            ("fr", "Total TTC   504,00 €", "504,00", .total), ("fr", "Montant à payer : 977,29 $", "977,29", .total),
            ("fr", "TVA 20 %   84,00", "84,00", .tax), ("fr", "dont TVA   0,44", "0,44", .tax), ("fr", "Date : 07/04/2026", "07/04/2026", .date),
            ("fr", "Lyon, le 12 mars 2026", "12 mars 2026", .date), ("fr", "Date d’échéance : 07/05/2026", "07/05/2026", .dueDate),
            ("fr", "Payable avant le 2 mai 2026", "2 mai 2026", .dueDate), ("fr", "Facture n° ML-2026-044", "ML-2026-044", .invoiceNumber),
            ("es", "Total   363,00 €", "363,00", .total), ("es", "Total a pagar   $2,784.00", "2,784.00", .total),
            ("es", "IVA 21 %   63,00", "63,00", .tax), ("es", "Fecha: 3 de abril de 2026", "3 de abril de 2026", .date),
            ("es", "Madrid, a 12 de marzo de 2026", "12 de marzo de 2026", .date),
            ("es", "Fecha de vencimiento: 3 de mayo de 2026", "3 de mayo de 2026", .dueDate),
            ("es", "Fecha límite de pago: sáb. 7 mar. 26", "7 mar. 26", .dueDate), ("es", "Factura n.º FE-2026-091", "FE-2026-091", .invoiceNumber),
            ("es", "Factura Folio: TR-1187", "TR-1187", .invoiceNumber),
        ]
        for (language, line, value, field) in rows {
            let details = try await read(["Oakleaf Joinery", line], app: language, kind: .invoice, [.supplier: "Oakleaf Joinery", field: value])
            #expect(details?.values[field]?.text.contains(value) == true, "\(line): \(details?.values[field]?.text ?? "nothing")")
        }
    }

    /// The cost on the fixtures in English, French and Spanish: every row of
    /// every paper's own answer is still found.
    @Test func everyFixturesOwnRowsAreStillFound() {
        var rows = 0, lost: [String] = []
        for fixture in Self.all {
            let page = EvaluationFixtures.document([fixture.lines]).pages[0]
            for field in DetailMatching.guardedFields {
                guard let value = fixture.expected[field] else { continue }
                rows += 1
                if DetailMatching.find(value, field: field, on: page, language: Locale(identifier: fixture.language)) == nil {
                    lost.append("\(fixture.language) \(fixture.kind.rawValue) \(field.rawValue) \(value) | \(fixture.lines.prefix(2))")
                }
            }
        }
        for row in lost { print("KNOWN LABELS | lost: \(row)") }
        print("KNOWN LABELS | \(rows) rows of the fixtures' own answers under a label | lost \(lost.count)")
        #expect(lost.isEmpty)
    }

    /// The hint for the screen: each of the eight other-language papers is
    /// said to be in another language, and none of ours is, the short
    /// English receipts the device takes for Indonesian among them.
    @Test func aPaperInAnotherLanguageIsSaidToBe() async throws {
        for fixture in EvaluationFixtures.otherLanguageDetails {
            #expect(PaperLanguage.seemsOther(fixture.lines.joined(separator: "\n")), "\(fixture.lines[0])")
        }
        for fixture in Self.all {
            #expect(!PaperLanguage.seemsOther(fixture.lines.joined(separator: "\n")), "\(fixture.lines.prefix(2))")
        }
        let receipt = try #require(EvaluationFixtures.otherLanguageDetails.first(where: { $0.lines[0] == "BÄCKEREI HOFMANN" }))
        let details = try #require(try await read(receipt.lines, app: "en", kind: .receipt,
                                                  [.merchant: "BÄCKEREI HOFMANN", .date: "16.04.2026", .total: "8,20", .currency: "EUR"]))
        #expect(details.seemsToBeInAnotherLanguage)
        #expect(details.values[.merchant]?.text == "BÄCKEREI HOFMANN")
        #expect(details.values[.date]?.text == "16.04.2026", "a date with no label is the page's own")
        // With no row at all there is still an answer, so the screen can say why.
        let bare = try #require(try await read(receipt.lines, app: "en", kind: .receipt, [.total: "8,20"]))
        #expect(bare.seemsToBeInAnotherLanguage)
        #expect(bare.values.isEmpty)
        // A card is never flagged, and one of our own papers is not.
        let card = ["Dr. Jonas Weber", "Geschäftsführer", "Weber & Söhne Maschinenbau GmbH", "Industriestraße 14, 70565 Stuttgart",
                    "Telefon +49 711 5550 142", "jonas.weber@weber-soehne.example"]
        let onCard = try #require(try await read(card, app: "en", kind: .businessCard,
                                                 [.name: "Jonas Weber", .email: "jonas.weber@weber-soehne.example"]))
        #expect(!onCard.seemsToBeInAnotherLanguage)
        let ours = try #require(try await read(["HARBOUR LIGHT CAFE", "12 Quay Road, Portsmouth", "Flat white   3.80", "TOTAL   £3.80"],
                                               app: "en", kind: .receipt, [.merchant: "HARBOUR LIGHT CAFE", .total: "3.80"]))
        // A receipt of four lines may be taken for another language (the
        // device reads this one as Indonesian): the hint is then wrong and
        // harmless, since no row depends on it.
        #expect(ours.values[.total] != nil && ours.values[.merchant] != nil)
    }

    @Test func theLanguageAPageIsReadIn() {
        func locale(_ top: String?, _ chance: Double, asked: String) -> String {
            PaperLanguage.locale(for: PaperLanguage.Reading(top: top, chance: chance, checkedShare: 0), asked: Locale(identifier: asked)).identifier
        }
        #expect(locale("fr", 0.9, asked: "en") == "fr")
        #expect(locale("es", 0.6, asked: "fr") == "es")
        // The same language: the locale asked for stays, with its region.
        #expect(locale("en", 0.9, asked: "en_US") == "en_US")
        #expect(locale("es", 0.9, asked: "es_MX") == "es_MX")
        // Not sure, cannot tell, or a language the checks are not written
        // for: the language asked for, as before.
        #expect(locale("fr", 0.4, asked: "en") == "en")
        #expect(locale(nil, 0, asked: "en") == "en")
        #expect(locale("de", 0.95, asked: "en") == "en")
    }

    /// Over every fixture in English, French and Spanish: read as its own
    /// language asks, the page is read in that language, so nothing changes
    /// for them; and what the device makes of each is printed.
    @Test func everyFixtureIsReadInItsOwnLanguage() {
        var unsure = 0
        for fixture in Self.all {
            let reading = PaperLanguage.read(fixture.lines.joined(separator: "\n"))
            let asked = Locale(identifier: fixture.language)
            let own = asked.language.languageCode?.identifier
            #expect(PaperLanguage.locale(for: reading, asked: asked).identifier == asked.identifier,
                    "\(fixture.lines.prefix(2)): read as \(reading.top ?? "none") \(reading.chance)")
            if reading.top != own || reading.chance < PaperLanguage.sure {
                unsure += 1
                print("PAPER LANGUAGE | \(fixture.language) \(fixture.kind.rawValue) | top \(reading.top ?? "none") "
                      + "\(String(format: "%.2f", reading.chance)) | en+fr+es \(String(format: "%.2f", reading.checkedShare)) | \(fixture.lines.prefix(2))")
            }
        }
        print("PAPER LANGUAGE | \(Self.all.count) fixtures in en, fr and es | not told as their own language with a chance of 0.5: \(unsure)")
    }
}

/// A name the page puts on a customer's line is never shown as the Merchant
/// or the Supplier; when that is all the model gives, the row is left out.
/// QA (3), 2026-12-10: an invoice headed FACTURA showed its "Receptor:" as
/// the Merchant, as Apple's model gave it. The papers are
/// `EvaluationFixtures.customerDetails`.
@Suite struct CustomerLineTests {
    private func read(_ lines: [String], language: String = "en_US", kind: DetailKind, _ values: [DetailField: String]) async throws -> KeyDetails? {
        let model = FakeLanguageModel()
        model.onDetails = { _ in ModelDetails(kind: kind, values: values) }
        return try await KeyDetailReader(model: model).read(EvaluationFixtures.document([lines]), language: Locale(identifier: language))
    }

    /// The model gives the customer as the shop and as the supplier, and
    /// nothing else for either: no such row.
    @Test func aCustomerIsNeverTheMerchantOrTheSupplier() async throws {
        #expect(EvaluationFixtures.customerDetails.count == 6)
        #expect(Set(EvaluationFixtures.customerDetails.map(\.language)) == ["en", "fr", "es"])
        for fixture in EvaluationFixtures.customerDetails {
            for customer in fixture.notTheSeller {
                for kind in [DetailKind.receipt, .invoice] {
                    var given = fixture.expected.filter { $0.key != .merchant && $0.key != .supplier }
                    given[.merchant] = customer
                    given[.supplier] = customer
                    let details = try #require(try await read(fixture.lines, language: fixture.language, kind: kind, given),
                                               "\(fixture.lines[0]): \(customer)")
                    #expect(details.values[.merchant] == nil, "\(fixture.lines[0]): \(customer) as the merchant")
                    #expect(details.values[.supplier] == nil, "\(fixture.lines[0]): \(customer) as the supplier")
                    #expect(details.values[.total] != nil, "the other rows stay")
                }
            }
        }
    }

    /// As Apple's model answered QA's paper: the customer as the merchant
    /// and the real sender as the supplier. The sender is shown.
    @Test func theSenderIsShownWhenTheModelGivesBoth() async throws {
        for fixture in EvaluationFixtures.customerDetails {
            let sender = try #require(fixture.expected[.merchant] ?? fixture.expected[.supplier])
            for kind in [DetailKind.receipt, .invoice] {
                let details = try #require(try await read(fixture.lines, language: fixture.language, kind: kind,
                                                          [.merchant: fixture.notTheSeller[0], .supplier: sender]))
                let shown = details.values[.merchant] ?? details.values[.supplier]
                #expect(shown?.text == sender, "\(fixture.lines[0])")
            }
        }
    }

    /// Of the model's two names, a Supplier is shown only when the page
    /// settles which is the sender. Apple's model gives the sender as its
    /// merchant on about nine invoices in ten and the customer on the tenth.
    @Test func theSupplierIsShownOnlyWhenThePageSettlesIt() async throws {
        #expect(EvaluationFixtures.plainCustomerDetails.count == 4)
        for fixture in EvaluationFixtures.plainCustomerDetails {
            let sender = try #require(fixture.expected[.supplier]), customer = fixture.notTheSeller[0]
            // "From:" names the sender; the other three papers have nothing
            // that tells the two names apart.
            let settled = fixture.lines.contains("From: \(sender)")
            // Whichever way round the model gives the two names.
            for given in [[DetailField.merchant: sender, .supplier: customer], [.merchant: customer, .supplier: sender]] {
                let details = try await read(fixture.lines, language: fixture.language, kind: .invoice, given.merging([.total: fixture.expected[.total] ?? ""]) { a, _ in a })
                #expect(details?.values[.supplier]?.text == (settled ? sender : nil), "\(sender): \(given)")
                #expect(details?.values[.supplier]?.text != customer, "\(sender): the customer is never shown")
                #expect(details?.values[.total] != nil, "the other rows stay")
            }
            // The same name twice, or one name alone: it is shown.
            for given in [[DetailField.merchant: sender, .supplier: sender], [.supplier: sender], [.merchant: sender]] {
                let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .invoice, given), "\(sender)")
                #expect(details.values[.supplier]?.text == sender, "\(sender): \(given)")
            }
            // A second name that is not on the page settles nothing: the
            // model named two parties, and the one left may be either. Only
            // a sender's line still shows the sender.
            for given in [[DetailField.merchant: "Somebody Else Ltd", .supplier: sender], [.merchant: sender, .supplier: "Somebody Else Ltd"],
                          [.merchant: "Somebody Else Ltd", .supplier: customer]] {
                let details = try await read(fixture.lines, language: fixture.language, kind: .invoice,
                                             given.merging([.total: fixture.expected[.total] ?? ""]) { a, _ in a })
                let named = given.values.contains(sender)
                #expect(details?.values[.supplier]?.text == (settled && named ? sender : nil), "\(sender): \(given)")
                #expect(details?.values[.total] != nil, "the other rows stay")
            }
        }
        // The merchant on a customer's line is ruled out and the model's
        // supplier shown: the two rules together.
        for fixture in EvaluationFixtures.customerDetails where fixture.kind == .invoice {
            let sender = try #require(fixture.expected[.supplier])
            let details = try #require(try await read(fixture.lines, language: fixture.language, kind: .invoice,
                                                      [.merchant: fixture.notTheSeller[0], .supplier: sender]), "\(sender)")
            #expect(details.values[.supplier]?.text == sender, "\(sender)")
        }
        // A receipt's Merchant is the model's merchant first, as before.
        let receipt = try #require(try await read(["BAYSIDE BIKE REPAIR", "Brake cable 14.00", "Total 14.00", "Shimano"], kind: .receipt,
                                                  [.merchant: "BAYSIDE BIKE REPAIR", .supplier: "Shimano"]))
        #expect(receipt.values[.merchant]?.text == "BAYSIDE BIKE REPAIR")
    }

    /// A receipt's Merchant is the shop the model names, and never a name
    /// left over from two: on a Portuguese invoice Apple's model misspelt
    /// the sender, called the paper a receipt, and its other name, the
    /// customer, was shown as the Merchant (2026-12-10).
    @Test func theMerchantIsNeverALeftoverName() async throws {
        let lines = ["Canalizações Ferreira, Lda", "Av. da Liberdade 120, 4000-123 Porto", "Fatura FT 2026/118", "Data: 14-04-2026",
                     "Exmo. Sr. António Marques", "Reparação de fuga de água      220,00", "Total a pagar                  270,60 €"]
        let said: [DetailField: String] = [.merchant: "Canalçãoçãs Ferreira, Lda", .supplier: "Exmo. Sr. António Marques", .total: "270.60"]
        for kind in [DetailKind.receipt, .invoice] {
            let details = try #require(try await read(lines, language: "en", kind: kind, said), "\(kind)")
            #expect(details.values[.merchant] == nil, "called \(kind): \(details.values[.merchant]?.text ?? "")")
            #expect(details.values[.supplier] == nil, "called \(kind): \(details.values[.supplier]?.text ?? "")")
            #expect(details.values[.total] != nil, "the other rows stay")
        }
        // The shop the model names is shown beside any second name the page
        // does not explain: a cashier, a brand, a customer under no label.
        let shop = ["BAYSIDE BIKE REPAIR", "Served by Jordan Lee", "Brake cable 14.00", "Total 14.00"]
        let receipt = try #require(try await read(shop, kind: .receipt, [.merchant: "BAYSIDE BIKE REPAIR", .supplier: "Jordan Lee"]))
        #expect(receipt.values[.merchant]?.text == "BAYSIDE BIKE REPAIR")
        // Never that second name in the shop's place, even when the shop's
        // own name is not on the page.
        let other = try #require(try await read(shop, kind: .receipt, [.merchant: "Bayside Cycles Ltd", .supplier: "Jordan Lee", .total: "14.00"]))
        #expect(other.values[.merchant] == nil)
        // One name alone, under either field, is the shop as before.
        for given in [[DetailField.merchant: "BAYSIDE BIKE REPAIR"], [.supplier: "BAYSIDE BIKE REPAIR"]] {
            let details = try #require(try await read(shop, kind: .receipt, given))
            #expect(details.values[.merchant]?.text == "BAYSIDE BIKE REPAIR", "\(given)")
        }
        // A customer's line settles it: the other name is the shop.
        let settled = ["Sold to: Maya Okafor", "BAYSIDE BIKE REPAIR", "Total 14.00"]
        let details = try #require(try await read(settled, kind: .receipt, [.merchant: "Maya Okafor", .supplier: "BAYSIDE BIKE REPAIR"]))
        #expect(details.values[.merchant]?.text == "BAYSIDE BIKE REPAIR")
    }

    /// The model misspells names. A customer's line that says every word of
    /// one of its two names, or is a letter off a name the page does not
    /// have, names the customer all the same, and the name written above
    /// that line is the sender. Apple's model gave "Marlowe & Finch Ltd" for
    /// "Bill to: Marlow & Finch Ltd", and the right Supplier was dropped
    /// (2026-12-10).
    @Test func aMisspeltCustomerStillSettlesTheSender() async throws {
        let sender = "Kestrel Web Studio"
        let page = ["INVOICE", sender, "Invoice No. KW-2031", "Date: 11 March 2026", "Bill to: Marlow & Finch Ltd",
                    "Website redesign 1,020.30", "Total incl. VAT 1,224.36"]
        // A letter added, two swapped, other words for the same firm.
        for customer in ["Marlowe & Finch Ltd", "Marlow & Fnich Ltd", "Marlow and Finch Limited"] {
            // Whichever field the model puts each under.
            for given in [[DetailField.merchant: sender, .supplier: customer], [.merchant: customer, .supplier: sender]] {
                let details = try #require(try await read(page, kind: .invoice, given.merging([.total: "1,224.36"]) { a, _ in a }), "\(given)")
                #expect(details.values[.supplier]?.text == sender, "\(given)")
                #expect(details.values[.total] != nil, "the other rows stay")
            }
        }
        // In French and Spanish, a person with a title, and the label alone
        // on the line above the name.
        let more: [(lines: [String], language: String, sender: String, customer: String, total: String)] = [
            (["Plomberie Girard", "Facture n° PG-0412", "Client : Mme Sophie Lavoie", "Total TTC 104,50 €"], "fr", "Plomberie Girard",
             "Sophie Lavoye", "104,50"),
            (["Jardinería Los Sauces", "Factura n.º JS-0177", "Cliente: Residencial El Prado", "Total 217,80 €"], "es", "Jardinería Los Sauces",
             "Residencial El Prada", "217,80"),
            (["Harlow Window Cleaning", "Invoice no. HW-2209", "Bill to:", "Larch House Hotel", "Total $60.00"], "en", "Harlow Window Cleaning",
             "Larch House Hotels", "60.00"),
        ]
        for item in more {
            for given in [[DetailField.merchant: item.sender, .supplier: item.customer], [.merchant: item.customer, .supplier: item.sender]] {
                let details = try #require(try await read(item.lines, language: item.language, kind: .invoice,
                                                          given.merging([.total: item.total]) { a, _ in a }), "\(given)")
                #expect(details.values[.supplier]?.text == item.sender, "\(given)")
            }
        }
        // A receipt's Merchant the same way: the shop above the customer's line.
        let receipt = try #require(try await read(["BAYSIDE BIKE REPAIR", "Sold to: Maya Okafor", "Total 14.00"], kind: .receipt,
                                                  [.merchant: "Maya Okafur", .supplier: "BAYSIDE BIKE REPAIR", .total: "14.00"]))
        #expect(receipt.values[.merchant]?.text == "BAYSIDE BIKE REPAIR")
    }

    /// What that rule must not do: each of these shows no Supplier, before
    /// it and after.
    @Test func aNearlyNamedCustomerNeverPutsACustomerForward() async throws {
        let cases: [(why: String, lines: [String], given: [DetailField: String])] = [
            // The rule as first worded ("a name not on the customer's line
            // is not the customer") would show the customer's firm here.
            ("the sender misspelt, the customer's firm under no label and its contact on the customer's line",
             ["INVOICE", "Okafor Design Ltd", "12 Harbour Road, Portsmouth", "Fieldstone Joinery", "Invoice no. FJ-118", "Customer: Maya Okafor",
              "Total £410.00"], [.merchant: "Okafor Design Ltd", .supplier: "Feildstone Joinery", .total: "410.00"]),
            ("the customer's firm under its contact's line: a name under the customer's line is not taken",
             ["INVOICE", "Bill to: Maya Okafor", "Okafor Design Ltd", "12 Harbour Road, Portsmouth", "Total £410.00"],
             [.merchant: "Okafor Design Ltd", .supplier: "Maya Okafur", .total: "410.00"]),
            ("a name the page has as written is no misspelling: Harlow is not Marlow",
             ["Harlow", "Invoice no. 2209", "Larch House", "Bill to: Marlow & Finch Ltd", "Total $60.00"],
             [.merchant: "Harlow", .supplier: "Larch House", .total: "60.00"]),
            ("a second name that is nowhere and near nothing settles nothing",
             ["INVOICE", "Kestrel Web Studio", "Invoice No. KW-2031", "Bill to: Marlow & Finch Ltd", "Total incl. VAT 1,224.36"],
             [.merchant: "Kestrel Web Studio", .supplier: "Somebody Else Ltd", .total: "1,224.36"]),
            ("short words are not guessed at",
             ["Oakleaf Joinery", "Invoice no. 3051", "Bill to: Ana Ruiz", "Total $410.00"],
             [.merchant: "Oakleaf Joinery", .supplier: "Ane Ruis", .total: "410.00"]),
            ("both names nearly on the customer's line",
             ["Oakleaf Joinery", "Invoice no. 3051", "Bill to: Marlow & Finch Ltd, Marlow Estates", "Total $410.00"],
             [.merchant: "Marlowe Estates", .supplier: "Marlowe & Finch", .total: "410.00"]),
        ]
        for item in cases {
            let details = try #require(try await read(item.lines, kind: .invoice, item.given), "\(item.why)")
            #expect(details.values[.supplier] == nil, "\(item.why): \(details.values[.supplier]?.text ?? "")")
            #expect(details.values[.total] != nil, "the other rows stay")
        }
    }

    /// A name on a sender's line is the Supplier, whichever field the model
    /// put it under, in English, French and Spanish. The customer here
    /// stands under words no customer rule knows.
    @Test func aNameOnASendersLineIsTheSupplier() async throws {
        let sender = "Oakleaf Joinery", customer = "Larch House"
        for (label, other) in [("From:", "To:"), ("Supplier:", "Project:"), ("Vendor:", "Site:"), ("Émetteur :", "Pour :"),
                               ("Fournisseur :", "Chantier :"), ("Emisor:", "A nombre de:"), ("Proveedor:", "Obra:")] {
            let lines = ["INVOICE 7718", "\(label) \(sender)", "\(other) \(customer)", "Total $410.00", "Payment terms: 14 days"]
            for given in [[DetailField.merchant: sender, .supplier: customer], [.merchant: customer, .supplier: sender]] {
                let details = try #require(try await read(lines, kind: .invoice, given.merging([.total: "410.00"]) { a, _ in a }), "\(label)")
                #expect(details.values[.supplier]?.text == sender, "\(label) \(given)")
            }
        }
        // A salesperson or a clerk on a seller-like line is not the firm:
        // such a line settles nothing, so two names give no Supplier row.
        for line in ["Vendeur : Paul Martin", "Vendedor: Paul Martin", "Sold by: Paul Martin", "Issued by: Paul Martin", "Seller: Paul Martin"] {
            let lines = ["Oakleaf Joinery", "INVOICE 7718", line, "For: Larch House", "Total $410.00"]
            let details = try #require(try await read(lines, kind: .invoice, [.merchant: sender, .supplier: "Paul Martin", .total: "410.00"]),
                                       "\(line)")
            #expect(details.values[.supplier] == nil, "\(line): \(details.values[.supplier]?.text ?? "")")
        }
        // Money received from someone names the payer, not the sender, and
        // who to pay can be a bank: neither settles it for that name.
        for line in ["Received from: Larch House", "Remit to: Larch House"] {
            let lines = ["INVOICE 7718", "Oakleaf Joinery", line, "Total $410.00"]
            let details = try #require(try await read(lines, kind: .invoice, [.merchant: customer, .supplier: sender, .total: "410.00"]), "\(line)")
            #expect(details.values[.supplier]?.text != customer, "\(line)")
        }
    }

    /// The other-language papers are a measure: their own answers must at
    /// least be on their pages as written.
    @Test func theOtherLanguagePapersCarryTheirAnswers() {
        #expect(EvaluationFixtures.otherLanguageDetails.count == 8)
        #expect(Set(EvaluationFixtures.otherLanguageDetails.map(\.language)) == ["de", "it", "pt", "ja"])
        for fixture in EvaluationFixtures.otherLanguageDetails {
            let page = fixture.lines.joined(separator: "\n")
            for value in Array(fixture.expected.values) + fixture.notTheTotal + fixture.notTheSeller {
                #expect(page.contains(value), "\(fixture.lines[0]): \(value)")
            }
        }
    }

    /// The labels, each on a small page of its own.
    @Test func theLinesThatNameACustomer() async throws {
        let customer = "Larch House"
        let lines = ["Receptor: Larch House", "Destinatario: Larch House", "Comprador: Larch House", "Cliente: Larch House",
                     "Cliente n.º 0042 — Larch House", "Facturar a: Larch House", "Entregar a: Larch House", "Recibí de: Larch House",
                     "Señor(es): Larch House", "Atención: Larch House", "Paciente: Larch House",
                     "Bill to: Larch House", "Bill to Larch House", "Billed to: Mrs Dana Whitfield, Larch House", "Sold to: Larch House",
                     "Ship to: Larch House", "Deliver to: Larch House", "Customer: Larch House", "Customer name: Larch House",
                     "Received from: Larch House", "Attn: Larch House", "Guest: Larch House", "Member: Larch House",
                     "Client : Larch House", "Client : M. Larch House", "Facturé à : Larch House", "Livré à : Larch House",
                     "À l’attention de : Mme Élise Gagnon, Larch House", "Reçu de : Larch House", "Destinataire : Larch House",
                     "Acheteur : Larch House"]
        for line in lines {
            for field in [DetailField.merchant, .supplier] {
                let details = try #require(try await read(["Oakleaf Joinery", line, "Total $410.00"], kind: field == .merchant ? .receipt : .invoice,
                                                          [field: customer, .total: "410.00"]), "\(line)")
                #expect(details.values[.merchant] == nil && details.values[.supplier] == nil, "\(line): \(field)")
            }
        }
        // The label alone on the line above, and the name again elsewhere
        // on the page: still the customer's.
        for page in [["Oakleaf Joinery", "Bill to:", "Larch House", "Total $410.00"],
                     ["Oakleaf Joinery", "Sold to: Larch House", "Total $410.00", "Thank you, Larch House!"],
                     ["Larch House", "Oakleaf Joinery", "Customer: Larch House", "Total $410.00"]] {
            let details = try #require(try await read(page, kind: .receipt, [.merchant: customer, .total: "410.00"]), "\(page)")
            #expect(details.values[.merchant] == nil, "\(page)")
        }
    }

    /// What must not be taken for a customer's line.
    @Test func aSellersOwnLineIsNotACustomers() async throws {
        let shop = "Oakleaf Joinery"
        for page in [["Oakleaf Joinery", "Customer: Larch House", "Total $410.00"],
                     ["CUSTOMER COPY", "Oakleaf Joinery", "Total $410.00"],
                     ["GUEST CHECK", "Oakleaf Joinery", "Total $410.00"],
                     ["Vendedor: Oakleaf Joinery", "Cliente: Larch House", "Total $410.00"],
                     ["Emisor: Oakleaf Joinery", "Receptor: Larch House", "Total $410.00"],
                     ["From: Oakleaf Joinery", "To: Larch House", "Total $410.00"],
                     ["Member of the Guild of Master Craftsmen", "Oakleaf Joinery", "Total $410.00"],
                     ["Oakleaf Joinery", "Total $410.00", "Titular de la cuenta: Oakleaf Joinery", "IBAN ES91 2100 0418 4502 0005 1332"],
                     ["Oakleaf Joinery", "Total $410.00", "Account holder: Oakleaf Joinery"]] {
            for field in [DetailField.merchant, .supplier] {
                let details = try #require(try await read(page, kind: field == .merchant ? .receipt : .invoice, [field: shop, .total: "410.00"]),
                                           "\(page)")
                #expect(details.values[field]?.text == shop, "\(page): \(field)")
            }
        }
        // A card's person and company are read as before.
        let card = try #require(try await read(["Dr. Ana Ruiz", "Member, Royal Institute of Architects", "Ruiz & Hale Studio", "ana@ruizhale.example"],
                                               kind: .businessCard, [.name: "Ana Ruiz", .company: "Ruiz & Hale Studio"]))
        #expect(card.values[.name]?.text == "Ana Ruiz")
        #expect(card.values[.company]?.text == "Ruiz & Hale Studio")
    }

    /// The cost, measured over every fixture: each paper's own merchant or
    /// supplier is still found when the model gives it.
    @Test func noFixtureLosesItsOwnMerchantOrSupplier() async throws {
        let all = EvaluationFixtures.details + EvaluationFixtures.heldOutDetails + EvaluationFixtures.variantDetails
            + EvaluationFixtures.trapDetails + EvaluationFixtures.dateDetails + EvaluationFixtures.canadaDetails + EvaluationFixtures.refusedDetails
            + EvaluationFixtures.tillDetails + EvaluationFixtures.customerDetails + EvaluationFixtures.plainCustomerDetails
            + EvaluationFixtures.headedDetails
        var checked = 0
        for fixture in all {
            for field in [DetailField.merchant, .supplier] {
                guard let name = fixture.expected[field] else { continue }
                checked += 1
                let details = try await read(fixture.lines, language: fixture.language, kind: field == .merchant ? .receipt : .invoice, [field: name])
                let shown = details?.values[.merchant] ?? details?.values[.supplier]
                #expect(shown?.text == name, "\(fixture.lines.prefix(2)): \(name)")
            }
        }
        print("CUSTOMER LINES | \(checked) merchants and suppliers of the fixtures checked")
    }
}
