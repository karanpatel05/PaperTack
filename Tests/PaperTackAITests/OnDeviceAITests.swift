import Foundation
import Testing
#if canImport(FoundationModels)
import FoundationModels
#endif
@testable import PaperTackAI

/// Whether on-device AI can run, as the screens ask it, and the debug option
/// UI tests force it with.
@Suite struct OnDeviceAITests {
    #if canImport(FoundationModels)
    /// Each of the system's answers, as the app's.
    @Test func theSystemsAnswersMapOneForOne() throws {
        guard #available(macOS 26, iOS 26, *) else { return }
        #expect(OnDeviceAI.availability(of: .available) == .available)
        #expect(OnDeviceAI.availability(of: .unavailable(.deviceNotEligible)) == .unavailable(.deviceNotEligible))
        #expect(OnDeviceAI.availability(of: .unavailable(.appleIntelligenceNotEnabled)) == .unavailable(.appleIntelligenceNotEnabled))
        #expect(OnDeviceAI.availability(of: .unavailable(.modelNotReady)) == .unavailable(.modelNotReady))
    }
    #endif

    /// On this machine: whatever the system says, the model is handed out
    /// exactly when it is available. Printed, for the record.
    @Test func theModelIsHandedOutOnlyWhenAvailable() {
        let availability = OnDeviceAI.systemAvailability()
        print("AI | this machine: \(availability)")
        #expect((OnDeviceAI.systemModel() != nil) == systemHasFoundationModels)
        if !availability.isAvailable {
            #expect(OnDeviceAI.availability() != .available || DebugAI.choice() != nil)
        }
    }

    private var systemHasFoundationModels: Bool {
        if #available(macOS 26, iOS 26, *) { true } else { false }
    }

    /// `-PaperTackDebugAI`: each word forces its state; `fake` comes with the
    /// scripted model; an unknown word or none forces nothing.
    @Test func theDebugOptionForcesEachState() throws {
        let suite = "DebugAI-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(DebugAI.choice(in: defaults) == nil)
        defaults.set("maybe", forKey: DebugAI.key)
        #expect(DebugAI.choice(in: defaults) == nil)
        let expected: [String: AIAvailability] = [
            "fake": .available, "available": .available, "notEligible": .unavailable(.deviceNotEligible),
            "aiOff": .unavailable(.appleIntelligenceNotEnabled), "notReady": .unavailable(.modelNotReady),
        ]
        for (word, availability) in expected {
            defaults.set(word, forKey: DebugAI.key)
            let choice = try #require(DebugAI.choice(in: defaults), "\(word)")
            #expect(choice.availability == availability, "\(word)")
            #expect((choice.model() != nil) == (word == "fake" || (word == "available" && systemHasFoundationModels)), "\(word)")
        }
        defaults.set("fake", forKey: DebugAI.key)
        #expect(DebugAI.choice(in: defaults)?.model() is ScriptedLanguageModel)
    }

    /// The cautious count used where the system cannot count: never fewer
    /// tokens than a word each, for text in each language.
    @Test func theEstimateIsCautious() {
        #if canImport(FoundationModels)
        guard #available(macOS 26, iOS 26, *) else { return }
        for text in ["The quarterly report shows steady growth.", "Le chiffre d’affaires a augmenté de onze pour cent.",
                     "Los ingresos del trimestre crecieron un once por ciento."] {
            #expect(FoundationLanguageModel.estimatedTokens(text) >= FakeLanguageModel.tokens(text), "\(text)")
        }
        #endif
    }

    /// Apple's errors arrive as the app's.
    @Test func applesErrorsAreTheAppsOwn() {
        #if canImport(FoundationModels)
        guard #available(macOS 26, iOS 26, *) else { return }
        let context = LanguageModelSession.GenerationError.Context(debugDescription: "test")
        #expect(FoundationLanguageModel.aiError(LanguageModelSession.GenerationError.exceededContextWindowSize(context)) as? AIError == .contextExceeded)
        #expect(FoundationLanguageModel.aiError(LanguageModelSession.GenerationError.guardrailViolation(context)) as? AIError == .refused)
        #expect(FoundationLanguageModel.aiError(LanguageModelSession.GenerationError.unsupportedLanguageOrLocale(context)) as? AIError == .unsupportedLanguage)
        #expect(FoundationLanguageModel.aiError(LanguageModelSession.GenerationError.assetsUnavailable(context)) as? AIError == .unavailable(.modelNotReady))
        #expect(FoundationLanguageModel.aiError(CancellationError()) is CancellationError)
        #endif
    }
}
