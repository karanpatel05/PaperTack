import Foundation
import PaperTackCore

/// A time in a recording a summary point comes from.
public struct TimeCitation: Hashable, Sendable {
    public let start: TimeInterval
    public let end: TimeInterval

    public init(start: TimeInterval, end: TimeInterval) {
        self.start = start
        self.end = end
    }
}

public struct DocumentSummary: Hashable, Sendable {
    public struct Point: Hashable, Sendable {
        public let text: String
        /// The pages it comes from, at least one, in page order.
        public let citations: [PageCitation]
    }

    public let points: [Point]
    /// Pages that could not be summarised: a section whose answer failed,
    /// left out while the others' points are kept. Empty when every page
    /// was read; the screen says when it is not.
    public let unsummarisedPages: [PageCitation]

    init(points: [Point], unsummarisedPages: [PageCitation] = []) {
        self.points = points
        self.unsummarisedPages = unsummarisedPages
    }
}

public struct TranscriptSummary: Hashable, Sendable {
    public struct Point: Hashable, Sendable {
        public let text: String
        /// The stretches of the recording it comes from, at least one, in
        /// order.
        public let times: [TimeCitation]
    }

    public let points: [Point]
    /// Stretches of the recording that could not be summarised.
    public let unsummarisedTimes: [TimeCitation]

    init(points: [Point], unsummarisedTimes: [TimeCitation] = []) {
        self.points = points
        self.unsummarisedTimes = unsummarisedTimes
    }
}

/// Summarise a document, or a recording's transcript, into a few points,
/// each citing where it comes from.
///
/// A document longer than one request goes in parts (`PassagePlanner`), each
/// summarised on its own; when the parts give more points than wanted, those
/// points are summarised again, each new point citing every page its sources
/// cited. A point citing nothing it was shown is not kept.
public struct Summarizer: Sendable {
    public let model: any DocumentLanguageModel
    /// At most this many points in a summary.
    public var maximumPoints = 7

    public init(model: any DocumentLanguageModel) {
        self.model = model
    }

    public func summarize(_ document: DocumentText, language: Locale,
                          progress: (@Sendable (Double) -> Void)? = nil) async throws -> DocumentSummary {
        try EngineSupport.checkLanguage(language, for: model)
        let passages = PassagePlanner.passages(document)
        guard !passages.isEmpty else { throw AIError.noText }
        let pages = Dictionary(uniqueKeysWithValues: document.pages.map { ($0.number, $0.citation) })
        let outcome = try await summarize(passages, source: .document, language: language, progress: progress)
        return DocumentSummary(points: outcome.points.compactMap { point in
            let cited = point.labels.compactMap { pages[$0] }
            return cited.isEmpty ? nil : DocumentSummary.Point(text: point.text, citations: cited)
        }, unsummarisedPages: outcome.unsummarised.compactMap { pages[$0] })
    }

    /// The transcript in stretches of at most a minute (or eight lines), each
    /// a passage the points cite.
    public func summarize(_ transcript: Transcript, language: Locale,
                          progress: (@Sendable (Double) -> Void)? = nil) async throws -> TranscriptSummary {
        try EngineSupport.checkLanguage(language, for: model)
        let stretches = Self.stretches(of: transcript)
        guard !stretches.isEmpty else { throw AIError.noText }
        let passages = stretches.enumerated().map { Passage(label: $0.offset + 1, text: $0.element.text) }
        let outcome = try await summarize(passages, source: .transcript, language: language, progress: progress)
        func time(_ label: Int) -> TimeCitation { TimeCitation(start: stretches[label - 1].start, end: stretches[label - 1].end) }
        return TranscriptSummary(points: outcome.points.compactMap { point in
            let times = point.labels.map(time)
            return times.isEmpty ? nil : TranscriptSummary.Point(text: point.text, times: times)
        }, unsummarisedTimes: outcome.unsummarised.map(time))
    }

    struct Stretch {
        var start: TimeInterval
        var end: TimeInterval
        var text: String
    }

    static let stretchSeconds: TimeInterval = 60
    static let stretchLines = 8

    static func stretches(of transcript: Transcript) -> [Stretch] {
        var stretches: [Stretch] = []
        var lines = 0
        for line in transcript.lines {
            let text = EngineSupport.tidy(line.text)
            guard !text.isEmpty else { continue }
            if var last = stretches.last, line.start - last.start < stretchSeconds, lines < stretchLines {
                last.end = max(last.end, line.end)
                last.text += " " + text
                stretches[stretches.count - 1] = last
                lines += 1
            } else {
                stretches.append(Stretch(start: line.start, end: line.end, text: text))
                lines = 1
            }
        }
        return stretches
    }

    /// At most this many pages (or a transcript's stretches) in one request,
    /// so a long document is read in sections that each give points: 20
    /// English pages fitted one request, and all six points came from page 1
    /// (QA (2), 2026-12-07).
    static func passagesPerSection(_ source: SummaryRequest.Source) -> Int { source == .document ? 5 : 15 }

    /// The points, and the labels of the sections whose answer failed.
    struct Outcome {
        var points: [ModelSummaryPoint]
        var unsummarised: [Int]
    }

    /// Points from `passages`, each citing only labels among them, in order
    /// of the passages they cite. A section whose answer fails is left out
    /// and its labels reported; only when every section fails is the error
    /// thrown.
    func summarize(_ passages: [Passage], source: SummaryRequest.Source, language: Locale,
                   progress: (@Sendable (Double) -> Void)?) async throws -> Outcome {
        let planner = PassagePlanner(model: model)
        let budget = try await planner.budget(for: .summary)
        let groups = Self.sections(await planner.groups(passages, budget: budget), size: Self.passagesPerSection(source))
        let perGroup = groups.count == 1 ? maximumPoints : max(2, Int((Double(maximumPoints) / Double(groups.count)).rounded(.up)))
        var bySection: [[ModelSummaryPoint]] = []
        var unsummarised: [Int] = []
        var failure: (any Error)?
        for (index, group) in groups.enumerated() {
            try Task.checkCancellation()
            do {
                bySection.append(try await EngineSupport.splitting(group, planner: planner) { part in
                    let request = SummaryRequest(source: source, passages: part, language: language, maximumPoints: perGroup)
                    // A point that puts a time or a day with the wrong item is
                    // left out: every value in it can be on the page and the
                    // point still be wrong (`SummaryCheck`).
                    let points = Self.checked(try await model.summarize(request), given: Set(part.map(\.label)))
                    let kept = points.filter { SummaryCheck.holds($0.text, in: part) }
                    if kept.count < points.count {
                        EngineSupport.log.notice("\(points.count - kept.count, privacy: .public) summary points put a time or a day with the wrong item")
                    }
                    // Never a summary emptied by this check.
                    return kept.isEmpty ? points : kept
                })
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                EngineSupport.log.error("A summary's section \(index + 1, privacy: .public) of \(groups.count, privacy: .public) failed; the others are kept")
                failure = error
                unsummarised += group.map(\.label)
            }
            progress?(Double(index + 1) / Double(groups.count + (groups.count > 1 ? 1 : 0)))
        }
        if let failure, unsummarised.count == groups.flatMap({ $0 }).count { throw failure }
        var points = bySection.flatMap { $0 }
        if points.count > maximumPoints, bySection.count <= maximumPoints {
            // Every section keeps its say. Summarising the points again
            // left whole sections out (QA (3), 2026-12-09: an 11-page
            // document's pages 6 to 10 had no point).
            points = Self.spread(bySection, maximum: maximumPoints)
        } else if points.count > maximumPoints {
            do {
                points = try await condense(points, source: source, language: language, planner: planner, budget: budget)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Summarising the points again failed: the first ones stand.
                points = Array(points.prefix(maximumPoints))
            }
        }
        progress?(1)
        return Outcome(points: points, unsummarised: Array(Set(unsummarised)).sorted())
    }

    /// Groups cut so that none holds more than `size` labels.
    static func sections(_ groups: [[Passage]], size: Int) -> [[Passage]] {
        groups.flatMap { group -> [[Passage]] in
            var sections: [[Passage]] = [], current: [Passage] = [], labels: Set<Int> = []
            for passage in group {
                if !labels.contains(passage.label), labels.count == size {
                    sections.append(current)
                    current = []
                    labels = []
                }
                current.append(passage)
                labels.insert(passage.label)
            }
            if !current.isEmpty { sections.append(current) }
            return sections
        }
    }

    /// At most `maximum` points with every section contributing: the first
    /// point of each section, then the second of each, and so on, kept in
    /// the document's order.
    static func spread(_ sections: [[ModelSummaryPoint]], maximum: Int) -> [ModelSummaryPoint] {
        var taken = Array(repeating: 0, count: sections.count)
        var left = maximum, round = 0
        while left > 0, sections.contains(where: { $0.count > round }) {
            for index in sections.indices where sections[index].count > round && left > 0 {
                taken[index] += 1
                left -= 1
            }
            round += 1
        }
        return sections.indices.flatMap { sections[$0].prefix(taken[$0]) }
    }

    /// More points than wanted, summarised again: each point is a passage,
    /// and a new point cites every label its source points cited.
    func condense(_ points: [ModelSummaryPoint], source: SummaryRequest.Source, language: Locale,
                  planner: PassagePlanner, budget: Int) async throws -> [ModelSummaryPoint] {
        var current = points
        while current.count > maximumPoints {
            try Task.checkCancellation()
            let passages = current.enumerated().map { Passage(label: $0.offset + 1, text: $0.element.text) }
            let groups = await planner.groups(passages, budget: budget)
            var next: [ModelSummaryPoint] = []
            for group in groups {
                let request = SummaryRequest(source: source, passages: group, language: language,
                                             maximumPoints: groups.count == 1 ? maximumPoints : max(2, maximumPoints / groups.count))
                for point in Self.checked(try await model.summarize(request), given: Set(group.map(\.label))) {
                    let sources = point.labels.flatMap { current[$0 - 1].labels }
                    next.append(ModelSummaryPoint(text: point.text, labels: Array(Set(sources)).sorted()))
                }
            }
            // Summarising again gave no fewer points: keep the first wanted.
            if next.count >= current.count || next.isEmpty { return Array(current.prefix(maximumPoints)) }
            current = next
        }
        return current
    }

    /// The model's points with labels it was not given taken out, points
    /// left citing nothing dropped, empty and repeated points dropped, and
    /// labels in order.
    static func checked(_ points: [ModelSummaryPoint], given: Set<Int>) -> [ModelSummaryPoint] {
        var seen: Set<String> = []
        return points.compactMap { point in
            let text = EngineSupport.tidy(point.text)
            let labels = Array(Set(point.labels).intersection(given)).sorted()
            guard !text.isEmpty, !labels.isEmpty, seen.insert(text.lowercased()).inserted else { return nil }
            return ModelSummaryPoint(text: text, labels: labels)
        }
    }
}
