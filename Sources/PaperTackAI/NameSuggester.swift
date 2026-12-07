import Foundation
import PaperTackCore

/// A folder a name suggestion may put a document in.
public struct FolderChoice: Hashable, Sendable {
    public let id: FolderID
    public let name: String

    public init(id: FolderID, name: String) {
        self.id = id
        self.name = name
    }
}

/// A name for a document, and where it might go: a suggestion for the person
/// to take or leave. Nothing is renamed, moved or labelled until they do,
/// through the store's own calls.
public struct NameSuggestion: Hashable, Sendable {
    public let title: String
    /// An existing folder, when one fits.
    public let folderID: FolderID?
    /// A colour label, when one fits.
    public let label: ItemColor?
}

/// Suggests a name after a scan or an import, from the document's first
/// pages (PM, 2026-12-04: free, wherever the document has text).
///
/// **No text, no suggestion:** a scan nobody has recognised gives nil, and
/// nothing is recognised just to name it. A suggested folder must be one of
/// those given, by name; a label one of `ItemColor`'s; anything else is left
/// out. A title must share a word with the document's own text, so it is
/// drawn from the page rather than made up.
///
/// **A title only** (2026-12-07). No colour label: a colour means what its
/// owner decided, and the model's picks were random. No folder: the model's
/// was right 13 times out of 21 at best and wrong 4, under the PM's bar of
/// about 80%. `folderID` and `label` stay in `NameSuggestion` for the
/// screens, and are always nil; `folders` is still taken, and unused.
public struct NameSuggester: Sendable {
    public let model: any DocumentLanguageModel
    /// The pages read for a name, at most.
    static let pagesRead = 3
    /// The longest title suggested, in characters.
    static let longestTitle = 80

    public init(model: any DocumentLanguageModel) {
        self.model = model
    }

    public func suggest(for document: DocumentText, currentName: String, folders: [FolderChoice],
                        language: Locale) async throws -> NameSuggestion? {
        try EngineSupport.checkLanguage(language, for: model)
        let passages = Array(PassagePlanner.passages(document).prefix(Self.pagesRead))
        guard !passages.isEmpty else { return nil }
        let planner = PassagePlanner(model: model)
        let budget = try await planner.budget(for: .naming)
        guard let first = await planner.groups(passages, budget: budget).first else { return nil }
        let request = NameRequest(passages: first, currentName: currentName, folders: folders.map(\.name),
                                  labels: ItemColor.allCases.map(\.rawValue), language: language)
        let raw = try await EngineSupport.splitting(first, planner: planner) { part in
            var shorter = request
            shorter.passages = part
            return [try await model.suggestName(shorter)]
        }.first
        guard let raw, let title = Self.title(raw.title, from: first) else { return nil }
        return NameSuggestion(title: title, folderID: nil, label: nil)
    }

    /// The title tidied for a file name, or nil when nothing is left of it or
    /// none of its words is in the text it was read from.
    static func title(_ raw: String, from passages: [Passage]) -> String? {
        var title = raw.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: " -")
        title = EngineSupport.tidy(title).trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’«».,;").union(.whitespaces))
        if title.count > longestTitle {
            let cut = title.prefix(longestTitle)
            title = String(cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut).trimmingCharacters(in: .whitespaces)
        }
        guard !title.isEmpty else { return nil }
        let text = Set(passages.flatMap { EngineSupport.words($0.text) })
        let shared = EngineSupport.words(title).filter { $0.count >= 3 || $0.contains(where: \.isNumber) }
        return shared.contains(where: text.contains) ? withAccents(title, from: passages) : nil
    }

    /// `title` with each word's accents as the page writes them. Apple's
    /// model dropped them ("Editions du Phare", "Lucia Fernandez", "Rio";
    /// QA, 2026-12-07). A word is changed only when the page writes it with
    /// accents the title lacks, in one way only, and never when the page also
    /// writes it as the title does; it keeps the title's capitals
    /// ("Panaderia" and the page's "PANADERÍA" give "Panadería"). No accent is
    /// added that the page does not have.
    /// A page's words, leaving out those inside an email or a web address:
    /// "lucia.fernandez@alameda.example" is no spelling of "Lucía Fernández"
    /// (QA (2), 2026-12-07: a card's email line kept its title unaccented).
    static func pageWordsOutsideAddresses(_ text: String) -> [Substring] {
        text.split(whereSeparator: \.isWhitespace).filter { token in
            !(token.contains("@") || token.contains("://") || token.lowercased().hasPrefix("www.")
              || token.range(of: #"\p{L}\.\p{L}"#, options: .regularExpression) != nil)
        }.flatMap { $0.split(whereSeparator: { !$0.isLetter }) }
    }

    static func withAccents(_ title: String, from passages: [Passage]) -> String {
        let fold = { (word: Substring) in word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }
        let pageWords = passages.flatMap { pageWordsOutsideAddresses($0.text) }
        let spelled = Set(pageWords.map { $0.lowercased() })
        // Each word's accented spellings on the page, by its folded form.
        var accented: [String: Set<String>] = [:]
        for word in pageWords where word.lowercased() != fold(word) {
            accented[fold(word), default: []].insert(word.lowercased())
        }
        var result = ""
        var word = ""
        func flush() {
            defer { word = "" }
            guard !word.isEmpty else { return }
            let lower = word.lowercased()
            guard !spelled.contains(lower), let spellings = accented[fold(Substring(word))], spellings.count == 1,
                  let page = spellings.first, page.count == word.count else { result += word; return }
            // The page's letters, in the title's capitals.
            result += String(zip(word, page).map { title, page -> String in
                title.isUppercase ? String(page).uppercased() : String(page)
            }.joined())
        }
        for character in title {
            if character.isLetter { word.append(character) } else { flush(); result.append(character) }
        }
        flush()
        return result
    }

    /// The given folder with exactly this name (case and spacing aside).
    static func folder(_ name: String?, in folders: [FolderChoice]) -> FolderID? {
        guard let name = name.map(EngineSupport.tidy), !name.isEmpty else { return nil }
        return folders.first { EngineSupport.tidy($0.name).compare(name, options: [.caseInsensitive]) == .orderedSame }?.id
    }

}
