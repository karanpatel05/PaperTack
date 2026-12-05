import Foundation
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

    /// The passages, each under its bracketed number: "[Page 3]".
    static func passages(_ passages: [Passage], marker: Marker) -> String {
        passages.map { "[\(marker.rawValue) \($0.label)]\n\($0.text)" }.joined(separator: "\n\n")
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

    static func summaryPrompt(_ request: SummaryRequest) -> String {
        passages(request.passages, marker: request.source == .document ? .page : .part) + "\n\nSummarise the text above."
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

    static func answerPrompt(_ request: AnswerRequest) -> String {
        passages(request.passages, marker: .page) + "\n\nQuestion: \(request.question)"
    }

    // MARK: - Names

    static func nameInstructions(_ request: NameRequest) -> String {
        let folders = request.folders.isEmpty ? "none" : request.folders.map { "\"\($0)\"" }.joined(separator: ", ")
        let labels = request.labels.joined(separator: ", ")
        return """
        You suggest a short title for a document from its first pages. Use the document's own words and its own \
        language: who it is from and what it is, and a date only if one stands out. At most eight words, no quotation \
        marks, nothing that is not in the text. \
        Folders: \(folders). Give a folder only if one clearly fits, by its exact name from that list; otherwise \
        leave it empty. Colour labels: \(labels). Give a label only if one clearly fits; otherwise leave it empty.
        """
    }

    static func namePrompt(_ request: NameRequest) -> String {
        passages(request.passages, marker: .page) + "\n\nThe document is now called \"\(request.currentName)\". Suggest its title."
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

    static func detailPrompt(_ request: DetailRequest) -> String {
        passages(request.passages, marker: .page) + "\n\nRead the details of this document."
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
