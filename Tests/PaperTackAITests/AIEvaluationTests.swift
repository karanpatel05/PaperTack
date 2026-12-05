import Foundation
import NaturalLanguage
import Testing
import PaperTackCore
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
    /// Apple's model, or nil with the reason printed for `feature`.
    private func realModel(for feature: String) -> (any DocumentLanguageModel)? {
        let availability = OnDeviceAI.systemAvailability()
        guard case .available = availability, let model = OnDeviceAI.systemModel() else {
            print("EVAL | \(feature) | not run: \(availability)")
            return nil
        }
        return model
    }

    private func seconds(since start: ContinuousClock.Instant) -> String {
        let elapsed = ContinuousClock.now - start
        return String(format: "%.1f s", Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18)
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        EngineSupport.words(a) == EngineSupport.words(b)
    }

    @Test func theModelOnThisMachine() async {
        guard let model = realModel(for: "model") else { return }
        let languages = ["en_US", "fr_FR", "es_ES"].map { "\($0) \(model.supports(Locale(identifier: $0)))" }
        print("EVAL | model | available | context \(await model.contextSize()) tokens | languages \(languages.joined(separator: ", "))")
    }

    /// Key details: every value returned is in the text by construction;
    /// measured here is whether it is the right one (precision) and how many
    /// of the expected ones come back (recall).
    @Test func keyDetails() async throws {
        guard let model = realModel(for: "key details") else { return }
        var expected = 0, returned = 0, right = 0, kindsRight = 0
        for fixture in EvaluationFixtures.details {
            let start = ContinuousClock.now
            let document = EvaluationFixtures.document([fixture.lines])
            let details = try? await KeyDetailReader(model: model).read(document, language: Locale(identifier: fixture.language))
            let got = details?.values.mapValues(\.text) ?? [:]
            let correct = fixture.expected.filter { field, value in got[field].map { Self.same($0, value) } ?? false }
            expected += fixture.expected.count
            returned += got.count
            right += correct.count
            if details?.kind == fixture.kind { kindsRight += 1 }
            let wrong = got.filter { field, value in fixture.expected[field].map { !Self.same($0, value) } ?? true }
            print("EVAL | key details | \(fixture.language) \(fixture.kind.rawValue) | kind \(details?.kind.rawValue ?? "none") | "
                  + "\(correct.count) of \(fixture.expected.count) right | other: \(wrong) | \(seconds(since: start))")
            if details == nil || correct.count < fixture.expected.count {
                // What the model itself said, before the engine's checks.
                let request = DetailRequest(passages: PassagePlanner.passages(document), language: Locale(identifier: fixture.language))
                do {
                    let raw = try await model.readDetails(request)
                    print("EVAL | key details |   the model said: kind \(raw.kind?.rawValue ?? "none"), \(raw.values)")
                } catch {
                    print("EVAL | key details |   the model failed: \(error)")
                }
            }
        }
        print(String(format: "EVAL | key details | total | recall %.0f%% (%d/%d) | precision %.0f%% (%d/%d) | kind right %d/%d",
                     Double(right) * 100 / Double(max(expected, 1)), right, expected,
                     Double(right) * 100 / Double(max(returned, 1)), right, returned, kindsRight, EvaluationFixtures.details.count))
    }

    /// Smart names: the title, and whether the folder it picks is the one
    /// the kind belongs in.
    @Test func smartNames() async throws {
        guard let model = realModel(for: "smart names") else { return }
        let folders = ["Receipts", "Invoices", "Contacts", "Letters"].map { FolderChoice(id: FolderID(rawValue: $0), name: $0) }
        let wanted: [DetailKind: String] = [.receipt: "Receipts", .invoice: "Invoices", .businessCard: "Contacts"]
        var cases: [(String, [[String]], String)] = EvaluationFixtures.details.map {
            ("\($0.language) \($0.kind.rawValue)", [$0.lines], wanted[$0.kind] ?? "")
        }
        cases += EvaluationFixtures.letters.map { ("\($0.language) letter", $0.pages, "Letters") }
        var titled = 0, foldersRight = 0
        for (name, pages, folder) in cases {
            let start = ContinuousClock.now
            let language = Locale(identifier: String(name.prefix(2)))
            let suggestion = try? await NameSuggester(model: model).suggest(for: EvaluationFixtures.document(pages), currentName: "Scan",
                                                                          folders: folders, language: language)
            if suggestion != nil { titled += 1 }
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
            if suggestion?.folderID?.rawValue == folder { foldersRight += 1 }
            print("EVAL | smart names | \(name) | \"\(suggestion?.title ?? "no suggestion")\" | folder \(suggestion?.folderID?.rawValue ?? "none") "
                  + "(wanted \(folder)) | label \(suggestion?.label?.rawValue ?? "none") | \(seconds(since: start))")
        }
        print("EVAL | smart names | total | \(titled) of \(cases.count) titled | folder right \(foldersRight) of \(cases.count)")
    }

    /// Ask: answerable questions answered from the right page with the right
    /// words; unanswerable ones said to be not in the document. An
    /// unanswerable question answered is the number that matters most.
    @Test func ask() async throws {
        guard let model = realModel(for: "ask") else { return }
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

    /// Summaries: points with their pages, every number and capitalised name
    /// looked up in the text (one not there was made up), and the language
    /// the points came out in.
    @Test func summaries() async throws {
        guard let model = realModel(for: "summaries") else { return }
        for letter in EvaluationFixtures.letters {
            let start = ContinuousClock.now
            let document = EvaluationFixtures.document(letter.pages)
            guard let summary = try? await Summarizer(model: model).summarize(document, language: Locale(identifier: letter.language)) else {
                print("EVAL | summaries | \(letter.language) | failed")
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
            print("EVAL | summaries | \(letter.language) | \(summary.points.count) points | written in \(written) | "
                  + "names and numbers not in the text: \(unsupported) | \(seconds(since: start))")
            for point in summary.points {
                print("EVAL | summaries | \(letter.language) |   pages \(point.citations.map(\.number)): \(point.text)")
            }
        }
    }
}
