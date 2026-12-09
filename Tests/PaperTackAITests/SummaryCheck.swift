import Foundation
@testable import PaperTackAI

/// A measure for the evaluation harness, never used by the app: whether a
/// summary point puts a time or a day with the wrong item.
///
/// Every value in a point can be on the page and the point still be wrong:
/// the autumn planning on Friday where the plan has it on Thursday (PM, from
/// the App Store screenshots, 2026-12-07). This was tried as a check in the
/// engine (`688c989`, `278198d`) and taken out again (PM, 2026-12-09): with
/// Apple's model on 48 documents QA (3) found 134 of 135 points with a time
/// or a day right, the check removed none and kept the one wrong one, and on
/// unseen scripted cases it still left out right points. The harness counts
/// what it flags so the rate can be seen if the model changes.
///
/// A point is flagged only on clear evidence: the text has that item on a
/// line of its own (at least two shared words), that line carries a time or
/// a day, and it is not the point's. A day heading in a schedule ("Friday 19
/// March") covers the rows below it, up to the next heading. A time or day
/// on the line a sentence wraps from or onto can bear a point out, never
/// contradict it. "4:30 p. m." and "16:30" are the same time.
enum SummaryCheck {
    /// Whether no time or day in `point` is contradicted by `passages`.
    static func holds(_ point: String, in passages: [Passage]) -> Bool {
        let lines = passages.flatMap { Self.lines(of: $0.text) }
        for part in parts(of: point) {
            let times = Self.times(in: part), days = Self.days(in: part)
            guard !times.isEmpty || !days.isEmpty else { continue }
            let words = Self.words(in: part)
            guard !words.isEmpty else { continue }
            // Where the text has this item: the lines that share the most
            // of its words, and at least two of them (or its only one).
            let shared = lines.map { $0.words.intersection(words).count }
            guard let most = shared.max(), most >= min(2, words.count) else { continue }
            let found = lines.indices.filter { shared[$0] == most }.map { lines[$0] }
            // Only a time or a day of the item's own line is evidence
            // against the point; one borrowed from a wrapped line can bear
            // the point out, never contradict it.
            if found.contains(where: { !$0.times.isEmpty }) {
                for time in times where !found.contains(where: { $0.nearbyTimes.contains { ($0 - time) % 720 == 0 } }) { return false }
            }
            if found.contains(where: { !$0.days.isEmpty }) {
                for day in days where !found.contains(where: { $0.nearbyDays.contains(day) }) { return false }
            }
        }
        return true
    }

    /// A line of the text with its words, its own times and days (a day
    /// heading's too), and those nearby: its own and those on the lines its
    /// sentence wraps from or onto.
    struct Line {
        let times: Set<Int>
        let days: Set<Int>
        let nearbyTimes: Set<Int>
        let nearbyDays: Set<Int>
        let words: Set<String>
    }

    static func lines(of text: String) -> [Line] {
        struct Raw { let times: Set<Int>, days: Set<Int>, words: Set<String>, startsWithATime: Bool, endsASentence: Bool, isHeading: Bool }
        var raw: [Raw] = []
        var heading: Set<Int> = []
        for piece in text.split(whereSeparator: \.isNewline) {
            let line = String(piece)
            let days = Self.days(in: line)
            let words = Self.words(in: line)
            // A line that is a day and little else heads the lines below it.
            let isHeading = !days.isEmpty && (words.isEmpty || line.split(separator: " ").count <= 4)
            if isHeading { heading = days }
            raw.append(Raw(times: times(in: line), days: days.union(heading), words: words,
                           startsWithATime: line.range(of: #"^\s*\d{1,2}\s?(?::\d{2}|h)"#, options: .regularExpression) != nil,
                           endsASentence: line.range(of: #"[.!?]\s*$"#, options: .regularExpression) != nil, isHeading: isHeading))
        }
        // A schedule's row starts with its time and stands alone. Any other
        // line may be a sentence wrapped from the line before or onto the
        // next ("…leaves the office car park on" / "Thursday at 8:15 and…"),
        // unless the line before it, or the line itself, ends its sentence.
        // A day's heading is no part of a sentence: the row above it does
        // not take the next day from it (QA (3), 2026-12-09: Thursday's
        // supper counted as Friday's too).
        return raw.indices.map { index in
            var times = raw[index].times, days = raw[index].days
            if index + 1 < raw.count, !raw[index + 1].startsWithATime, !raw[index + 1].isHeading, !raw[index].endsASentence {
                times.formUnion(raw[index + 1].times)
                days.formUnion(raw[index + 1].days)
            }
            if index > 0, !raw[index].startsWithATime, !raw[index].isHeading, !raw[index - 1].endsASentence {
                times.formUnion(raw[index - 1].times)
                days.formUnion(raw[index - 1].days)
            }
            return Line(times: raw[index].times, days: raw[index].days, nearbyTimes: times, nearbyDays: days, words: raw[index].words)
        }
    }

    /// A point cut where its items are joined: commas, semicolons and "and",
    /// "et", "y", "puis", "then".
    static func parts(of point: String) -> [String] {
        let marked = point.replacingOccurrences(of: #"\s(?:and|et|y|puis|then|luego)\s"#, with: ",", options: .regularExpression)
        return marked.split(whereSeparator: { ",;".contains($0) }).map(String.init)
    }

    /// Times as minutes past midnight: "9:30", "10:00", "10 h", "9 h 30", "14h".
    static func times(in text: String) -> Set<Int> {
        let ns = text as NSString
        // "10:00", or "10 h" / "9 h 30" / "14h" with no letter after ("2 hours" is no time).
        let pattern = #"(?<![\d,.])(\d{1,2})\s?(?::(\d{2})|h(?:\s?(\d{2}))?)(?!\p{L}|\d|[.,]\d)"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        var found: Set<Int> = []
        for match in expression.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let hour = Int(ns.substring(with: match.range(at: 1))) ?? 99
            let minuteRange = match.range(at: 2).location != NSNotFound ? match.range(at: 2) : match.range(at: 3)
            let minute = minuteRange.location == NSNotFound ? 0 : Int(ns.substring(with: minuteRange)) ?? 99
            if hour < 24, minute < 60 { found.insert(hour * 60 + minute) }
        }
        return found
    }

    /// The days of the week named, Monday 1 to Sunday 7, in English, French
    /// and Spanish.
    static func days(in text: String) -> Set<Int> {
        let names: [[String]] = [["monday", "lundi", "lunes"], ["tuesday", "mardi", "martes"],
                                 ["wednesday", "mercredi", "miercoles"], ["thursday", "jeudi", "jueves"],
                                 ["friday", "vendredi", "viernes"], ["saturday", "samedi", "sabado"],
                                 ["sunday", "dimanche", "domingo"]]
        let words = Set(EngineSupport.words(text))
        return Set(names.enumerated().compactMap { index, forms in forms.contains(where: words.contains) ? index + 1 : nil })
    }

    /// The words that say what an item is: four letters or more, cut to
    /// their first five so "arriving" meets "arrive"; days, months and common
    /// words left out.
    static func words(in text: String) -> Set<String> {
        let ignored: Set<String> = [
            "with", "from", "that", "this", "will", "then", "after", "before", "includes", "include", "including",
            "morning", "afternoon", "evening", "march", "april", "avec", "dans", "pour", "puis", "apres", "avant",
            "matin", "soir", "mars", "avril", "comprend", "programme", "para", "como", "luego", "despues", "antes",
            "manana", "tarde", "noche", "marzo", "abril", "incluye", "programa", "schedule",
        ]
        let dayNames = days(in: text).isEmpty ? [] : Set(["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
                                                         "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche",
                                                         "lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo"])
        return Set(EngineSupport.words(text).filter { word in
            word.count >= 4 && !word.allSatisfy(\.isNumber) && !ignored.contains(word) && !dayNames.contains(word)
        }.map { String($0.prefix(5)) })
    }
}
