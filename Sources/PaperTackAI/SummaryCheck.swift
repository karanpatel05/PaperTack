import Foundation

/// Whether a summary point keeps each time and day with its own item.
///
/// Every value in a point can be on the page and the point still be wrong:
/// "lunch at 12:00, and a wrap-up at 14:00" where the plan has lunch and the
/// wrap-up at 12:00 and the coach back at 14:00, or the autumn planning on
/// Friday where the plan has it on Thursday (PM, from the App Store
/// screenshots, 2026-12-07). So each part of a point that gives a time or a
/// day must find a line of the text with that time or under that day which
/// shares a word with that part. A day heading in a schedule ("Friday 19
/// March") covers the lines below it. A part with no word to compare is not
/// judged; neither is a point with no time or day.
enum SummaryCheck {
    /// Whether every time and day in `point` sits with its item in `passages`.
    static func holds(_ point: String, in passages: [Passage]) -> Bool {
        let lines = passages.flatMap { Self.lines(of: $0.text) }
        for part in parts(of: point) {
            let times = Self.times(in: part), days = Self.days(in: part)
            guard !times.isEmpty || !days.isEmpty else { continue }
            let words = Self.words(in: part)
            guard !words.isEmpty else { continue }
            for time in times where !lines.contains(where: { $0.times.contains(time) && !$0.words.isDisjoint(with: words) }) {
                return false
            }
            for day in days where !lines.contains(where: { $0.days.contains(day) && !$0.words.isDisjoint(with: words) }) {
                return false
            }
        }
        return true
    }

    struct Line {
        let times: Set<Int>
        let days: Set<Int>
        let words: Set<String>
    }

    /// The text's lines (and sentences), each with its times, its days (its
    /// own, or the heading's above it) and its words.
    static func lines(of text: String) -> [Line] {
        var result: [Line] = []
        var heading: Set<Int> = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            let days = Self.days(in: line)
            let words = Self.words(in: line)
            // A line that is a day and little else heads the lines below it.
            if !days.isEmpty, words.isEmpty || line.split(separator: " ").count <= 4 { heading = days }
            for sentence in line.split(whereSeparator: { ".;".contains($0) }) {
                let text = String(sentence)
                result.append(Line(times: times(in: text), days: Self.days(in: text).union(heading), words: Self.words(in: text)))
            }
        }
        return result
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
