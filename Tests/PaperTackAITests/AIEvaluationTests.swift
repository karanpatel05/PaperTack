import Foundation
import Testing
@testable import PaperTackAI

/// The evaluation harness: the engines against Apple's real model, on the
/// synthetic fixtures (`EvaluationFixtures`), with what they get right
/// measured and printed as `EVAL` lines. Opt-in, `PAPERTACK_AI_EVAL=1`: the
/// real model is slow, and on a machine where it cannot run there is nothing
/// to measure.
///
/// Where it cannot run, that is what is recorded ("not run: <reason>") and
/// nothing else: no quality is claimed that was not measured. Each feature's
/// measurements arrive with the slice that builds it.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PAPERTACK_AI_EVAL"] == "1"))
struct AIEvaluationTests {
    @Test func theModelOnThisMachine() async throws {
        let availability = OnDeviceAI.systemAvailability()
        guard case .available = availability, let model = OnDeviceAI.systemModel() else {
            print("EVAL | not run: \(availability)")
            return
        }
        let languages = ["en_US", "fr_FR", "es_ES"].map { "\($0) \(model.supports(Locale(identifier: $0)))" }
        print("EVAL | available | context \(await model.contextSize()) tokens | languages \(languages.joined(separator: ", "))")
        for letter in EvaluationFixtures.letters {
            let text = letter.pages.flatMap { $0 }.joined(separator: "\n")
            print("EVAL | \(letter.language) letter: \(await model.tokenCount(text)) tokens for \(text.count) characters")
        }
    }
}
