import Foundation
import NaturalLanguage

/// The language a paper is written in, as the device tells it from the
/// pages' own words. The engines are asked in the app's language (English,
/// French or Spanish), which need not be the paper's: a French receipt in an
/// app set to English.
enum PaperLanguage {
    /// The languages Key Details' words and checks are written for.
    static let checked: Set<String> = ["en", "fr", "es"]

    /// How sure the device must be of a paper's language before a page is
    /// read in it and not in the language asked for.
    static let sure = 0.5

    struct Reading: Equatable {
        /// The likeliest language's code ("fr"); nil when the device cannot
        /// tell at all.
        let top: String?
        /// How likely the device holds it, 0 to 1.
        let chance: Double
        /// How likely the text is in one of the checked languages: their
        /// chances together.
        let checkedShare: Double
    }

    static func read(_ text: String) -> Reading {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 6)
        let top = hypotheses.max { $0.value < $1.value }
        let share = hypotheses.filter { checked.contains($0.key.rawValue) }.reduce(0) { $0 + $1.value }
        return Reading(top: top?.key.rawValue, chance: top?.value ?? 0, checkedShare: share)
    }

    static func read(_ pages: [DocumentText.Page]) -> Reading {
        read(pages.map(\.layout.text).joined(separator: "\n"))
    }

    /// The language a page's amounts and dates are read in: the paper's own
    /// when the device is sure of it and it is another of the checked
    /// languages than the one asked for; else the language asked for, as it
    /// is, with its region ("en_US" reads 04/05 month first). "1.234" is
    /// 1234 on a Spanish invoice whatever language the app is in: read the
    /// English way it looked smaller than "950,00", and the check that
    /// drops a total with a larger one after it did not fire.
    static func locale(for reading: Reading, asked: Locale) -> Locale {
        guard let top = reading.top, checked.contains(top), reading.chance >= sure,
              top != asked.language.languageCode?.identifier else { return asked }
        return Locale(identifier: top)
    }
}
