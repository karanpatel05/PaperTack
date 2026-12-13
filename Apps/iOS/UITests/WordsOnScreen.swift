import UIKit
import Vision
import XCTest

/// Reads the words in a picture of the screen, as a person sees them. Xcode's
/// clipped-text audit passes a word broken in the middle ("Synchronisatio" /
/// "n iCloud"): a wrapped line is not "clipped" (memory
/// `ui-test-audit-blind-spots`). A word that is whole on one line of the
/// picture is neither broken nor cut off at an edge.
enum WordsOnScreen {
    /// The lines of text in `image`, top to bottom. No language correction:
    /// a corrected reading would mend the very break being looked for.
    static func lines(in image: UIImage) throws -> [String] {
        guard let picture = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US", "fr-FR", "es-ES"]
        try VNImageRequestHandler(cgImage: picture).perform([request])
        return (request.results ?? [])
            .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            .compactMap { $0.topCandidates(1).first?.string }
    }

    /// A word as it is compared: its letters and digits, no case or accents,
    /// and Cyrillic or Greek letters that look like Latin ones read as those.
    static func plain(_ word: String) -> String {
        String(word.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map { lookalikes[Character($0)] ?? Character($0) })
    }

    /// Vision has read Latin letters as their Cyrillic twins even with only
    /// English, French and Spanish asked for ("Copy" as "Соpy", whole on its
    /// line, on the 13-inch at the largest size, 2026-12-12). A broken word is
    /// still on two lines, so this never passes a break.
    private static let lookalikes: [Character: Character] = [
        "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "у": "y", "х": "x", "і": "l", "ј": "j", "ѕ": "s",
        "α": "a", "ο": "o", "ρ": "p", "ι": "l", "κ": "k", "ν": "v",
        // A capital I, a small l and a 1 can look alike in the app's font:
        // "No, I’ll use my finger", whole on its line, was read as
        // "No, l'Il use my finger" (13-inch, 2026-12-13). Read as one letter.
        "i": "l", "1": "l",
    ]

    /// Whether `word` is somewhere in `line`, both plain. In a word of six
    /// letters or more one letter may be read wrongly ("Favoritos" read as
    /// "ravoritos" at the default size), but none may be missing: a word
    /// broken as "recientement" / "e" is a letter short on its line.
    static func holds(_ line: String, _ word: String) -> Bool {
        if line.contains(word) { return true }
        let letters = Array(word), read = Array(line)
        guard letters.count >= 6, read.count >= letters.count else { return false }
        return (0...(read.count - letters.count)).contains { start in
            zip(letters, read[start..<(start + letters.count)]).filter { $0 != $1 }.count <= 1
        }
    }

    /// The words of `label` that are on no single line of `lines` whole. A
    /// line is compared without its spaces, which a reading can drop ("Tous
    /// les" read as "Tousles"); a broken word is on two lines either way.
    static func notWhole(_ label: String, in lines: [String]) -> [String] {
        let seen = lines.map(plain)
        return label.split(whereSeparator: \.isWhitespace).map(String.init)
            .filter { word in !plain(word).isEmpty && !seen.contains { holds($0, plain(word)) } }
    }
}

extension XCUIElement {
    /// The words of `texts` that this element's own picture doesn't show
    /// whole on one line, with what was read, for the failure's message.
    @MainActor func wordsNotWhole(of texts: [String]) throws -> (missing: [String], read: [String]) {
        let read = try WordsOnScreen.lines(in: screenshot().image)
        return (texts.flatMap { WordsOnScreen.notWhole($0, in: read) }, read)
    }
}
