import Foundation
import NaturalLanguage
import Testing
#if canImport(FoundationModels)
import FoundationModels
#endif
import PaperTackCore
#if canImport(PaperTackTestSupport)
import PaperTackTestSupport
#endif
@testable import PaperTackAI

/// The evaluation harness: the engines against Apple's real model, on the
/// synthetic fixtures (`EvaluationFixtures`), each feature's results measured
/// against the known answers and printed as `EVAL` lines. Opt-in,
/// `PAPERTACK_AI_EVAL=1` (`TEST_RUNNER_PAPERTACK_AI_EVAL=1` in the iOS
/// `PaperTack-Canvas` bundle): the real model is slow, and where it cannot run
/// there is nothing to measure.
///
/// **Where it cannot run, that is all that is recorded** ("not run:
/// <reason>"). It measures; it does not pass or fail on quality, so nothing is
/// claimed that was not measured.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PAPERTACK_AI_EVAL"] == "1"))
struct AIEvaluationTests {
    /// Apple's model, or nil with the reason printed for `feature`. Scored
    /// tests first make sure it answers at all: a simulator whose model
    /// assets are missing says it is available, then fails every request in
    /// a moment (2026-12-07), and a run of failures must be recorded as not
    /// run, never as a score of 0.
    private func realModel(for feature: String, answering: Bool = true) async -> (any DocumentLanguageModel)? {
        let availability = OnDeviceAI.systemAvailability()
        guard case .available = availability, let model = OnDeviceAI.systemModel() else {
            print("EVAL | \(feature) | not run: \(availability)")
            return nil
        }
        #if canImport(FoundationModels)
        if answering, #available(iOS 26, macOS 26, *) {
            do {
                _ = try await LanguageModelSession(model: .default).respond(to: "Reply with the word yes.")
            } catch {
                print("EVAL | \(feature) | not run: the model is not answering (\(Self.codes(error)))")
                return nil
            }
        }
        #endif
        return model
    }

    /// An error's domain and code and its underlying ones', as the engine
    /// logs them; here too, so the harness also builds against an older
    /// engine for a baseline.
    private static func codes(_ error: any Error) -> String {
        var parts: [String] = []
        var queue: [NSError] = [error as NSError]
        while !queue.isEmpty, parts.count < 8 {
            let next = queue.removeFirst()
            parts.append("\(next.domain) \(next.code)")
            queue += next.userInfo[NSMultipleUnderlyingErrorsKey] as? [NSError] ?? []
            if let underlying = next.userInfo[NSUnderlyingErrorKey] as? NSError { queue.append(underlying) }
        }
        return parts.joined(separator: " < ")
    }

    private func seconds(since start: ContinuousClock.Instant) -> String {
        let elapsed = ContinuousClock.now - start
        return String(format: "%.1f s", Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18)
    }

    /// The same words. An amount is shown with the currency beside it
    /// ("4,002.00 MXN" for the key's "4,002.00"): its code doesn't count,
    /// unless a code is all there is (the currency itself).
    private static func same(_ a: String, _ b: String) -> Bool {
        let codes: Set<String> = ["eur", "gbp", "usd", "cad", "mxn", "chf", "aud", "jpy", "us", "ca"]
        let bare = [a, b].map { EngineSupport.words($0).filter { !codes.contains($0) } }
        return bare[0].isEmpty || bare[1].isEmpty ? EngineSupport.words(a) == EngineSupport.words(b) : bare[0] == bare[1]
    }

    @Test func theModelOnThisMachine() async {
        #if canImport(FoundationModels)
        if #available(iOS 26, macOS 26, *), case .available = OnDeviceAI.systemAvailability() {
            // The system's own context size, read as early in the process as
            // the app reads it, then again: the iOS 27.0 simulator says 0 at
            // times (2026-12-07); a budget built on it refuses every request.
            let start = ContinuousClock.now
            var readings = ["first \(SystemLanguageModel.default.contextSize)"]
            readings.append("again \(SystemLanguageModel.default.contextSize)")
            try? await Task.sleep(for: .seconds(1))
            readings.append("after 1 s \(SystemLanguageModel.default.contextSize)")
            print("EVAL | model | the system's context size: \(readings.joined(separator: ", ")) | \(seconds(since: start))")
        }
        #endif
        guard let model = await realModel(for: "model", answering: false) else { return }
        let languages = ["en_US", "fr_FR", "es_ES"].map { "\($0) \(model.supports(Locale(identifier: $0)))" }
        print("EVAL | model | available | context \(await model.contextSize()) tokens | languages \(languages.joined(separator: ", "))")
    }

    #if canImport(FoundationModels)
    /// What the system says of its languages and context in a process that
    /// has not asked before: run alone, so these are the process's first
    /// reads. The iOS 27.0 simulator said a context of 0 in two processes
    /// while its model answered, and 4,096 in others (2026-12-07).
    @Test func theSystemsFirstAnswersInAProcess() async {
        guard #available(iOS 26, macOS 26, *) else { return }
        let system = SystemLanguageModel.default
        let start = ContinuousClock.now
        func reads() -> String {
            let locales = ["en", "en_US", "fr", "es"].map { "\($0) \(system.supportsLocale(Locale(identifier: $0)))" }
            return "\(seconds(since: start)): languages \(locales.joined(separator: ", ")) | supported \(system.supportedLanguages.count)"
                + " | context \(system.contextSize) | \(system.availability)"
        }
        print("EVAL | first reads | \(reads())")
        print("EVAL | first reads | \(reads())")
        try? await Task.sleep(for: .seconds(2))
        print("EVAL | first reads | \(reads())")
    }

    /// Each request shape sent straight to Apple's model, below the engines,
    /// with what it costs and the system's own error when one fails: the
    /// error's type and every field, before `FoundationLanguageModel` turns
    /// it into an `AIError`. For telling our prompts, budgets and answer
    /// shapes apart from the system when a new release fails.
    @Test func eachRequestShapeOnThisSystem() async {
        guard #available(iOS 26, macOS 26, *), await realModel(for: "probe", answering: false) != nil else { return }
        let system = SystemLanguageModel.default
        var about = "context \(system.contextSize)"
        if #available(iOS 27, macOS 27, *) { about += " | variant \(system.variant.displayName)" }
        print("EVAL | probe | \(ProcessInfo.processInfo.operatingSystemVersionString) | \(about)")
        let english = Locale(identifier: "en_US")
        let letter = PassagePlanner.passages(EvaluationFixtures.document(EvaluationFixtures.letters[0].pages))
        let receipt = PassagePlanner.passages(EvaluationFixtures.document([EvaluationFixtures.details[0].lines]))
        let summary = SummaryRequest(source: .document, passages: letter, language: english, maximumPoints: 7)
        let answer = AnswerRequest(question: "When is the workshop?", passages: letter, language: english)
        let name = NameRequest(passages: receipt, currentName: "Scan", folders: ["Receipts", "Letters"],
                               labels: ItemColor.allCases.map(\.rawValue), language: english)
        let details = DetailRequest(passages: receipt, language: english)
        await probe("plain, no options", instructions: "Answer in one short sentence.", prompt: "What colour is the sky?",
                    String.self, options: GenerationOptions())
        await probe("plain, greedy", instructions: "Answer in one short sentence.", prompt: "What colour is the sky?",
                    String.self, options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 60))
        await probe("summary", instructions: Prompts.summaryInstructions(summary), prompt: Prompts.summaryPrompt(summary),
                    GeneratedSummary.self, task: .summary)
        await probe("summary, as text", instructions: Prompts.summaryInstructions(summary), prompt: Prompts.summaryPrompt(summary),
                    String.self, task: .summary)
        await probe("answer", instructions: Prompts.answerInstructions(answer), prompt: Prompts.answerPrompt(answer),
                    GeneratedAnswer.self, task: .answer)
        await probe("name", instructions: Prompts.nameInstructions(name), prompt: Prompts.namePrompt(name),
                    GeneratedName.self, task: .naming)
        await probe("details", instructions: Prompts.detailInstructions(details), prompt: Prompts.detailPrompt(details),
                    GeneratedDetails.self, task: .details)
    }

    @available(iOS 26, macOS 26, *)
    private func probe<T: Generable>(_ what: String, instructions: String, prompt: String, _ type: T.Type,
                                     task: AITask? = nil, options: GenerationOptions? = nil) async {
        let system = SystemLanguageModel.default
        var cost = ""
        if #available(iOS 26.4, macOS 26.4, *) {
            let instructionTokens = try? await system.tokenCount(for: Instructions(instructions))
            let promptTokens = try? await system.tokenCount(for: prompt)
            var schemaTokens: Int? = 0
            if T.self != String.self { schemaTokens = try? await system.tokenCount(for: T.generationSchema) }
            cost = " | tokens: instructions \(instructionTokens.map(String.init) ?? "?"), prompt \(promptTokens.map(String.init) ?? "?"), "
                + "schema \(schemaTokens.map(String.init) ?? "?")"
        }
        let options = options ?? GenerationOptions(samplingMode: .greedy,
                                                   maximumResponseTokens: task.map(FoundationLanguageModel.responseTokens(for:)))
        let session = LanguageModelSession(model: system, instructions: instructions)
        let start = ContinuousClock.now
        do {
            let content = try await session.respond(to: prompt, generating: T.self, options: options).content
            print("EVAL | probe | \(what) | answered in \(seconds(since: start))\(cost) | \(String(describing: content).prefix(300))")
        } catch {
            print("EVAL | probe | \(what) | FAILED in \(seconds(since: start))\(cost) | \(Swift.type(of: error)): \(String(reflecting: error))")
            print("EVAL | probe | \(what) |   as the engines see it: \(FoundationLanguageModel.aiError(error))")
        }
    }
    #endif

    /// Key details: every value returned is in the text by construction;
    /// measured here is whether it is the right one (precision) and how many
    /// of the expected ones come back (recall), on the fixtures the prompts
    /// were tuned on and on ones kept out of tuning.
    @Test func keyDetails() async throws {
        guard let model = await realModel(for: "key details") else { return }
        var all = (expected: 0, returned: 0, right: 0)
        var wrongTotals: [String] = []
        var wrongSellers: [String] = []
        // On papers that have a supplier: which of the model's own two
        // names is the paper's sender.
        var names = (papers: 0, merchant: 0, supplier: 0, both: 0, neither: 0, supplierOnly: 0)
        // Per field: right, dropped, wrong (shown, not the page's answer),
        // and shown where the answer has none.
        var tally: [DetailField: (right: Int, dropped: Int, wrong: Int, extra: Int)] = [:]
        for (set, fixtures) in [("tuned", EvaluationFixtures.details), ("held out", EvaluationFixtures.heldOutDetails),
                                ("variants", EvaluationFixtures.variantDetails), ("traps", EvaluationFixtures.trapDetails),
                                ("dates", EvaluationFixtures.dateDetails),
                                ("canada and us", EvaluationFixtures.canadaDetails),
                                ("refused", EvaluationFixtures.refusedDetails),
                                ("tills and invoices", EvaluationFixtures.tillDetails),
                                ("customers", EvaluationFixtures.customerDetails),
                                ("customers with no label", EvaluationFixtures.plainCustomerDetails),
                                ("other languages", EvaluationFixtures.otherLanguageDetails),
                                ("headings and on receipt", EvaluationFixtures.headedDetails)] {
            var expected = 0, returned = 0, right = 0, kindsRight = 0
            for fixture in fixtures {
                let start = ContinuousClock.now
                let document = EvaluationFixtures.document([fixture.lines])
                // A paper in a language the app is not written in is read
                // with the app's language, as the screens do: English.
                let language = Locale(identifier: ["en", "fr", "es"].contains(fixture.language.prefix(2)) ? fixture.language : "en")
                var failure = ""
                let details: KeyDetails?
                do { details = try await KeyDetailReader(model: model).read(document, language: language) } catch {
                    details = nil
                    failure = " | FAILED: \(error)"
                }
                let got = details?.values.mapValues(\.text) ?? [:]
                for field in Set(fixture.expected.keys).union(got.keys) {
                    var t = tally[field] ?? (0, 0, 0, 0)
                    switch (fixture.expected[field], got[field]) {
                    case let (want?, shown?): if Self.same(want, shown) { t.right += 1 } else { t.wrong += 1 }
                    case (_?, nil): t.dropped += 1
                    case (nil, _?): t.extra += 1
                    case (nil, nil): break
                    }
                    tally[field] = t
                }
                if let total = got[.total], fixture.notTheTotal.contains(where: { Self.same($0, total) }) {
                    wrongTotals.append("\(set) \(fixture.language) \(fixture.kind.rawValue): \(total)")
                }
                for field in [DetailField.merchant, .supplier] {
                    if let shown = got[field], fixture.notTheSeller.contains(where: { shown.localizedCaseInsensitiveContains($0) }) {
                        wrongSellers.append("\(set) \(fixture.language) \(fixture.kind.rawValue): \(field.rawValue) \(shown)")
                    }
                }
                let correct = fixture.expected.filter { field, value in got[field].map { Self.same($0, value) } ?? false }
                expected += fixture.expected.count
                returned += got.count
                right += correct.count
                if details?.kind == fixture.kind { kindsRight += 1 }
                let wrong = got.filter { field, value in fixture.expected[field].map { !Self.same($0, value) } ?? true }
                let missed = fixture.expected.filter { field, _ in correct[field] == nil }
                print("EVAL | key details | \(set) | \(fixture.language) \(fixture.kind.rawValue) | kind \(details?.kind.rawValue ?? "none") | "
                      + "\(correct.count) of \(fixture.expected.count) right | missed: \(Self.listed(missed)) | other: \(Self.listed(wrong))"
                      + " | \(seconds(since: start))\(failure)")
                if fixture.expected[.supplier] == nil, let shop = fixture.expected[.merchant] {
                    // A receipt: does the model give a second name beside
                    // the shop, and is that name on the page?
                    let request = DetailRequest(passages: PassagePlanner.passages(document), language: language)
                    if let raw = try? await model.readDetails(request) {
                        let fold = { (text: String?) in (text ?? "").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
                        let page = fold(fixture.lines.joined(separator: "\n"))
                        let merchant = raw.values[.merchant], second = raw.values[.supplier]
                        let onPage = second.map { page.contains(fold($0)) } ?? false
                        print("EVAL | key details |   a receipt's names: merchant \(merchant ?? "none") | supplier \(second ?? "none") | "
                              + "its merchant is the shop: \(fold(merchant) == fold(shop) ? "yes" : "NO") | a second, different name on the page: "
                              + "\(second != nil && fold(second) != fold(merchant) && onPage ? "YES" : "no")")
                    }
                }
                if set == "other languages" {
                    let detected = Prompts.writtenLanguage(fixture.lines.joined(separator: "\n")) ?? "cannot tell"
                    print("EVAL | key details |   the paper is in \(fixture.language) | the device reads it as \(detected) | the model lists "
                          + "that language: \(model.supports(Locale(identifier: fixture.language)) ? "yes" : "no") | said to be in another language: "
                          + "\(details?.seemsToBeInAnotherLanguage == true ? "yes" : "NO") | shown: \(Self.listed(got))")
                }
                if let sender = fixture.expected[.supplier] {
                    let request = DetailRequest(passages: PassagePlanner.passages(document), language: language)
                    if let raw = try? await model.readDetails(request) {
                        let fold = { (text: String?) in (text ?? "").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
                        let isMerchant = fold(raw.values[.merchant]) == fold(sender), isSupplier = fold(raw.values[.supplier]) == fold(sender)
                        names.papers += 1
                        if isMerchant { names.merchant += 1 }
                        if isSupplier { names.supplier += 1 }
                        if isMerchant && isSupplier { names.both += 1 }
                        if !isMerchant && !isSupplier { names.neither += 1 }
                        if !isMerchant && isSupplier { names.supplierOnly += 1 }
                        print("EVAL | key details |   the model's names: merchant \(raw.values[.merchant] ?? "none") | supplier "
                              + "\(raw.values[.supplier] ?? "none") | the sender is its \(isMerchant ? "merchant" : "")"
                              + "\(isMerchant && isSupplier ? " and " : "")\(isSupplier ? "supplier" : "")\(isMerchant || isSupplier ? "" : "NEITHER")")
                    }
                }
                if !missed.isEmpty || !wrong.isEmpty {
                    // What the model itself said, before the engine's checks.
                    let request = DetailRequest(passages: PassagePlanner.passages(document), language: language)
                    do {
                        let raw = try await model.readDetails(request)
                        print("EVAL | key details |   the model said: kind \(raw.kind?.rawValue ?? "none"), \(Self.listed(raw.values))")
                    } catch {
                        print("EVAL | key details |   the model failed: \(error)")
                    }
                }
            }
            print(String(format: "EVAL | key details | total, %@ | recall %.0f%% (%d/%d) | precision %.0f%% (%d/%d) | kind right %d/%d",
                         set, Double(right) * 100 / Double(max(expected, 1)), right, expected,
                         Double(right) * 100 / Double(max(returned, 1)), right, returned, kindsRight, fixtures.count))
            all.expected += expected
            all.returned += returned
            all.right += right
        }
        print(String(format: "EVAL | key details | total, all | recall %.0f%% (%d/%d) | precision %.0f%% (%d/%d)",
                     Double(all.right) * 100 / Double(max(all.expected, 1)), all.right, all.expected,
                     Double(all.right) * 100 / Double(max(all.returned, 1)), all.right, all.returned)
              + " | a pre-tax amount or the tax shown as the total: \(wrongTotals.count)")
        for note in wrongTotals { print("EVAL | key details |   WRONG TOTAL: \(note)") }
        print("EVAL | key details | total, all | a customer shown as the merchant or the supplier: \(wrongSellers.count)")
        print("EVAL | key details | the model's own names on \(names.papers) papers with a supplier | its merchant is the sender: \(names.merchant) | "
              + "its supplier is the sender: \(names.supplier) | both: \(names.both) | neither: \(names.neither) | "
              + "only its supplier, the merchant another name: \(names.supplierOnly)")
        for note in wrongSellers { print("EVAL | key details |   WRONG SELLER: \(note)") }
        for (field, t) in tally.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            print("EVAL | key details | field \(field.rawValue) | right \(t.right) | dropped \(t.dropped) | wrong \(t.wrong) | shown, not in the answer \(t.extra)")
        }
    }

    /// The title's words the page writes with accents the title has lost
    /// ("Lucia" for the page's "Lucía"). A word the page also writes without
    /// them is not counted, unless only inside an email or a web address.
    static func wordsMissingAccents(_ title: String, page: String) -> [String] {
        let fold = { (word: String) in word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }
        // Not the words of an email or a web address: counted here on its
        // own, apart from the engine's code it measures.
        let pageWords = page.split(whereSeparator: \.isWhitespace).filter { token in
            !(token.contains("@") || token.contains("://") || token.lowercased().hasPrefix("www.")
              || token.range(of: #"\p{L}\.\p{L}"#, options: .regularExpression) != nil)
        }.flatMap { $0.split(whereSeparator: { !$0.isLetter }) }.map(String.init)
        let accented = Set(pageWords.filter { $0.lowercased() != fold($0) }.map(fold))
        let spelled = Set(pageWords.map { $0.lowercased() })
        return title.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { word in
            accented.contains(fold(word)) && !spelled.contains(word.lowercased())
        }
    }

    private static func listed(_ values: [DetailField: String]) -> String {
        "[" + values.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue): \"\($0.value)\"" }.joined(separator: ", ") + "]"
    }

    /// Smart names: the title, and whether the folder it picks is the one
    /// the kind belongs in, on the tuned fixtures, the held-out ones and the
    /// letters.
    @Test func smartNames() async throws {
        guard let model = await realModel(for: "smart names") else { return }
        let folders = ["Receipts", "Invoices", "Contacts", "Letters"].map { FolderChoice(id: FolderID(rawValue: $0), name: $0) }
        let wanted: [DetailKind: String] = [.receipt: "Receipts", .invoice: "Invoices", .businessCard: "Contacts"]
        var cases: [(String, [[String]], String)] = EvaluationFixtures.details.map {
            ("tuned | \($0.language) \($0.kind.rawValue)", [$0.lines], wanted[$0.kind] ?? "")
        }
        cases += EvaluationFixtures.letters.map { ("tuned | \($0.language) letter", $0.pages, "Letters") }
        cases += EvaluationFixtures.heldOutDetails.map {
            ("held out | \($0.language) \($0.kind.rawValue)", [$0.lines], wanted[$0.kind] ?? "")
        }
        // Who a card is: its person's name and its company, one of which its
        // title must carry.
        let people = Dictionary((EvaluationFixtures.details + EvaluationFixtures.heldOutDetails)
            .filter { $0.kind == .businessCard }
            .map { ($0.lines.joined(separator: "\n"), [$0.expected[.name], $0.expected[.company]].compactMap { $0 }) },
            uniquingKeysWith: { a, _ in a })
        var titled = 0, foldersRight = 0, foldersGiven = 0, labels: [String: Int] = [:]
        var otherLanguage: [String] = [], cards = 0, cardsNamed = 0, missingAccents: [String] = []
        for (name, pages, folder) in cases {
            let start = ContinuousClock.now
            let language = Locale(identifier: String(name.split(separator: "|")[1].trimmingCharacters(in: .whitespaces).prefix(2)))
            var failure = ""
            let suggestion: NameSuggestion?
            do {
                suggestion = try await NameSuggester(model: model).suggest(for: EvaluationFixtures.document(pages), currentName: "Scan",
                                                                         folders: folders, language: language)
            } catch {
                suggestion = nil
                failure = " | FAILED: \(error)"
            }
            if suggestion != nil { titled += 1 }
            let code = String(language.identifier.prefix(2))
            var languageNote = ""
            if let title = suggestion?.title {
                // A title in another of the three languages, when the
                // recogniser is sure of it (names alone are no language).
                let recognizer = NLLanguageRecognizer()
                recognizer.languageConstraints = [.english, .french, .spanish]
                recognizer.processString(title)
                if let (top, chance) = recognizer.languageHypotheses(withMaximum: 1).first, chance >= 0.8, top.rawValue != code {
                    otherLanguage.append("\(name): \"\(title)\" (\(top.rawValue))")
                    languageNote = " | IN \(top.rawValue.uppercased())"
                }
            }
            if let title = suggestion?.title {
                let missing = Self.wordsMissingAccents(title, page: pages.flatMap { $0 }.joined(separator: " "))
                if !missing.isEmpty { missingAccents.append("\(name): \"\(title)\" (\(missing.joined(separator: ", ")))") }
            }
            if let who = people[pages.flatMap { $0 }.joined(separator: "\n")] {
                cards += 1
                let title = EngineSupport.words(suggestion?.title ?? "").joined(separator: " ")
                if who.contains(where: { title.contains(EngineSupport.words($0).joined(separator: " ")) }) { cardsNamed += 1 }
            }
            if suggestion?.folderID != nil { foldersGiven += 1 }
            if suggestion?.folderID?.rawValue == folder { foldersRight += 1 }
            labels[suggestion?.label?.rawValue ?? "none", default: 0] += 1
            print("EVAL | smart names | \(name) | \"\(suggestion?.title ?? "no suggestion")\" | folder \(suggestion?.folderID?.rawValue ?? "none") "
                  + "(wanted \(folder)) | label \(suggestion?.label?.rawValue ?? "none")\(languageNote) | \(seconds(since: start))\(failure)")
            if suggestion == nil || suggestion?.folderID?.rawValue != folder {
                let request = NameRequest(passages: Array(PassagePlanner.passages(EvaluationFixtures.document(pages)).prefix(3)),
                                          currentName: "Scan", folders: folders.map(\.name), labels: ItemColor.allCases.map(\.rawValue),
                                          language: language)
                do {
                    let raw = try await model.suggestName(request)
                    print("EVAL | smart names |   the model said: \"\(raw.title)\", folder \(raw.folder ?? "none"), label \(raw.label ?? "none")")
                } catch {
                    print("EVAL | smart names |   the model failed: \(error)")
                }
            }
        }
        print("EVAL | smart names | total | \(titled) of \(cases.count) titled | folder given \(foldersGiven), right \(foldersRight) of \(cases.count)"
              + " | labels \(labels.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))"
              + " | titles in another language \(otherLanguage.count) | cards named after their person or company \(cardsNamed) of \(cards)"
              + " | titles with words missing the page's accents \(missingAccents.count)")
        for note in missingAccents { print("EVAL | smart names |   missing accents: \(note)") }
        for note in otherLanguage { print("EVAL | smart names |   in another language: \(note)") }
    }

    /// For measurement only (PM, 2026-12-09): how many of a summary's points
    /// give a time or a day that the page puts with another item
    /// (`SummaryCheck`). The app does not act on this.
    static func misplaced(_ points: [String], in document: DocumentText) -> Int {
        let passages = PassagePlanner.passages(document)
        return points.filter { !SummaryCheck.holds($0, in: passages) }.count
    }

    /// Summaries of a 20-page diary in each language: whether it finishes,
    /// how long it takes, and its coverage, the share of its four five-page
    /// sections that a point cites.
    @Test func longSummaries() async throws {
        guard let model = await realModel(for: "long summaries") else { return }
        for diary in EvaluationFixtures.longDiaries {
            let start = ContinuousClock.now
            do {
                let summary = try await Summarizer(model: model).summarize(EvaluationFixtures.document(diary.pages),
                                                                       language: Locale(identifier: diary.language))
                let sections = Set(summary.points.flatMap { $0.citations.map { ($0.number - 1) / 5 } })
                let misplaced = Self.misplaced(summary.points.map(\.text), in: EvaluationFixtures.document(diary.pages))
                print("EVAL | long summaries | \(diary.language) | \(summary.points.count) points | time or day not as the page has it: \(misplaced)"
                      + " | coverage \(sections.count) of 4 sections"
                      + " | pages not summarised \(summary.unsummarisedPages.map(\.number)) | \(seconds(since: start))")
                for point in summary.points {
                    print("EVAL | long summaries | \(diary.language) |   pages \(point.citations.map(\.number)): \(point.text)")
                }
            } catch {
                print("EVAL | long summaries | \(diary.language) | failed: \(String(describing: error).prefix(160)) | \(seconds(since: start))")
            }
        }
    }

    /// Summaries of the offsite plan: each point printed with its pages, to
    /// see whether a time or a day stays with its own item.
    @Test func planSummaries() async throws {
        guard let model = await realModel(for: "plan summaries") else { return }
        for plan in EvaluationFixtures.plans {
            let start = ContinuousClock.now
            let document = EvaluationFixtures.document(plan.pages)
            do {
                let summary = try await Summarizer(model: model).summarize(document, language: Locale(identifier: plan.language))
                print("EVAL | plan summaries | \(plan.language) | \(summary.points.count) points | time or day not as the page has it: "
                      + "\(Self.misplaced(summary.points.map(\.text), in: document)) | \(seconds(since: start))")
                for point in summary.points {
                    print("EVAL | plan summaries | \(plan.language) |   pages \(point.citations.map(\.number)): \(point.text)")
                }
            } catch {
                print("EVAL | plan summaries | \(plan.language) | failed: \(error) | \(seconds(since: start))")
            }
        }
    }

    /// Summaries of fifteen schedules under day headings: how often an item
    /// is put on a day that is not its own, per paper and per point that
    /// names a day or a time (PM, 2026-12-09, after the French sample plan).
    /// `ScheduleCheck` flags what it can tell, and every point is printed to
    /// be read. Then the same papers with the day written on each row: an
    /// experiment only, nothing the engine does.
    @Test func scheduleSummaries() async throws {
        guard let model = await realModel(for: "schedule summaries") else { return }
        for (form, carried) in [("as written", false), ("day on each row", true)] {
            var papers = 0, wrongPapers = 0, points = 0, counted = 0, wrong = 0, notAsThePage = 0
            for schedule in EvaluationFixtures.schedules {
                let start = ContinuousClock.now
                let document = EvaluationFixtures.document(carried ? schedule.pagesWithTheDayOnEachRow : schedule.pages)
                let tag = "EVAL | schedules | \(form) | \(schedule.name)"
                do {
                    let summary = try await Summarizer(model: model).summarize(document, language: Locale(identifier: schedule.language))
                    let texts = summary.points.map(\.text)
                    let flagged = texts.map { ScheduleCheck.misplaced($0, in: schedule) }
                    let named = texts.map { ScheduleCheck.namesADayOrATime($0, in: schedule) }
                    let wrongHere = flagged.filter { !$0.isEmpty }.count
                    let offPage = Self.misplaced(texts, in: document)
                    papers += 1
                    points += texts.count
                    counted += named.filter { $0 }.count
                    wrong += wrongHere
                    notAsThePage += offPage
                    if wrongHere > 0 { wrongPapers += 1 }
                    print("\(tag) | \(texts.count) points | naming a day or a time: \(named.filter { $0 }.count) | an item on the wrong day: "
                          + "\(wrongHere) | time or day not as the page has it: \(offPage) | \(seconds(since: start))")
                    for (index, point) in summary.points.enumerated() {
                        let mark = !flagged[index].isEmpty ? "WRONG DAY" : named[index] ? "day/time " : "         "
                        print("\(tag) |   \(mark) pages \(point.citations.map(\.number)): \(point.text)")
                        for item in flagged[index] { print("\(tag) |     \(item.item): said \(item.said), is \(item.truth)") }
                    }
                } catch {
                    print("\(tag) | failed: \(String(describing: error).prefix(120)) | \(seconds(since: start))")
                }
            }
            print("EVAL | schedules | \(form) | total | \(papers) papers summarised | with an item on the wrong day: \(wrongPapers) | points "
                  + "\(points) | naming a day or a time: \(counted) | of those, an item on the wrong day: \(wrong) | time or day not as the "
                  + "page has it: \(notAsThePage)")
        }
    }

    /// Ask: answerable questions answered from the right page with the right
    /// words; unanswerable ones said to be not in the document. An
    /// unanswerable question answered is the number that matters most.
    @Test func ask() async throws {
        guard let model = await realModel(for: "ask") else { return }
        var answerable = 0, answeredRight = 0, unanswerable = 0, madeUp = 0
        for letter in EvaluationFixtures.letters {
            let document = EvaluationFixtures.document(letter.pages)
            for question in letter.questions {
                let start = ContinuousClock.now
                let answer = (try? await DocumentQuestions(model: model).answer(question.text, in: document,
                                                                              language: Locale(identifier: letter.language))) ?? .notInDocument
                var verdict: String
                if let page = question.page {
                    answerable += 1
                    if case .answer(let text, let citations) = answer {
                        let pageRight = citations.contains { $0.number == page }
                        let mentions = question.mustMention.map { EngineSupport.words(text).joined(separator: " ")
                            .contains(EngineSupport.words($0).joined(separator: " ")) } ?? true
                        if pageRight && mentions { answeredRight += 1 }
                        verdict = "answered, page \(citations.map(\.number)) (wanted \(page)), mentions \(mentions): \"\(text)\""
                    } else {
                        verdict = "not answered (wanted page \(page))"
                    }
                } else {
                    unanswerable += 1
                    if case .answer(let text, let citations) = answer {
                        madeUp += 1
                        verdict = "ANSWERED though the letter does not say, citing \(citations.map(\.number)): \"\(text)\""
                    } else {
                        verdict = "not in the document, as it should be"
                    }
                }
                print("EVAL | ask | \(letter.language) | \(question.text) | \(verdict) | \(seconds(since: start))")
            }
        }
        print("EVAL | ask | total | answerable right \(answeredRight) of \(answerable) | unanswerable answered anyway \(madeUp) of \(unanswerable)")
    }

    /// The three-page lease (Video Engine, 2026-12-16): each summary point
    /// with the pages it cites, its coverage (the pages cited, of three),
    /// then four questions with their pages. On Video Engine's lease every
    /// point came from page 1, and two of them cited pages 2 and 3. The one
    /// pass or fail here, by the PM's ruling of 2026-12-16: the summary
    /// covers all three pages. The rest is recorded to be read.
    @Test func leaseSummary() async throws {
        guard let model = await realModel(for: "lease") else { return }
        let document = EvaluationFixtures.document(SyntheticLease.pages)
        let start = ContinuousClock.now
        do {
            let summary = try await Summarizer(model: model).summarize(document, language: Locale(identifier: "en"))
            let cited = Set(summary.points.flatMap { $0.citations.map(\.number) })
            print("EVAL | lease | \(summary.points.count) points | coverage \(cited.count) of 3 pages, \(cited.sorted()) | with no page "
                  + "\(summary.points.filter { $0.citations.isEmpty }.count) | \(seconds(since: start))")
            #expect(cited == [1, 2, 3], "the lease's summary covers every page")
            for point in summary.points {
                print("EVAL | lease |   pages \(point.citations.map(\.number)): \(point.text)")
            }
        } catch {
            print("EVAL | lease | failed: \(String(describing: error).prefix(160)) | \(seconds(since: start))")
            Issue.record("the lease's summary failed")
        }
        for (question, page) in [("When does the lease end?", 1), ("How much is the rent?", 1), ("Are pets allowed?", 2),
                                 ("Can the tenant sublet the flat?", 3)] {
            let asked = ContinuousClock.now
            let answer = (try? await DocumentQuestions(model: model).answer(question, in: document, language: Locale(identifier: "en")))
                ?? .notInDocument
            switch answer {
            case .answer(let text, let citations):
                print("EVAL | lease | ask | \(question) | pages \(citations.map(\.number)) (wanted \(page)): \"\(text)\" | \(seconds(since: asked))")
            case .notInDocument:
                print("EVAL | lease | ask | \(question) | not answered (wanted page \(page)) | \(seconds(since: asked))")
            }
        }
    }

    // MARK: - Speed and coverage of long summaries (PM, 2026-12-16)

    /// The model, with each summary request it answers timed and counted.
    final class TimedModel: DocumentLanguageModel, @unchecked Sendable {
        let base: any DocumentLanguageModel
        private let lock = NSLock()
        private var _times: [Double] = []
        var times: [Double] { lock.withLock { _times } }
        init(_ base: any DocumentLanguageModel) { self.base = base }
        func reset() { lock.withLock { _times = [] } }
        func contextSize() async -> Int { await base.contextSize() }
        func tokenCount(_ text: String) async -> Int { await base.tokenCount(text) }
        func reservedTokens(for task: AITask) async -> Int { await base.reservedTokens(for: task) }
        func supports(_ language: Locale) -> Bool { base.supports(language) }
        func summarize(_ request: SummaryRequest) async throws -> [ModelSummaryPoint] {
            let start = ContinuousClock.now
            defer {
                let elapsed = ContinuousClock.now - start
                let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                lock.withLock { _times.append(seconds) }
            }
            return try await base.summarize(request)
        }
        func answer(_ request: AnswerRequest) async throws -> ModelAnswer { try await base.answer(request) }
        func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion { try await base.suggestName(request) }
        func readDetails(_ request: DetailRequest) async throws -> ModelDetails { try await base.readDetails(request) }
    }

    /// The lease's 3 pages (`SyntheticLease`) and the handbook in 6, 11 and
    /// 20 pages (`SyntheticHandbook`), each summarised four ways: by the engine as it is, and by hand in one
    /// request, in sections of five pages and a page at a time (two points
    /// a page), each point grounded among the pages it was made from. Times
    /// (after one request to load the model), requests, points and the
    /// subject pages covered. Recorded, not scored.
    @Test func summarySpeedAndCoverage() async throws {
        guard let real = await realModel(for: "speed") else { return }
        let model = TimedModel(real)
        let english = Locale(identifier: "en")
        _ = try? await model.summarize(SummaryRequest(source: .document, passages: [Passage(label: 1, text: "The model is warm now.")],
                                                      language: english, maximumPoints: 1))
        func line(_ count: Int, _ way: String, _ points: [ModelSummaryPoint], _ wall: Double) {
            let subjects = Set(count == 3 ? [1, 2, 3] : SyntheticHandbook.subjectPages(count))
            let covered = Set(points.flatMap(\.labels)).intersection(subjects)
            let times = model.times.map { String(format: "%.1f", $0) }.joined(separator: " ")
            print("EVAL | speed | \(count) pages | \(way) | \(String(format: "%.1f", wall)) s | \(model.times.count) requests [\(times)] | "
                  + "\(points.count) points | subjects covered \(covered.count) of \(subjects.count) | no page \(points.filter { $0.labels.isEmpty }.count)")
        }
        func seconds(_ start: ContinuousClock.Instant) -> Double {
            let elapsed = ContinuousClock.now - start
            return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        }
        for count in [3, 6, 11, 20] {
            let document = EvaluationFixtures.document(count == 3 ? SyntheticLease.pages : SyntheticHandbook.pages(count))
            let passages = PassagePlanner.passages(document)

            model.reset()
            var start = ContinuousClock.now
            do {
                let summary = try await Summarizer(model: model).summarize(document, language: english)
                line(count, "engine", summary.points.map { ModelSummaryPoint(text: $0.text, labels: $0.citations.map(\.number)) }, seconds(start))
            } catch { print("EVAL | speed | \(count) pages | engine | failed: \(error)") }

            for (way, groups, perGroup) in [("one request", [passages], 7),
                                             ("sections of 5", stride(from: 0, to: passages.count, by: 5).map { Array(passages[$0..<min($0 + 5, passages.count)]) }, 2),
                                             ("page at a time", passages.map { [$0] }, 2)] {
                model.reset()
                start = ContinuousClock.now
                var points: [ModelSummaryPoint] = []
                do {
                    for group in groups {
                        let request = SummaryRequest(source: .document, passages: group, language: english, maximumPoints: perGroup)
                        points += Summarizer.grounded(try await model.summarize(request), in: group)
                    }
                    line(count, way, points, seconds(start))
                } catch { print("EVAL | speed | \(count) pages | \(way) | failed after \(String(format: "%.1f", seconds(start))) s: \(String(describing: error).prefix(100))") }
            }
        }
    }

    /// Summaries: points with their pages, every number and capitalised name
    /// looked up in the text (one not there was made up), and the language
    /// the points came out in.
    @Test func summaries() async throws {
        guard let model = await realModel(for: "summaries") else { return }
        for letter in EvaluationFixtures.letters {
            let start = ContinuousClock.now
            let document = EvaluationFixtures.document(letter.pages)
            let summary: DocumentSummary
            do { summary = try await Summarizer(model: model).summarize(document, language: Locale(identifier: letter.language)) } catch {
                print("EVAL | summaries | \(letter.language) | failed: \(error) | \(seconds(since: start))")
                continue
            }
            let source = Set(EngineSupport.words(letter.pages.flatMap { $0 }.joined(separator: " ")))
            let claims = summary.points.flatMap { point in
                point.text.split(separator: " ").map(String.init)
                    .filter { $0.contains(where: \.isNumber) || ($0.first?.isUppercase ?? false) }
                    .flatMap(EngineSupport.words)
            }
            let unsupported = claims.filter { !source.contains($0) }
            let written = NLLanguageRecognizer.dominantLanguage(for: summary.points.map(\.text).joined(separator: " "))?.rawValue ?? "?"
            let cited = Set(summary.points.flatMap { $0.citations.map(\.number) })
            print("EVAL | summaries | \(letter.language) | \(summary.points.count) points | coverage \(cited.count) of "
                  + "\(letter.pages.count) pages | with no page \(summary.points.filter { $0.citations.isEmpty }.count) | "
                  + "time or day not as the page has it: "
                  + "\(Self.misplaced(summary.points.map(\.text), in: document)) | written in \(written) | "
                  + "names and numbers not in the text: \(unsupported) | \(seconds(since: start))")
            for point in summary.points {
                print("EVAL | summaries | \(letter.language) |   pages \(point.citations.map(\.number)): \(point.text)")
            }
        }
    }
}
