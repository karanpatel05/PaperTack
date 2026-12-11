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

    /// iOS 27's own errors (`LanguageModelError`, `SystemLanguageModel.Error`)
    /// too: a refusal is a refusal, missing assets a model not ready, and a
    /// time-out or a rate limit "couldn't finish". Runs where iOS 27 is.
    @Test func iOS27sErrorsAreTheAppsOwnToo() {
        #if canImport(FoundationModels)
        guard #available(macOS 27, iOS 27, *) else { return }
        func mapped(_ error: any Error) -> AIError? { FoundationLanguageModel.aiError(error) as? AIError }
        #expect(mapped(LanguageModelError.contextSizeExceeded(.init(contextSize: 4_096, tokenCount: 5_000, debugDescription: "test"))) == .contextExceeded)
        #expect(mapped(LanguageModelError.guardrailViolation(.init(debugDescription: "test"))) == .refused)
        #expect(mapped(LanguageModelError.refusal(.init(explanation: "test", debugDescription: "test"))) == .refused)
        #expect(mapped(LanguageModelError.unsupportedLanguageOrLocale(.init(languageCode: Locale.LanguageCode("xx"), debugDescription: "test")))
                == .unsupportedLanguage)
        #expect(mapped(SystemLanguageModel.Error.assetsUnavailable(.init(debugDescription: "test"))) == .unavailable(.modelNotReady))
        for failure in [LanguageModelError.timeout(.init(debugDescription: "test")), .rateLimited(.init(resetDate: nil, debugDescription: "test"))] {
            guard case .failed = mapped(failure) else { Issue.record("\(failure) is not \"couldn't finish\""); continue }
        }
        #endif
    }

    /// "Unsupported language" for a language the system lists is a model not
    /// ready (its assets missing on the iOS 26.5 simulator, 2026-12-07);
    /// for one it does not list, it stays what it says.
    @Test func anUnsupportedLanguageTheSystemListsIsADeclinedDocument() {
        #if canImport(FoundationModels)
        guard #available(macOS 26, iOS 26, *) else { return }
        #expect(FoundationLanguageModel.refined(AIError.unsupportedLanguage, languageListed: true) as? AIError == .refused)
        // Refused as "unsupported language": asked once more with the
        // language named, when that changes the prompt.
        #expect(FoundationLanguageModel.triesAgainNamingTheLanguage(after: AIError.unsupportedLanguage, prompt: "a:", retry: "a. In Spanish.", languageListed: true))
        #expect(!FoundationLanguageModel.triesAgainNamingTheLanguage(after: AIError.unsupportedLanguage, prompt: "a", retry: "a", languageListed: true))
        #expect(!FoundationLanguageModel.triesAgainNamingTheLanguage(after: AIError.unsupportedLanguage, prompt: "a:", retry: "b", languageListed: false))
        #expect(!FoundationLanguageModel.triesAgainNamingTheLanguage(after: AIError.refused, prompt: "a:", retry: "b", languageListed: true))
        #expect(FoundationLanguageModel.refined(AIError.unsupportedLanguage, languageListed: false) as? AIError == .unsupportedLanguage)
        #expect(FoundationLanguageModel.refined(AIError.refused, languageListed: true) as? AIError == .refused)
        #endif
    }

    /// A failure is logged by its errors' domains and codes, the underlying
    /// ones too, never their text.
    @Test func aFailureIsLoggedByItsCodes() {
        #if canImport(FoundationModels)
        guard #available(macOS 26, iOS 26, *) else { return }
        let manager = NSError(domain: "ModelManagerServices.ModelManagerError", code: 1026, userInfo: [NSLocalizedDescriptionKey: "a document's words"])
        let guardrail = NSError(domain: "com.apple.SensitiveContentAnalysisML", code: 15, userInfo: [NSMultipleUnderlyingErrorsKey: [manager]])
        let top = NSError(domain: "GenerationError", code: -1, userInfo: [NSUnderlyingErrorKey: guardrail])
        let chain = FoundationLanguageModel.chain(top)
        #expect(chain == "GenerationError -1 < com.apple.SensitiveContentAnalysisML 15 < ModelManagerServices.ModelManagerError 1026")
        #expect(!chain.contains("words"))
        #endif
    }

    /// A context the system reports too small to be true is not believed:
    /// the iOS 27.0 simulator reports 0 at times while its model answers
    /// (2026-12-07).
    @Test func aContextReportedTooSmallIsNotBelieved() {
        #if canImport(FoundationModels)
        guard #available(macOS 26, iOS 26, *) else { return }
        #expect(FoundationLanguageModel.believable(0) == FoundationLanguageModel.documentedContextSize)
        #expect(FoundationLanguageModel.believable(-1) == FoundationLanguageModel.documentedContextSize)
        #expect(FoundationLanguageModel.believable(4_096) == 4_096)
        #expect(FoundationLanguageModel.believable(8_192) == 8_192)
        #endif
    }

    // MARK: - A deadline for every request

    /// A model that never answers, and does not stop when cancelled, is given
    /// up at the deadline as "couldn't finish", and the caller is not kept.
    ///
    /// The clock's limits in these tests are what each claim needs and no
    /// tighter: well under the time the stand-in request itself would take,
    /// which is a minute. With other suites running beside them, a 200 ms
    /// deadline was seen to take 4.9 s (QA (3), 2026-12-11); a limit of two
    /// seconds read that as a failure of the engine, which it was not.
    @Test func aRequestWithNoAnswerIsGivenUpAtItsDeadline() async {
        let start = ContinuousClock.now
        do {
            _ = try await EngineSupport.withDeadline(.milliseconds(200)) { () async -> Int in
                await withCheckedContinuation { continuation in
                    DispatchQueue.global().asyncAfter(deadline: .now() + 60) { continuation.resume() }
                }
                return 1
            }
            Issue.record("answered after its deadline")
        } catch AIError.failed {
        } catch {
            Issue.record("\(error)")
        }
        #expect(ContinuousClock.now - start < .seconds(20), "kept waiting for a request that takes a minute")
    }

    /// A request still making progress is not cut off for being slow; one
    /// that goes quiet is given up at the idle limit; none runs past the
    /// total (2026-12-07: a fixed 120 s cut off a Spanish summary still being
    /// written on the iOS 27.0 simulator under load).
    @Test func aRequestStillWritingIsNotCutOffAndAQuietOneIs() async throws {
        let answer = try await EngineSupport.withWatchdog(idle: .seconds(3), total: .seconds(120)) { alive -> Int in
            for _ in 0..<12 {  // 3.6 s in all, longer than the idle limit, never quiet for more than 0.3 s
                try await Task.sleep(for: .milliseconds(300))
                alive()
            }
            return 7
        }
        #expect(answer == 7)

        var start = ContinuousClock.now
        do {
            _ = try await EngineSupport.withWatchdog(idle: .milliseconds(300), total: .seconds(120)) { alive -> Int in
                alive()
                try await Task.sleep(for: .seconds(60))  // goes quiet
                return 1
            }
            Issue.record("a quiet request was not given up")
        } catch AIError.failed {
        } catch {
            Issue.record("\(error)")
        }
        #expect(ContinuousClock.now - start < .seconds(20), "kept waiting for a request quiet for a minute")

        start = ContinuousClock.now
        do {
            _ = try await EngineSupport.withWatchdog(idle: .seconds(30), total: .milliseconds(600)) { alive -> Int in
                while true {
                    try await Task.sleep(for: .milliseconds(50))
                    alive()
                }
            }
            Issue.record("a request ran past its total")
        } catch AIError.failed {
        } catch {
            Issue.record("\(error)")
        }
        #expect(ContinuousClock.now - start < .seconds(20), "a request that never stops by itself ran on")
    }

    @Test func aRequestInTimeGivesItsAnswerOrItsError() async throws {
        #expect(try await EngineSupport.withDeadline(.seconds(5)) { 7 } == 7)
        await #expect(throws: AIError.refused) {
            try await EngineSupport.withDeadline(.seconds(5)) { () async throws -> Int in throw AIError.refused }
        }
    }

    @Test func cancellingTheCallerStopsTheRequestAtOnce() async {
        let task = Task {
            try await EngineSupport.withDeadline(.seconds(120)) { () async throws -> Int in
                try await Task.sleep(for: .seconds(60))
                return 1
            }
        }
        try? await Task.sleep(for: .milliseconds(100))
        let start = ContinuousClock.now
        task.cancel()
        let result = await task.result
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(ContinuousClock.now - start < .seconds(20), "kept waiting for a request that takes a minute")
    }

    @Test func aCallerCancelledBeforeTheRequestBeginsIsNotKept() async {
        let start = ContinuousClock.now
        let early = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await EngineSupport.withDeadline(.seconds(120)) { () async throws -> Int in
                try await Task.sleep(for: .seconds(60))
                return 1
            }
        }
        await #expect(throws: CancellationError.self) { try await early.value }
        #expect(ContinuousClock.now - start < .seconds(20), "kept waiting for a request that takes a minute")
    }
}
