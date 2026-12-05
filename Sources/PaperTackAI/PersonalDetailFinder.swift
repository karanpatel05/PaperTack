import Foundation
import NaturalLanguage
import PaperTackCore

/// What `PersonalDetailFinder` finds.
public enum PersonalDetailKind: String, CaseIterable, Sendable {
    case personalName, place, organization
}

/// A name, place or organisation in a text, as a UTF-16 range of it.
public struct PersonalDetail: Hashable, Sendable {
    public var kind: PersonalDetailKind
    public var range: Range<Int>
    public var text: String
}

/// People's names, places and organisations, for Find & Redact, with Apple's
/// NaturalLanguage tagger (`NLTagger`, `.nameType`): on the device, on every
/// system the app runs on, with no Apple Intelligence and no model download.
///
/// **Two readings, joined.** The tagger has name tagging for some languages
/// only (on macOS 26 English and French, and not Spanish), and its English
/// reading finds names in other languages' text too, some that the language's
/// own reading misses. So a page is read in its own language where the tagger
/// has one, and in English as well, and what either finds is offered. For
/// redaction that is the right trade: every match is shown before anything is
/// applied, and a name missed stays readable in the file.
///
/// **Spans are trimmed** to their capitalised words at each end: the tagger
/// sometimes runs a name into the next word ("Sevilla para"), and painting
/// over a word that is not a name would be wrong.
public enum PersonalDetailFinder {
    /// The details of `kinds` in `text`, in order. `language` is the text's,
    /// worked out from the text when not given.
    public static func details(in text: String, kinds: Set<PersonalDetailKind>,
                               language: NLLanguage? = nil) -> [PersonalDetail] {
        guard !kinds.isEmpty, !text.isEmpty else { return [] }
        let detected = language ?? NLLanguageRecognizer.dominantLanguage(for: text)
        var readings: [NLLanguage] = []
        if let detected, detected != .english, tagsNames(in: detected) { readings.append(detected) }
        readings.append(.english)
        var found: [PersonalDetail] = []
        for reading in readings {
            for detail in tagged(text, as: reading, kinds: kinds) where !found.contains(detail) {
                found.append(detail)
            }
        }
        return found.sorted { ($0.range.lowerBound, $0.range.upperBound) < ($1.range.lowerBound, $1.range.upperBound) }
    }

    /// The same on a page's search text, as ranges of its `folded` text, for
    /// find to paint. Names need their capitals, so `cased` is what is read.
    public static func ranges(in search: PageSearchText, kinds: Set<PersonalDetailKind>) -> [Range<Int>] {
        details(in: search.cased, kinds: kinds).map { search.foldedRange(ofCased: $0.range) }
    }

    /// Whether the tagger has name tagging for `language` on this system.
    public static func tagsNames(in language: NLLanguage) -> Bool {
        NLTagger.availableTagSchemes(for: .word, language: language).contains(.nameType)
    }

    static func tagged(_ text: String, as language: NLLanguage, kinds: Set<PersonalDetailKind>) -> [PersonalDetail] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        tagger.setLanguage(language, range: text.startIndex..<text.endIndex)
        var found: [PersonalDetail] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            guard let kind = tag.flatMap(kind(of:)), kinds.contains(kind),
                  let trimmed = trimmed(range, in: text) else { return true }
            let utf16 = NSRange(trimmed, in: text)
            found.append(PersonalDetail(kind: kind, range: utf16.location..<(utf16.location + utf16.length),
                                        text: String(text[trimmed])))
            return true
        }
        return found
    }

    private static func kind(of tag: NLTag) -> PersonalDetailKind? {
        switch tag {
        case .personalName: .personalName
        case .placeName: .place
        case .organizationName: .organization
        default: nil
        }
    }

    /// `range` without the words at either end that do not begin with a
    /// capital; nil when none does.
    static func trimmed(_ range: Range<String.Index>, in text: String) -> Range<String.Index>? {
        var words: [Range<String.Index>] = []
        var start: String.Index?
        var index = range.lowerBound
        while index < range.upperBound {
            if text[index].isWhitespace {
                if let begun = start { words.append(begun..<index); start = nil }
            } else if start == nil {
                start = index
            }
            index = text.index(after: index)
        }
        if let begun = start { words.append(begun..<range.upperBound) }
        func capitalised(_ word: Range<String.Index>) -> Bool {
            text[word].first(where: \.isLetter)?.isUppercase ?? false
        }
        guard let first = words.firstIndex(where: capitalised), let last = words.lastIndex(where: capitalised) else { return nil }
        return words[first].lowerBound..<words[last].upperBound
    }
}
