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
/// **Spans are cut to their runs of capitalised words.** The tagger
/// sometimes runs a name into the next word ("Sevilla para"), or joins two
/// names over the small word between them ("Banco Santander de Sevilla",
/// "Bilbao con Iberia"; QA, 2026-12-04), and painting over a word that is
/// not a name would be wrong. A run that is only a common word that opens
/// sentences ("Nuestro", "Notre", "Our") is no name either.
///
/// **The tagger's assets are asked for first** (`prepare`). iOS 27.0, not
/// yet released, lists name tagging only once its assets have been asked for
/// in the process, and a simulator that had never used it read no names at
/// all (QA, 2026-12-04; probed 2026-12-07). Whether it then reads names is
/// checked (`readsNames`), and when it does not, a page must not look as
/// though it has none.
public enum PersonalDetailFinder {
    /// A sentence with three known names, for the check.
    static let probe = "Maria Thompson met David Chen in Chicago."

    /// Asks the system for the tagger's name assets in `languages`
    /// (downloaded on first use where they are not on the device yet), then
    /// says whether it reads names. Call before tagging.
    public static func prepare(_ languages: [NLLanguage] = [.english, .french, .spanish]) async -> Bool {
        for language in languages {
            _ = try? await NLTagger.requestAssets(for: language, tagScheme: .nameType)
        }
        return readsNames()
    }

    /// Whether the tagger reads names on this system now: the probe sentence,
    /// read in English. When it finds none, Find & Redact says names could
    /// not be checked rather than that there are none.
    public static func readsNames() -> Bool {
        !tagged(probe, as: .english, kinds: [.personalName]).isEmpty
    }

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
            guard let kind = tag.flatMap(kind(of:)), kinds.contains(kind) else { return true }
            for piece in pieces(range, in: text) {
                let utf16 = NSRange(piece, in: text)
                found.append(PersonalDetail(kind: kind, range: utf16.location..<(utf16.location + utf16.length),
                                            text: String(text[piece])))
            }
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

    /// `range` cut into its runs of capitalised words: a word that does not
    /// begin with a capital ends a name, at either end or between two. A run
    /// of one common word that opens sentences is dropped.
    static func pieces(_ range: Range<String.Index>, in text: String) -> [Range<String.Index>] {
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
        var runs: [[Range<String.Index>]] = [[]]
        for word in words {
            if capitalised(word) { runs[runs.count - 1].append(word) } else if !runs[runs.count - 1].isEmpty { runs.append([]) }
        }
        return runs.filter { run in
            guard let first = run.first else { return false }
            guard run.count == 1 else { return true }
            let letters = text[first].filter(\.isLetter).lowercased().folding(options: .diacriticInsensitive, locale: nil)
            return !commonOpeners.contains(letters)
        }.map { $0[0].lowerBound..<$0[$0.count - 1].upperBound }
    }

    /// Words that open sentences and are no name on their own, in English,
    /// French and Spanish: articles, possessives, demonstratives, pronouns,
    /// greetings, days relative to today; without accents, as find's text
    /// has them. A capital is all the tagger has to go on, so a sentence's
    /// first word is sometimes taken for a name.
    static let commonOpeners: Set<String> = [
        "the", "a", "an", "our", "my", "your", "his", "her", "its", "their", "this", "that", "these", "those",
        "we", "you", "he", "she", "it", "they", "i", "dear", "please", "thanks", "hello", "hi", "yes",
        "today", "tomorrow", "yesterday",
        "le", "la", "les", "un", "une", "des", "du", "notre", "nos", "mon", "ma", "mes", "ton", "ta", "tes",
        "son", "sa", "ses", "votre", "vos", "leur", "leurs", "ce", "cet", "cette", "ces", "nous", "vous", "il",
        "elle", "ils", "elles", "je", "merci", "bonjour", "cher", "chere", "oui", "demain", "hier",
        "el", "los", "las", "una", "unos", "unas", "nuestro", "nuestra", "nuestros", "nuestras", "mi", "mis",
        "tu", "tus", "su", "sus", "este", "esta", "estos", "estas", "ese", "esa", "esos", "esas", "nosotros",
        "nosotras", "usted", "ustedes", "ella", "ellos", "ellas", "yo", "gracias", "hola", "querido",
        "querida", "si", "hoy", "manana", "ayer",
    ]
}
