import Foundation
import Testing
import PaperTackCore
@testable import PaperTackAI

/// Fitting a document into the model's context: in parts, each within the
/// budget, each piece keeping its page's number.
@Suite struct PassagePlannerTests {
    private func words(_ count: Int, _ word: String = "word") -> String {
        Array(repeating: word, count: count).joined(separator: " ")
    }

    /// The room for passages is the context less what the task reserves; a
    /// model with no room to speak of is refused rather than asked.
    @Test func theBudgetIsTheContextLessTheTasksReserve() async throws {
        let model = FakeLanguageModel()
        let planner = PassagePlanner(model: model)
        #expect(try await planner.budget(for: .summary) == 4_096 - 1_100)
        model.context = 1_000
        await #expect(throws: AIError.contextExceeded) { try await planner.budget(for: .summary) }
    }

    /// Pages go together while they fit, in order; every group is within the
    /// budget, and every page is there exactly once.
    @Test func pagesArePackedInOrderWithinTheBudget() async throws {
        let model = FakeLanguageModel()
        let planner = PassagePlanner(model: model)
        let passages = (1...10).map { Passage(label: $0, text: words(90)) }
        let groups = await planner.groups(passages, budget: 300)
        #expect(groups.flatMap { $0.map(\.label) } == Array(1...10))
        for group in groups {
            let cost = group.reduce(0) { $0 + FakeLanguageModel.tokens($1.text) + PassagePlanner.tokensPerPassage }
            #expect(cost <= 300, "a group of \(cost) tokens")
        }
        #expect(groups.count == 4, "\(groups.map { $0.map(\.label) })")
    }

    /// A page longer than a whole request is cut at its line breaks into
    /// pieces that each fit, all with the page's number, nothing lost.
    @Test func aLongPageIsCutAtItsLinesKeepingItsNumber() async throws {
        let model = FakeLanguageModel()
        let planner = PassagePlanner(model: model)
        let lines = (1...30).map { "Line \($0) " + words(18) }
        let page = Passage(label: 7, text: lines.joined(separator: "\n"))
        let groups = await planner.groups([page], budget: 150)
        let pieces = groups.flatMap { $0 }
        #expect(pieces.count > 1)
        #expect(pieces.allSatisfy { $0.label == 7 })
        #expect(pieces.allSatisfy { FakeLanguageModel.tokens($0.text) + PassagePlanner.tokensPerPassage <= 150 })
        #expect(pieces.map(\.text).joined(separator: "\n") == page.text)
    }

    /// A single line longer than a request is cut at its spaces.
    @Test func aLongLineIsCutAtItsSpaces() async throws {
        let model = FakeLanguageModel()
        let planner = PassagePlanner(model: model)
        let line = (1...400).map { "w\($0)" }.joined(separator: " ")
        let pieces = await planner.groups([Passage(label: 2, text: "Heading\n" + line)], budget: 120).flatMap { $0 }
        #expect(pieces.allSatisfy { FakeLanguageModel.tokens($0.text) + PassagePlanner.tokensPerPassage <= 120 })
        #expect(pieces.allSatisfy { $0.label == 2 })
        #expect(FakeLanguageModel.tokens(pieces.map(\.text).joined(separator: " ")) == 401)
    }

    /// Pages with no words make no passages; the rest keep their numbers.
    @Test func emptyPagesMakeNoPassages() {
        let text = DocumentText(pages: [
            DocumentText.Page(pageID: PageID(rawValue: "a"), number: 1, layout: .init(lines: [line("First page")])),
            DocumentText.Page(pageID: PageID(rawValue: "b"), number: 2, layout: .empty),
            DocumentText.Page(pageID: PageID(rawValue: "c"), number: 3, layout: .init(lines: [line("Third page")])),
        ])
        #expect(PassagePlanner.passages(text) == [Passage(label: 1, text: "First page"), Passage(label: 3, text: "Third page")])
        #expect(!text.isEmpty)
        #expect(DocumentText(pages: [DocumentText.Page(pageID: PageID(rawValue: "b"), number: 1, layout: .empty)]).isEmpty)
    }

    private func line(_ text: String) -> PageTextLayout.Line {
        PageTextLayout.Line(fragments: [.init(text: text, box: .exact(x: 0.1, y: 0.1, width: 0.5, height: 0.03))], origin: .embedded)
    }
}
