import Foundation
import Testing
import PaperTackCore
@testable import PaperTackAI

/// What Apple's model is given, and how its answers become the engines'.
/// The model itself cannot run here (Apple Intelligence is off), so this
/// checks the words and the conversions; `AIEvaluationTests` measures the
/// answers once it can.
@Suite struct PromptTests {
    let french = Locale(identifier: "fr_FR")
    let pages = [Passage(label: 2, text: "Invoice NJ-2026-118"), Passage(label: 5, text: "Total due 1,500.00")]

    @Test func passagesAreUnderTheirBracketedNumbers() {
        #expect(Prompts.passages(pages, marker: .page)
                == "The document's text, page by page:\n\n[Page 2]\nInvoice NJ-2026-118\n\n[Page 5]\nTotal due 1,500.00")
        #expect(Prompts.passages([Passage(label: 1, text: "Hello")], marker: .part) == "The recording's transcript, part by part:\n\n[Part 1]\nHello")
    }

    @Test func languagesAreNamedForTheInstructions() {
        #expect(Prompts.languageName(Locale(identifier: "en_US")) == "English")
        #expect(Prompts.languageName(french) == "French")
        #expect(Prompts.languageName(Locale(identifier: "es_ES")) == "Spanish")
    }

    /// Every instruction keeps the model to the text, asks for citations by
    /// the bracketed numbers, keeps figures as written, and names the
    /// answer's language where there is one.
    @Test func everyInstructionKeepsTheModelToTheText() {
        let summary = Prompts.summaryInstructions(SummaryRequest(source: .document, passages: pages, language: french, maximumPoints: 5))
        #expect(summary.contains("Use only the text"))
        #expect(summary.contains("[Page 2]"))
        #expect(summary.contains("at most 5"))
        #expect(summary.contains("exactly as they are written"))
        #expect(summary.contains("Write the points in French"))
        let transcript = Prompts.summaryInstructions(SummaryRequest(source: .transcript, passages: pages, language: french, maximumPoints: 5))
        #expect(transcript.contains("transcript") && transcript.contains("[Part 2]"))

        let answer = Prompts.answerInstructions(AnswerRequest(question: "Quand ?", passages: pages, language: french))
        #expect(answer.contains("using only its text") && answer.contains("Never use outside knowledge"))
        #expect(answer.contains("leave the answer empty"))
        #expect(answer.contains("in French"))
        #expect(Prompts.answerPrompt(AnswerRequest(question: "Quand ?", passages: pages, language: french)).hasSuffix("Question: Quand ?"))

        let name = Prompts.nameInstructions(NameRequest(passages: pages, currentName: "Scan 2", folders: ["Receipts", "Travel"],
                                                        labels: ["red", "blue"], language: french))
        #expect(name.contains("\"Receipts\", \"Travel\""))
        #expect(!name.contains("red"), "no colour label is asked for")
        #expect(name.contains("exact name from that list"))
        #expect(name.contains("what kind of document"))
        #expect(Prompts.nameInstructions(NameRequest(passages: [], currentName: "", folders: [], labels: [], language: french)).contains("Folders: none."))
        #expect(!Prompts.namePrompt(NameRequest(passages: pages, currentName: "Scan 2", folders: [], labels: [], language: french)).contains("Scan 2"),
                "the current name is not given: the model gave it back")

        let details = Prompts.detailInstructions(DetailRequest(passages: pages, language: french))
        #expect(details.contains("exactly as it is written"))
        #expect(details.contains("do not reformat dates"))
        #expect(details.contains("Leave out any detail that is not"))
    }

    @Test func theModelsAnswersBecomeTheEngines() {
        let points = Prompts.points(texts: ["  A first point. ", "", "A second.", "A third."], sources: [[1], [2], [2, 3], [4]], maximum: 2)
        #expect(points == [ModelSummaryPoint(text: "A first point.", labels: [1]), ModelSummaryPoint(text: "A second.", labels: [2, 3])])
        #expect(Prompts.kind("receipt") == .receipt)
        #expect(Prompts.kind("businessCard") == .businessCard)
        #expect(Prompts.kind("Invoice") == .invoice)
        #expect(Prompts.kind("other") == nil)
        #expect(Prompts.values([.total: "7.56", .date: "  ", .phone: nil, .merchant: " Harbour  Light "]) == [.total: "7.56", .merchant: "Harbour Light"])
        #expect(Prompts.optional("  ") == nil)
        #expect(Prompts.optional(" Receipts ") == "Receipts")
    }

    #if canImport(FoundationModels)
    /// The shapes the model fills in carry every detail field the kinds use.
    @Test func theDetailsShapeHasEveryField() {
        guard #available(macOS 26, iOS 26, *) else { return }
        let generated = GeneratedDetails(kind: "receipt", merchant: "HARBOUR LIGHT CAFE", total: "7.56")
        #expect(Set(generated.fields.keys) == Set(DetailKind.allCases.flatMap(\.fields)))
        #expect(Prompts.values(generated.fields) == [.merchant: "HARBOUR LIGHT CAFE", .total: "7.56"])
    }

    /// What each task keeps back from the context on this machine: counted
    /// where the system can count, estimated otherwise. Printed.
    @Test func eachTaskReservesRoomForItsAnswer() async {
        guard #available(macOS 26, iOS 26, *) else { return }
        let model = FoundationLanguageModel()
        for task in AITask.allCases {
            let reserve = await model.reservedTokens(for: task)
            print("AI | reserve for \(task): \(reserve) tokens (answer \(FoundationLanguageModel.responseTokens(for: task)))")
            #expect(reserve > FoundationLanguageModel.responseTokens(for: task))
            #expect(reserve < FoundationLanguageModel.documentedContextSize / 2, "\(task) leaves too little for the text")
        }
    }

    /// The estimate used where the system cannot count (before iOS 26.4 and
    /// macOS 26.4) must never be below the real count, or a request would
    /// overflow: checked against the system's own count of the fixtures in
    /// each language, where it can count. Printed.
    @Test func theEstimateIsNeverBelowTheRealCount() async throws {
        guard #available(macOS 26.4, iOS 26.4, *) else { return }
        let model = FoundationLanguageModel()
        let texts = EvaluationFixtures.letters.map { ($0.language + " letter", $0.pages.flatMap { $0 }.joined(separator: "\n")) }
            + EvaluationFixtures.details.map { ($0.language + " " + $0.kind.rawValue, $0.lines.joined(separator: "\n")) }
        var counted = 0
        for (name, text) in texts {
            let real = await model.tokenCount(text)
            let estimate = FoundationLanguageModel.estimatedTokens(text)
            guard real != estimate else { continue }  // the system did not count: nothing to compare
            counted += 1
            print(String(format: "AI | %@: %d characters, %d tokens counted, %d estimated (%.1f characters a token)",
                         name, text.count, real, estimate, Double(text.count) / Double(real)))
            #expect(estimate >= real, "\(name): estimated \(estimate), counted \(real)")
        }
        print("AI | counted \(counted) of \(texts.count) fixtures")
    }
    #endif
}
