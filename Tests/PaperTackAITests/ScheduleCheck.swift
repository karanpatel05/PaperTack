import Foundation
@testable import PaperTackAI

/// A first pass over a summary's points against a schedule's truth
/// (`EvaluationFixtures.schedules`): which items a point puts on a day that
/// is not theirs. A measure for the harness only; nothing in the app acts on
/// it, and every point is still printed to be read, since a summary can name
/// an item in words no key foresees.
///
/// How a point is read: it is cut into sentences, and a sentence into
/// clauses at commas. An item named in a clause that names one day is on
/// that day. In a clause with no day, the item takes the day named before it
/// when the sentence leads with its days ("On Monday the team reviews A, B
/// and C") and the day named after it when the days trail ("A le mardi, B
/// le mercredi"). Days named together ("14 and 15 June", "from 6 to 8
/// October") are one mention of all of them, and an item is right there if
/// any of them is its day.
enum ScheduleCheck {
    typealias Schedule = EvaluationFixtures.Schedule

    struct Misplaced: Equatable {
        /// The item's row on the page.
        let item: String
        /// The days' headings: where the point puts it, and where it is.
        let said: [String]
        let truth: [String]
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
    }

    /// Whether the point names one of the schedule's days or a time of day:
    /// the points the harness counts.
    static func namesADayOrATime(_ point: String, in schedule: Schedule) -> Bool {
        let text = datesWrittenOut(fold(point))
        return !SummaryCheck.times(in: point).isEmpty || !dayMentions(in: text, schedule).isEmpty
    }

    /// The items the point puts on a day that is not theirs.
    static func misplaced(_ point: String, in schedule: Schedule) -> [Misplaced] {
        var result: [Misplaced] = []
        for sentence in pieces(of: datesWrittenOut(fold(point)), cutAt: #"[.;!?](?:\s+|$)"#) {
            for found in misplaced(inSentence: sentence, schedule) where !result.contains(where: { $0.item == found.item }) {
                result.append(found)
            }
        }
        return result
    }

    // MARK: - Reading a sentence

    private struct DayMention {
        var start: Int
        var end: Int
        var days: Set<Int>
    }

    private struct ItemMention {
        let start: Int
        let line: String
        let days: Set<Int>
    }

    private static func misplaced(inSentence text: String, _ schedule: Schedule) -> [Misplaced] {
        let groups = dayMentions(in: text, schedule)
        let items = itemMentions(in: text, schedule)
        guard let firstGroup = groups.first, let firstItem = items.first else { return [] }
        let clauses = clauseStarts(in: text)
        func clause(of position: Int) -> Int { clauses.lastIndex(where: { $0 <= position }) ?? 0 }
        let sentenceLeads = firstGroup.start < firstItem.start
        var result: [Misplaced] = []
        for item in items {
            let index = clause(of: item.start)
            let here = groups.filter { clause(of: $0.start) == index }
            let group: DayMention?
            if here.count == 1 {
                group = here[0]
            } else if here.count > 1 {
                let firstHere = items.first(where: { clause(of: $0.start) == index })?.start ?? item.start
                if here[0].start < firstHere {
                    group = here.last(where: { $0.start < item.start }) ?? here[0]
                } else {
                    group = here.first(where: { $0.start > item.start }) ?? here[here.count - 1]
                }
            } else if sentenceLeads {
                group = groups.last(where: { $0.start < item.start })
            } else {
                group = groups.first(where: { $0.start > item.start })
            }
            guard let group, group.days.isDisjoint(with: item.days) else { continue }
            result.append(Misplaced(item: item.line, said: group.days.sorted().map { schedule.days[$0].heading },
                                    truth: item.days.sorted().map { schedule.days[$0].heading }))
        }
        return result
    }

    /// The days the text names, in order; days named together are one
    /// mention, and "from … to …" takes in the days between.
    private static func dayMentions(in text: String, _ schedule: Schedule) -> [DayMention] {
        var single: [DayMention] = []
        for index in schedule.days.indices {
            for name in schedule.names(of: index) {
                for range in ranges(of: "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b", in: text) {
                    single.append(DayMention(start: range.location, end: range.location + range.length, days: [index]))
                }
            }
        }
        single.sort { ($0.start, $0.end) < ($1.start, $1.end) }
        var groups: [DayMention] = []
        let together = #"^[\s,]*(?:(and|et|y|e|or|ou|o|&)|(to|through|until|au|al|a|hasta|jusqu'au|-|–))?\s*(?:(?:the|le|el|du|de|on|del)\s+)?$"#
        for mention in single {
            guard var last = groups.last else { groups.append(mention); continue }
            if mention.start < last.end {
                last.days.formUnion(mention.days)
                last.end = max(last.end, mention.end)
                groups[groups.count - 1] = last
                continue
            }
            let gap = (text as NSString).substring(with: NSRange(location: last.end, length: mention.start - last.end))
            guard let regex = try? NSRegularExpression(pattern: together),
                  let match = regex.firstMatch(in: gap, range: NSRange(location: 0, length: (gap as NSString).length)) else {
                groups.append(mention)
                continue
            }
            last.days.formUnion(mention.days)
            if match.range(at: 2).location != NSNotFound, let low = last.days.min(), let high = last.days.max() {
                last.days = Set(low...high)
            }
            last.end = mention.end
            groups[groups.count - 1] = last
        }
        return groups
    }

    /// The items the text names, in order: a key at the start of a word. An
    /// item on two days (someone who works both) is right on either.
    private static func itemMentions(in text: String, _ schedule: Schedule) -> [ItemMention] {
        var daysOfKey: [String: Set<Int>] = [:]
        for (index, day) in schedule.days.enumerated() {
            for item in day.items { for key in item.keys { daysOfKey[key, default: []].insert(index) } }
        }
        var found: [ItemMention] = []
        for day in schedule.days {
            for item in day.items {
                let starts = item.keys.flatMap { key in
                    ranges(of: "\\b" + NSRegularExpression.escapedPattern(for: key), in: text).map { ($0.location, key) }
                }
                guard let first = starts.min(by: { $0.0 < $1.0 }), !found.contains(where: { $0.start == first.0 }) else { continue }
                found.append(ItemMention(start: first.0, line: item.line, days: daysOfKey[first.1] ?? []))
            }
        }
        return found.sorted { $0.start < $1.start }
    }

    /// Where each clause of a sentence starts: after a comma or a colon, and
    /// at a word that turns to another day's part.
    private static func clauseStarts(in text: String) -> [Int] {
        let cut = #"[,:]\s*|\s(?:while|whereas|then|tandis que|alors que|puis|ensuite|mientras|luego|despues)\s"#
        return [0] + ranges(of: cut, in: text).map { $0.location + $0.length }
    }

    // MARK: - Text

    /// "14 and 15 June" as "14 june and 15 june", "9 y 10 de noviembre" as
    /// "9 de noviembre y 10 de noviembre", "June 14 and 15" as "june 14 and
    /// june 15": each day then reads as it is named alone.
    static func datesWrittenOut(_ folded: String) -> String {
        let joins = #"(\s+(?:and|et|y|e|to|through|until|au|al|a|hasta)\s+|\s*[-–]\s*)"#
        let ordinal = "(?:er|st|nd|rd|th)?"
        var text = folded
        for (pattern, template) in [
            (#"\b(\d{1,2})"# + ordinal + joins + #"(?:the\s+|el\s+|le\s+)?(\d{1,2})"# + ordinal + #"((?:\s+de)?\s+[a-z]+)"#, "$1$4$2$3$4"),
            (#"\b([a-z]+)\s+(\d{1,2})"# + ordinal + joins + #"(\d{1,2})"# + ordinal + #"\b"#, "$1 $2$3$1 $4"),
        ] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            text = regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template)
        }
        return text
    }

    private static func ranges(of pattern: String, in text: String) -> [NSRange] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map(\.range)
    }

    private static func pieces(of text: String, cutAt pattern: String) -> [String] {
        var result: [String] = []
        var start = 0
        let whole = text as NSString
        for range in ranges(of: pattern, in: text) {
            result.append(whole.substring(with: NSRange(location: start, length: range.location - start)))
            start = range.location + range.length
        }
        result.append(whole.substring(from: start))
        return result.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}
