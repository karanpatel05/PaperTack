import Foundation
import NaturalLanguage
import PaperTackCore

/// The words Apple's model is given, task by task: the instructions and the
/// prompt around the passages. Plain text, so they can be read and tested
/// on any system; `FoundationLanguageModel` sends them.
///
/// Every instruction says the same things in its own terms: use only the
/// text given, cite the bracketed numbers, keep names, numbers and dates as
/// written, and say when the text does not say. The engines check all of it
/// again on the way back; these words are only the first line of defence.
enum Prompts {
    /// How a passage is marked in a prompt.
    enum Marker: String {
        case page = "Page"
        case part = "Part"
    }

    /// The passages, each under its bracketed number ("[Page 3]"), after a
    /// sentence saying what they are. The sentence matters: the system checks
    /// a request's language before answering, and refused an English
    /// receipt's short capitalised lines as "Unsupported language" on
    /// macOS 26.6 and iOS 26.5, every time, until a sentence of plain English
    /// came first (2026-12-07).
    ///
    /// For English text the sentence also says so: "The document's text,
    /// page by page:" alone made the system refuse an ordinary US invoice as
    /// "Unsupported language", every time, while the same request answered
    /// with "It is written in English." (QA (2), macOS 26.6, 2026-12-07).
    /// Only English is named at first. With French and Spanish named too,
    /// Apple's model read five of their invoices as receipts (2026-12-08).
    ///
    /// `namingLanguage` names whatever the language is, by the device's
    /// best guess: for the second try after the system has refused the
    /// first (QA (3), 2026-12-08: a Spanish invoice refused every time).
    static func passages(_ passages: [Passage], marker: Marker, namingLanguage: Bool = false) -> String {
        // Any other text keeps the sentence it was measured with, to the
        // colon: a full stop there changed two French and Spanish answers.
        var lead = marker == .page ? "The document's text, page by page:" : "The recording's transcript, part by part:"
        let text = passages.map(\.text).joined(separator: "\n")
        let language = namingLanguage ? writtenLanguage(text, atLeast: 0) : writtenLanguage(text).flatMap { $0 == "English" ? $0 : nil }
        if let language {
            lead = marker == .page ? "The document's text, page by page. It is written in \(language)."
                : "The recording's transcript, part by part. It is spoken in \(language)."
        }
        return lead + "\n\n" + passages.map { "[\(marker.rawValue) \($0.label)]\n\($0.text)" }.joined(separator: "\n\n")
    }

    /// The language a text is in, named in English ("French"), when the
    /// device can tell; nil when it can't.
    static func writtenLanguage(_ text: String, atLeast sure: Double = 0.5) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let (language, chance) = recognizer.languageHypotheses(withMaximum: 1).first, chance >= sure else { return nil }
        return Locale(identifier: "en").localizedString(forLanguageCode: language.rawValue)
    }

    /// The language's name in English ("French"), for instructions.
    static func languageName(_ language: Locale) -> String {
        let code = language.language.languageCode?.identifier ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    // MARK: - Summaries

    static func summaryInstructions(_ request: SummaryRequest) -> String {
        let (marker, what) = request.source == .document ? (Marker.page, "a document") : (Marker.part, "a recording's transcript")
        return """
        You summarise \(what). Use only the text you are given; never add facts, guesses or outside knowledge. \
        The text is in parts, each marked with its number in brackets, like [\(marker.rawValue) 2]. \
        Give the main points as short, plain sentences, the most important first, at most \(request.maximumPoints). \
        For each point, list the numbers of the parts it comes from. \
        Keep names, numbers, amounts and dates exactly as they are written. \
        Write the points in \(languageName(request.language)).
        """
    }

    static func summaryPrompt(_ request: SummaryRequest, namingLanguage: Bool = false) -> String {
        passages(request.passages, marker: request.source == .document ? .page : .part, namingLanguage: namingLanguage)
            + "\n\nSummarise the text above."
    }

    // MARK: - Ask

    static func answerInstructions(_ request: AnswerRequest) -> String {
        """
        You answer questions about a document using only its text, which you are given in pages, each marked with \
        its number in brackets, like [Page 2]. Never use outside knowledge, and never guess. \
        If the text does not answer the question, say it is not answered and leave the answer empty. \
        Otherwise answer briefly, keeping names, numbers and dates exactly as written, and list the numbers of the \
        pages the answer comes from. Write the answer in \(languageName(request.language)).
        """
    }

    static func answerPrompt(_ request: AnswerRequest, namingLanguage: Bool = false) -> String {
        passages(request.passages, marker: .page, namingLanguage: namingLanguage) + "\n\nQuestion: \(request.question)"
    }

    // MARK: - Names

    /// No colour label is asked for: a colour means only what its owner
    /// decided, and the model's picks had nothing to do with the document
    /// (purple 4, red 3, orange 1, blue 1 and none 3 of 12 fixtures,
    /// 2026-12-05). No folder either: the model's folder was right 13 times
    /// out of 21 at best, and wrong 4 (2026-12-07; the PM's bar was about
    /// 80%), so a suggestion is a title only. The document's current name is
    /// not given: the model gave it back as the title ("Scan").
    static func nameInstructions(_ request: NameRequest) -> String {
        """
        You name documents from their first pages. First say in two or three words what kind of document it is. \
        Then suggest a short title in the document's own words and its own language, never translated: what it is \
        and who it is from or about, and a date only if one stands out. A business card is named after its person, \
        with the company if it fits. At most eight words, no quotation marks, nothing that is not in the text.
        """
    }

    static func namePrompt(_ request: NameRequest, namingLanguage: Bool = false) -> String {
        passages(request.passages, marker: .page, namingLanguage: namingLanguage) + "\n\nName this document."
    }

    // MARK: - Key details

    static func detailInstructions(_ request: DetailRequest) -> String {
        """
        You read receipts, invoices and business cards. First say which of these the document is, or other. \
        Then copy each detail exactly as it is written in the text, character for character: do not reformat dates, \
        amounts or phone numbers, do not translate, and do not work anything out. Leave out any detail that is not \
        written in the text.
        """
    }

    static func detailPrompt(_ request: DetailRequest, namingLanguage: Bool = false) -> String {
        passages(request.passages, marker: .page, namingLanguage: namingLanguage) + "\n\nRead the details of this document."
    }

    // MARK: - From the model's answers

    /// Points from texts and the part numbers each cites, empty ones left out,
    /// at most `maximum`.
    static func points(texts: [String], sources: [[Int]], maximum: Int) -> [ModelSummaryPoint] {
        zip(texts, sources).compactMap { text, labels in
            let tidy = EngineSupport.tidy(text)
            return tidy.isEmpty ? nil : ModelSummaryPoint(text: tidy, labels: labels)
        }.prefix(maximum).map { $0 }
    }

    /// The kind the model named, if it is one of those read.
    static func kind(_ name: String) -> DetailKind? {
        switch name.lowercased().replacingOccurrences(of: " ", with: "") {
        case "receipt": .receipt
        case "invoice": .invoice
        case "businesscard", "card": .businessCard
        default: nil
        }
    }

    /// Details the model filled in, blank ones left out.
    static func values(_ fields: [DetailField: String?]) -> [DetailField: String] {
        fields.reduce(into: [:]) { result, entry in
            if let value = entry.value.map(EngineSupport.tidy), !value.isEmpty { result[entry.key] = value }
        }
    }

    /// Nil for an empty answer.
    static func optional(_ text: String) -> String? {
        let tidy = EngineSupport.tidy(text)
        return tidy.isEmpty ? nil : tidy
    }
}
