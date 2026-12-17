import Foundation
import PaperTackAI
import PaperTackCore
import PaperTackStore
import SwiftUI

/// Summarize and Ask This Document (PM, 2026-12-04: Pro, Apple Intelligence
/// only): the on-device model's summary of the document, and answers to
/// questions about it, each point and answer citing the pages it comes from
/// (core's `Summarizer` and `DocumentQuestions`). A citation is a button that
/// opens its page. Nothing leaves the device and nothing in the document
/// changes. A page the app has not read yet is read first, as Recognize Text
/// reads it, and its reading kept.
@MainActor @Observable final class DocumentAIModel {
    enum Mode: Hashable { case summary, ask }

    /// Why the model gave nothing.
    enum Problem: Equatable {
        case noText, unsupportedLanguage, refused, failed
    }

    enum SummaryState: Equatable {
        case idle
        case reading(Double)
        case done(DocumentSummary)
        case problem(Problem)
    }

    /// A question asked, and where its answer stands.
    struct Exchange: Identifiable, Equatable {
        enum Answer: Equatable {
            case asking
            case answer(String, [PageCitation])
            case notInDocument
            case problem(Problem)
        }

        let id = UUID()
        let question: String
        var answer: Answer
    }

    var mode: Mode = .summary
    var isPresented = false
    private(set) var summary: SummaryState = .idle
    private(set) var exchanges: [Exchange] = []
    var question = ""
    /// The document's words, read once while the sheet is open.
    private var text: DocumentText?
    private var summarizing: Task<Void, Never>?
    private var asking: Task<Void, Never>?
    /// The model the answers come from: Apple's on-device model, or the
    /// debug choice. Tests give their own.
    var languageModel: () -> (any DocumentLanguageModel)? = { OnDeviceAI.model() }

    /// Whether on-device AI can run here now (asked each time).
    nonisolated static var isOffered: Bool { OnDeviceAI.availability().isAvailable }

    /// The answers in the app's language.
    static var language: Locale { KeyDetailsModel.language }

    /// Opens the sheet on `mode`. The document is read afresh, since it may
    /// have changed; earlier answers are kept while the document is open.
    func present(_ mode: Mode, for document: DocumentModel) {
        self.mode = mode
        text = nil
        summary = .idle
        isPresented = true
        if mode == .summary { summarize(document) }
    }

    func summarize(_ document: DocumentModel) {
        summarizing?.cancel()
        summary = .reading(0)
        summarizing = Task { await runSummary(document) }
    }

    private func runSummary(_ document: DocumentModel) async {
        guard let model = languageModel() else { summary = .problem(.failed); return }
        do {
            let text = try await read(document)
            let result = try await Summarizer(model: model).summarize(text, language: Self.language) { [weak self] fraction in
                Task { @MainActor in
                    if case .reading = self?.summary { self?.summary = .reading(fraction) }
                }
            }
            guard !Task.isCancelled else { return }
            summary = .done(result)
            AccessibilityNotification.Announcement(L10n.aiSummaryReady).post()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            summary = .problem(Self.problem(error))
        }
    }

    /// Asks the question typed; the answer is announced once it is complete.
    func ask(_ document: DocumentModel) {
        let question = self.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isAsking else { return }
        self.question = ""
        let exchange = Exchange(question: question, answer: .asking)
        exchanges.insert(exchange, at: 0)
        asking = Task { await runAsk(exchange.id, question, document) }
    }

    var isAsking: Bool { exchanges.first?.answer == .asking }

    /// Once the summary and the question being worked on are done (tests).
    func finish() async {
        await summarizing?.value
        await asking?.value
    }

    private func runAsk(_ id: UUID, _ question: String, _ document: DocumentModel) async {
        func set(_ answer: Exchange.Answer) {
            if let index = exchanges.firstIndex(where: { $0.id == id }) { exchanges[index].answer = answer }
        }
        guard let model = languageModel() else { set(.problem(.failed)); return }
        do {
            let text = try await read(document)
            let result = try await DocumentQuestions(model: model).answer(question, in: text, language: Self.language)
            guard !Task.isCancelled else { return }
            switch result {
            case .answer(let words, let citations):
                set(.answer(words, citations))
                AccessibilityNotification.Announcement(words).post()
            case .notInDocument:
                set(.notInDocument)
                AccessibilityNotification.Announcement(L10n.aiNotInDocument).post()
            }
        } catch is CancellationError {
            set(.problem(.failed))
        } catch {
            set(.problem(Self.problem(error)))
        }
    }

    /// The document's words. A page with none that the app has not read yet
    /// is read first, as Recognize Text reads it: a scanned lease asked about
    /// as soon as it was imported said there was no text, because the
    /// background pass had not reached it (Video Engine, 2026-12-16).
    private func read(_ document: DocumentModel) async throws -> DocumentText {
        if let text { return text }
        guard let env = document.session.environment else { throw AIError.failed("no library") }
        var read = try await DocumentText.read(document.pages, renderer: env.renderer)
        let unread = try await Self.unreadPages(of: document.pages, in: read, store: env.store)
        if !unread.isEmpty, SubscriptionStore.shared.allows(.textRecognition),
           await document.recognizeText(pageIDs: unread, languages: RecognitionLanguagePreference.choice().using,
                                        reportsErrors: false) > 0 {
            read = try await DocumentText.read(document.pages, renderer: env.renderer)
        }
        guard !read.isEmpty else { throw AIError.noText }
        text = read
        return read
    }

    /// Pages of a scan or a PDF with no words in `read` that the app has not
    /// read: no reading of their paper as it is now, or one still pending.
    /// One read and found empty, or whose reading failed, is not read again,
    /// as the background pass leaves it (`pagesNeedingRecognition`).
    static func unreadPages(of pages: [PaperTackCore.Page], in read: DocumentText,
                            store: LibraryStore) async throws -> Set<PageID> {
        var unread: Set<PageID> = []
        for page in pages where page.content.assetID != nil {
            guard read.page(page.id)?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true else { continue }
            let reading = try await store.recognition(for: page.id)
            if reading == nil || reading?.sourceRevision != page.revision || reading?.status == .pending { unread.insert(page.id) }
        }
        return unread
    }

    static func problem(_ error: any Error) -> Problem {
        switch error as? AIError {
        case .noText: .noText
        case .unsupportedLanguage: .unsupportedLanguage
        case .refused: .refused
        default: .failed
        }
    }

    /// Opens a cited page and closes the sheet.
    func open(_ citation: PageCitation, in document: DocumentModel) {
        document.selectedPageID = citation.pageID
        isPresented = false
    }

    /// Closing the sheet stops what is still being worked out.
    func sheetClosed() {
        summarizing?.cancel()
        asking?.cancel()
        if case .reading = summary { summary = .idle }
    }
}

extension DocumentAIModel.Problem {
    var message: String {
        switch self {
        case .noText: L10n.keyDetailsNoText
        case .unsupportedLanguage: L10n.keyDetailsUnsupportedLanguage
        case .refused: L10n.keyDetailsRefused
        case .failed: L10n.aiFailed
        }
    }
}

extension Text {
    /// A sheet's footer, read from the leading edge on every platform. A
    /// Mac's grouped form set footers at the trailing edge (2026-12-07). On
    /// the Mac it also takes `Theme.secondaryText` in place of the system's
    /// grey (`View.macSecondaryText`, which a `Text` extension cannot call).
    func sheetFooter() -> some View {
        #if os(macOS)
        multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.secondaryText)
        #else
        multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        #endif
    }
}

/// Presents Summarize / Ask over the document.
struct DocumentAIPresenter: ViewModifier {
    let document: DocumentModel

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { document.assistant.isPresented },
                                           set: { document.assistant.isPresented = $0 }),
                      onDismiss: { document.assistant.sheetClosed() }) {
            DocumentAISheet(document: document)
        }
    }
}

/// The summary, or the questions asked and their answers, with the pages
/// they come from.
struct DocumentAISheet: View {
    let document: DocumentModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var questionFocused: Bool

    private var assistant: DocumentAIModel { document.assistant }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L10n.aiMode, selection: Binding(get: { assistant.mode }, set: { mode in
                        assistant.mode = mode
                        if mode == .summary, assistant.summary == .idle { assistant.summarize(document) }
                    })) {
                        Text(L10n.aiModeSummary).tag(DocumentAIModel.Mode.summary)
                        Text(L10n.aiModeAsk).tag(DocumentAIModel.Mode.ask)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityIdentifier("ai-mode")
                }
                switch assistant.mode {
                case .summary: summarySections
                case .ask: askSections
                }
            }
            .formStyle(.grouped)
            .navigationTitle(assistant.mode == .summary ? L10n.aiSummarize : L10n.aiAsk)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.done) { dismiss() }.accessibilityIdentifier("ai-done")
                }
            }
        }
        .tint(Theme.accent)
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 560, minHeight: 460, idealHeight: 620)
        #endif
    }

    // MARK: Summary

    @ViewBuilder private var summarySections: some View {
        switch assistant.summary {
        case .idle, .reading:
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.sm) {
                    Text(L10n.aiSummarizing)
                    if case .reading(let fraction) = assistant.summary, fraction > 0 {
                        ProgressView(value: fraction)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("ai-summary-progress")
            }
        case .done(let summary) where summary.points.isEmpty:
            Section { Text(L10n.aiSummaryEmpty).accessibilityIdentifier("ai-summary-empty") }
        case .done(let summary):
            Section {
                ForEach(Array(summary.points.enumerated()), id: \.offset) { index, point in
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(verbatim: point.text).font(.app(.body)).foregroundStyle(Theme.primaryText)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("ai-summary-point-\(index)")
                        citations(point.citations, id: "ai-citation-\(index)")
                    }
                    .padding(.vertical, Theme.Space.xxs)
                }
            } footer: {
                Text(L10n.aiSummaryFooter).sheetFooter()
            }
        case .problem(let problem):
            Section { Text(problem.message).accessibilityIdentifier("ai-problem") }
        }
    }

    // MARK: Ask

    @ViewBuilder private var askSections: some View {
        Section {
            TextField(L10n.aiQuestionPlaceholder, text: Binding(get: { assistant.question }, set: { assistant.question = $0 }),
                      prompt: Theme.namePrompt(L10n.aiQuestionPlaceholder), axis: .vertical)
                .focused($questionFocused)
                .submitLabel(.send)
                .onSubmit { assistant.ask(document) }
                .accessibilityIdentifier("ai-question")
            Button { assistant.ask(document); questionFocused = false } label: {
                Text(L10n.aiAskButton).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.filledAccent)
            .disabled(assistant.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || assistant.isAsking)
            .accessibilityIdentifier("ai-ask")
        } footer: {
            Text(L10n.aiAnswerFooter).sheetFooter()
        }
        ForEach(Array(assistant.exchanges.enumerated()), id: \.element.id) { index, exchange in
            Section {
                Text(verbatim: exchange.question).font(.app(.body, weight: .semibold)).foregroundStyle(Theme.primaryText)
                    .accessibilityIdentifier("ai-question-\(index)")
                answer(exchange.answer, index: index)
            }
        }
    }

    @ViewBuilder private func answer(_ answer: DocumentAIModel.Exchange.Answer, index: Int) -> some View {
        switch answer {
        case .asking:
            HStack(spacing: Theme.Space.sm) {
                ProgressView()
                Text(L10n.aiAsking)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ai-asking-\(index)")
        case .answer(let words, let pages):
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: words).font(.app(.body)).foregroundStyle(Theme.primaryText).textSelection(.enabled)
                    .accessibilityIdentifier("ai-answer-\(index)")
                citations(pages, id: "ai-answer-citation-\(index)")
            }
        case .notInDocument:
            Text(L10n.aiNotInDocument).foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("ai-not-in-document-\(index)")
        case .problem(let problem):
            Text(problem.message).accessibilityIdentifier("ai-answer-problem-\(index)")
        }
    }

    // MARK: Citations

    /// Each page cited, as a button that opens it. A page no longer in the
    /// document cannot be opened. With no page, nothing: a point or an
    /// answer whose words are on no page shows none rather than a wrong one.
    @ViewBuilder private func citations(_ pages: [PageCitation], id: String) -> some View {
        if !pages.isEmpty {
            #if os(macOS)
            // The Mac: no ViewThatFits in a sheet with a toolbar (MacSheetViewThatFitsTests).
            FlowRow(spacing: Theme.Space.sm, lineSpacing: Theme.Space.xs) { citationButtons(pages, id: id) }
            #else
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.sm) { citationButtons(pages, id: id) }
                VStack(alignment: .leading, spacing: Theme.Space.xs) { citationButtons(pages, id: id) }
            }
            #endif
        }
    }

    @ViewBuilder private func citationButtons(_ pages: [PageCitation], id: String) -> some View {
        ForEach(pages, id: \.self) { page in
            Button { assistant.open(page, in: document) } label: {
                Text(L10n.readingViewPage(page.number)).font(.app(.footnote, weight: .semibold)).frame(minHeight: 28)
            }
            .buttonStyle(.bordered)
            .disabled(!document.pages.contains { $0.id == page.pageID })
            .accessibilityHint(L10n.aiCitationHint(page.number))
            .accessibilityIdentifier("\(id)-\(page.number)")
        }
    }
}
