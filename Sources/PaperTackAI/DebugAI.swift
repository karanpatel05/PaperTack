#if DEBUG
import Foundation
import PaperTackCore

/// `-PaperTackDebugAI fake|available|notEligible|aiOff|notReady`, debug
/// builds only (PM, 2026-12-04; `docs/AI_TEST_PLAN.md`), for UI tests:
/// - `fake`: available, with `ScriptedLanguageModel` behind the real screens;
/// - `available`: available, with Apple's model where the system has it, so
///   its errors can be seen even where it cannot run;
/// - `notEligible`, `aiOff`, `notReady`: unavailable for that reason.
enum DebugAI {
    static let key = "PaperTackDebugAI"

    enum Choice: String, CaseIterable, Sendable {
        case fake, available, notEligible, aiOff, notReady

        var availability: AIAvailability {
            switch self {
            case .fake, .available: .available
            case .notEligible: .unavailable(.deviceNotEligible)
            case .aiOff: .unavailable(.appleIntelligenceNotEnabled)
            case .notReady: .unavailable(.modelNotReady)
            }
        }

        func model() -> (any DocumentLanguageModel)? {
            switch self {
            case .fake: ScriptedLanguageModel()
            case .available: OnDeviceAI.systemModel()
            case .notEligible, .aiOff, .notReady: nil
            }
        }
    }

    /// The choice launched with, if any; an unknown word is no choice.
    static func choice(in defaults: UserDefaults = .standard) -> Choice? {
        defaults.string(forKey: key).flatMap(Choice.init(rawValue:))
    }
}

/// A stand-in for a language model in UI tests: it picks text out of the
/// passages by fixed rules, so every run gives the same output. It is not AI
/// and never pretends to be outside a debug build.
struct ScriptedLanguageModel: DocumentLanguageModel {
    func contextSize() async -> Int { 4_096 }
    func tokenCount(_ text: String) async -> Int { (text.count + 2) / 3 }
    func reservedTokens(for task: AITask) async -> Int { 800 }
    func supports(_ language: Locale) -> Bool { true }

    /// Each passage's first sentence, citing it.
    func summarize(_ request: SummaryRequest) async throws -> [ModelSummaryPoint] {
        request.passages.prefix(request.maximumPoints).compactMap { passage in
            Self.sentences(passage.text).first.map { ModelSummaryPoint(text: $0, labels: [passage.label]) }
        }
    }

    /// The first sentence holding one of the question's longer words, citing
    /// its passage; not found when none does.
    func answer(_ request: AnswerRequest) async throws -> ModelAnswer {
        let words = Self.words(request.question).filter { $0.count >= 4 }
        for passage in request.passages {
            if let sentence = Self.sentences(passage.text).first(where: { sentence in
                let found = Set(Self.words(sentence))
                return words.contains { found.contains($0) }
            }) {
                return ModelAnswer(found: true, text: sentence, labels: [passage.label])
            }
        }
        return ModelAnswer(found: false, text: "", labels: [])
    }

    /// The first line, and the first folder named in the text.
    func suggestName(_ request: NameRequest) async throws -> ModelNameSuggestion {
        let text = request.passages.map(\.text).joined(separator: "\n")
        let title = text.split(separator: "\n").first.map { String($0.prefix(60)) } ?? request.currentName
        let folder = request.folders.first { text.localizedCaseInsensitiveContains($0) }
        return ModelNameSuggestion(title: title, folder: folder, label: nil)
    }

    /// Email, phone and date as the system's data detector finds them, and
    /// the amount on the last line that says total (a subtotal comes first).
    func readDetails(_ request: DetailRequest) async throws -> ModelDetails {
        let text = request.passages.map(\.text).joined(separator: "\n")
        var values: [DetailField: String] = [:]
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue
                                               | NSTextCheckingResult.CheckingType.link.rawValue
                                               | NSTextCheckingResult.CheckingType.date.rawValue) {
            for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range, in: text) else { continue }
                let found = String(text[range])
                switch match.resultType {
                case .phoneNumber: values[.phone] = values[.phone] ?? found
                case .link where match.url?.scheme == "mailto": values[.email] = values[.email] ?? found
                case .date: values[.date] = values[.date] ?? found
                default: break
                }
            }
        }
        for line in text.split(separator: "\n").reversed() where line.localizedCaseInsensitiveContains("total") {
            if let amount = line.split(separator: " ").last(where: { $0.contains(where: \.isNumber) }) {
                values[.total] = String(amount)
                break
            }
        }
        let lower = text.lowercased()
        let kind: DetailKind? = ["invoice", "facture", "factura"].contains(where: lower.contains) ? .invoice
            : values[.total] != nil ? .receipt
            : (values[.email] != nil || values[.phone] != nil) ? .businessCard : nil
        return ModelDetails(kind: kind, values: kind == nil ? [:] : values)
    }

    static func sentences(_ text: String) -> [String] {
        var found: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            if let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty { found.append(sentence) }
        }
        return found
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }
}
#endif
