import Foundation
import PaperTackCore
import Testing
@testable import PaperTackAI
@testable import PaperTackUI

/// Summarize and Ask: a recording's summary citing its times, what each
/// engine error says, and where the features are sold.
@Suite @MainActor struct DocumentAssistantTests {
    @Test func aTranscriptsSummaryCitesTheTimesOfItsStretches() async throws {
        let transcript = Transcript(locale: "en_US", lines: [
            TranscriptLine(start: 0, end: 4, text: "The quarterly report is ready."),
            TranscriptLine(start: 5, end: 9, text: "Please review the budget."),
            TranscriptLine(start: 70, end: 74, text: "The launch moves to March."),
            TranscriptLine(start: 75, end: 79, text: "Thanks, see you on Friday."),
        ])
        let model = TranscriptSummaryModel()
        model.summarize(transcript, model: ScriptedLanguageModel())
        await model.finish()
        guard case .done(let summary) = model.state else { Issue.record("no summary: \(model.state)"); return }
        #expect(summary.points.map(\.text) == ["The quarterly report is ready.", "The launch moves to March."])
        #expect(summary.points.map { $0.times.map(\.start) } == [[0], [70]])
    }

    @Test func noModelIsAProblemNotASummary() {
        let model = TranscriptSummaryModel()
        model.summarize(Transcript(locale: "en_US", lines: []), model: nil)
        #expect(model.state == .problem(.failed))
    }

    @Test func eachEngineErrorSaysWhatItMeans() {
        #expect(DocumentAIModel.problem(AIError.noText) == .noText)
        #expect(DocumentAIModel.problem(AIError.unsupportedLanguage) == .unsupportedLanguage)
        #expect(DocumentAIModel.problem(AIError.refused) == .refused)
        #expect(DocumentAIModel.problem(AIError.contextExceeded) == .failed)
        #expect(DocumentAIModel.problem(CocoaError(.fileReadUnknown)) == .failed)
        let messages = [DocumentAIModel.Problem.noText, .unsupportedLanguage, .refused, .failed].map(\.message)
        #expect(Set(messages).count == 4 && !messages.contains(where: \.isEmpty))
    }

    /// Apple Intelligence is off on the Mac these tests run on.
    @Test func summariesAndQuestionsAreSoldOnlyWhereOnDeviceAICanRun() {
        let available = OnDeviceAI.availability().isAvailable
        #expect(ProFeature.summarize.isOffered == available)
        #expect(ProFeature.askDocument.isOffered == available)
    }
}
