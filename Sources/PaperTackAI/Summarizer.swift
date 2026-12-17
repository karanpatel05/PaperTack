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
        /// The pages it comes from, in page order: the page it was made
        /// from, or, made from several, those its words are on. Empty when
        /// its words are on none of them: no page is shown rather than a
        /// wrong one (PM, 2026-12-16).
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
/// A document with up to twelve pages of text is read a page at a time,
/// every page asked for its share of the points, so the summary covers all
/// of it: shown the three pages of a lease together, Apple's model wrote
/// every point from page 1 (Video Engine, 2026-12-16; the PM's rulings the
/// same day, six pages and then twelve). Seven points for one page, one more
/// for each further page, twelve at most, and every page keeps at least
/// one: on an 11-page handbook, 8 of its 8 subjects against 4 of 8 in
/// sections. A point made from one page cites it, whatever number the
/// model writes. A nearly empty page (a title, a page left blank) is not
/// asked about on its own, and does not count; a document of only such
/// pages, twelve or fewer, is read in one request.
///
/// A longer document is read in sections of five pages (`PassagePlanner`
/// cuts a request to fit first), each summarised on its own; when they give
/// more points than wanted, those points are spread or summarised again, a
/// new point citing every page its sources cited. A point made from several
/// pages cites the ones its words are on (`PageGrounding`), the model's
/// numbers settling only a tie. Such a point is dropped only when its words
/// are on none of those pages and it names none of them either.
///
/// A transcript's points cite the stretches the model names.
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
        return DocumentSummary(points: outcome.points.map { point in
            DocumentSummary.Point(text: point.text, citations: point.labels.compactMap { pages[$0] })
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

    /// A document with at most this many pages of text is read a page at a
    /// time (the PM's ruling A, 2026-12-16).
    static let pageByPageUpTo = 12

    /// The most points a summary read a page at a time may have.
    static let mostPoints = 12

    /// How many points a document read a page at a time may have: seven for
    /// one page and one more for each further page, twelve at most.
    func pointLimit(pages: Int) -> Int { min(Self.mostPoints, maximumPoints + pages - 1) }

    /// Whether a page has too little text to be asked about on its own:
    /// fewer than twelve words in lines of five words or more, and fewer
    /// than thirty in all. A title page, a page left blank, a page of "Page
    /// 3 of 3": shown alone, the model writes a point about nothing (PM,
    /// 2026-12-16). A page of short lines that are its content (an invoice's
    /// items, a form, a list) has words enough in all, and is asked about
    /// (QA 3, 2026-12-16: the first rule passed such a page over).
    static func isNearlyEmpty(_ page: [Passage]) -> Bool {
        var inLongLines = 0, inAll = 0
        for line in page.flatMap({ $0.text.split(whereSeparator: \.isNewline) }) {
            let words = line.split(whereSeparator: \.isWhitespace).count
            inAll += words
            if words >= 5 { inLongLines += words }
        }
        return inLongLines < 12 && inAll < 30
    }

    /// The points, and the labels of the sections whose answer failed.
    struct Outcome {
        var points: [ModelSummaryPoint]
        var unsummarised: [Int]
    }

    /// Points from `passages`, each citing only labels among them, in order
    /// of the passages they cite; a document's point made from several pages
    /// cites none when its words are on none of them. A section whose answer fails is left out
    /// and its labels reported; only when every section fails is the error
    /// thrown.
    func summarize(_ passages: [Passage], source: SummaryRequest.Source, language: Locale,
                   progress: (@Sendable (Double) -> Void)?) async throws -> Outcome {
        let planner = PassagePlanner(model: model)
        let budget = try await planner.budget(for: .summary)
        let planned = await planner.groups(passages, budget: budget)
        var groups = Self.sections(planned, size: Self.passagesPerSection(source))
        var limit = maximumPoints
        if source == .document {
            // A page at a time when there are at most twelve pages with
            // text. Nearly empty pages are passed over, unless every page
            // is: then they are read together, if there are twelve or fewer.
            let single = Self.sections(planned, size: 1)
            let full = single.filter { !Self.isNearlyEmpty($0) }
            let withText = Set(full.flatMap { $0 }.map(\.label)).count
            let pages = Set(passages.map(\.label)).count
            if withText <= Self.pageByPageUpTo, withText > 0 || pages <= Self.pageByPageUpTo {
                groups = full.isEmpty ? [single.flatMap { $0 }] : full
                limit = pointLimit(pages: max(withText, 1))
            }
        }
        let perGroup = groups.count == 1 ? limit : max(2, Int((Double(limit) / Double(groups.count)).rounded(.up)))
        var bySection: [[ModelSummaryPoint]] = []
        var unsummarised: [Int] = []
        var failure: (any Error)?
        for (index, group) in groups.enumerated() {
            try Task.checkCancellation()
            do {
                bySection.append(try await EngineSupport.splitting(group, planner: planner) { part in
                    let request = SummaryRequest(source: source, passages: part, language: language, maximumPoints: perGroup)
                    let answer = try await model.summarize(request)
                    return source == .document ? Self.grounded(answer, in: part) : Self.checked(answer, given: Set(part.map(\.label)))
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
        if points.count > limit, bySection.count <= limit {
            // Every section keeps its say. Summarising the points again
            // left whole sections out (QA (3), 2026-12-09: an 11-page
            // document's pages 6 to 10 had no point).
            points = Self.spread(bySection, maximum: limit)
        } else if points.count > limit {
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
    /// labels in order. Given one label, every point cites it, whatever the
    /// model wrote: it numbered a lease's points 1, 2, 3 (Video Engine,
    /// 2026-12-16).
    static func checked(_ points: [ModelSummaryPoint], given: Set<Int>) -> [ModelSummaryPoint] {
        var seen: Set<String> = []
        return points.compactMap { point in
            let text = EngineSupport.tidy(point.text)
            let labels = given.count == 1 ? Array(given) : Array(Set(point.labels).intersection(given)).sorted()
            guard !text.isEmpty, !labels.isEmpty, seen.insert(text.lowercased()).inserted else { return nil }
            return ModelSummaryPoint(text: text, labels: labels)
        }
    }

    /// A document's points from `part`, empty and repeated ones dropped,
    /// each citing the pages of `part` its words are on, the pages it names
    /// among them settling only a tie. Made from one page, a point cites it.
    ///
    /// A point whose words are on none of the pages is kept with no page if
    /// it names one of them, and dropped if it names none either. The model
    /// numbers its points in its own order (1, 2, 3 on Video Engine's
    /// lease), so in a section of pages 6 to 10 its numbers can name nothing
    /// shown: those points used to be dropped, and now their words decide
    /// (PM, 2026-12-16).
    static func grounded(_ points: [ModelSummaryPoint], in part: [Passage]) -> [ModelSummaryPoint] {
        let given = Set(part.map(\.label))
        let shown = PageGrounding.pages(of: part)
        var seen: Set<String> = []
        return points.compactMap { point in
            let text = EngineSupport.tidy(point.text)
            guard !text.isEmpty, seen.insert(text.lowercased()).inserted else { return nil }
            let named = Array(Set(point.labels).intersection(given)).sorted()
            let found = PageGrounding.numbers(for: text, among: shown, hint: named)
            guard !found.isEmpty || !named.isEmpty else { return nil }
            return ModelSummaryPoint(text: text, labels: found)
        }
    }
}
