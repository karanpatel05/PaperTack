import Foundation
import PaperTackAI
import PaperTackCore
import SwiftUI

/// A recording's transcript summarized on the device (PM, 2026-12-04: Pro,
/// Apple Intelligence only): each point cites the times it comes from, and a
/// time is a button that plays from there.
@MainActor @Observable final class TranscriptSummaryModel {
    enum State: Equatable {
        case idle
        case reading(Double)
        case done(TranscriptSummary)
        case problem(DocumentAIModel.Problem)
    }

    private(set) var state: State = .idle
    private var task: Task<Void, Never>?

    /// Summarizes `transcript` with `model` (the on-device one unless a test
    /// gives another).
    func summarize(_ transcript: Transcript, model: (any DocumentLanguageModel)? = OnDeviceAI.model()) {
        task?.cancel()
        guard let model else { state = .problem(.failed); return }
        state = .reading(0)
        task = Task { await run(transcript, model) }
    }

    /// Waits for the summary under way (tests).
    func finish() async { await task?.value }

    private func run(_ transcript: Transcript, _ model: any DocumentLanguageModel) async {
        do {
            let result = try await Summarizer(model: model).summarize(transcript, language: DocumentAIModel.language) { [weak self] fraction in
                Task { @MainActor in
                    if case .reading = self?.state { self?.state = .reading(fraction) }
                }
            }
            guard !Task.isCancelled else { return }
            state = .done(result)
            AccessibilityNotification.Announcement(L10n.aiSummaryReady).post()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            state = .problem(DocumentAIModel.problem(error))
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if case .reading = state { state = .idle }
    }

    func clear() {
        cancel()
        state = .idle
    }
}

/// The summary above the transcript's lines.
struct TranscriptSummarySection: View {
    let model: TranscriptSummaryModel
    let hours: Bool
    let play: (TimeInterval) -> Void

    var body: some View {
        switch model.state {
        case .idle:
            EmptyView()
        case .reading(let fraction):
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.sm) {
                    Text(L10n.aiSummarizing)
                    if fraction > 0 { ProgressView(value: fraction) } else { ProgressView() }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("transcript-summary-progress")
            }
        case .done(let summary):
            Section {
                if summary.points.isEmpty {
                    Text(L10n.aiSummaryEmpty).accessibilityIdentifier("transcript-summary-empty")
                }
                ForEach(Array(summary.points.enumerated()), id: \.offset) { index, point in
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(verbatim: point.text).font(.app(.body)).foregroundStyle(Theme.primaryText)
                            .accessibilityIdentifier("transcript-summary-point-\(index)")
                        #if os(macOS)
                        // The Mac: no ViewThatFits in a sheet with a toolbar (MacSheetViewThatFitsTests).
                        FlowRow(spacing: Theme.Space.sm, lineSpacing: Theme.Space.xs) { times(point.times, index) }
                        #else
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Theme.Space.sm) { times(point.times, index) }
                            VStack(alignment: .leading, spacing: Theme.Space.xs) { times(point.times, index) }
                        }
                        #endif
                    }
                }
            } header: {
                Label(L10n.aiModeSummary, systemImage: "sparkles").accessibilityIdentifier("transcript-summary")
            } footer: {
                Text(L10n.aiTranscriptFooter).macSecondaryText()
            }
        case .problem(let problem):
            Section { Text(problem.message).accessibilityIdentifier("transcript-summary-problem") }
        }
    }

    @ViewBuilder private func times(_ times: [TimeCitation], _ index: Int) -> some View {
        ForEach(Array(times.enumerated()), id: \.offset) { number, time in
            let label = Transcript.timestamp(time.start, showingHours: hours)
            Button { play(time.start) } label: {
                Text(verbatim: label).font(.app(.footnote, weight: .semibold).monospacedDigit()).frame(minHeight: 28)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(L10n.transcriptPlayFrom(label))
            .accessibilityIdentifier("transcript-summary-time-\(index)-\(number)")
        }
    }
}
