import Foundation
import NaturalLanguage
import PaperTackCore
import PaperTackRender
import SwiftUI

/// Translate Page (owner, 2026-12-04: fully on the device): a page's own
/// words, translated on the device by Apple's Translation framework
/// (`TranslationSession`), in a screen of our own (`PageTranslationSheet`).
/// Nothing is sent anywhere: the system's own translation sheet, which can
/// send the text to Apple, is not used. A language that is not on the device
/// yet is downloaded through the system's own prompt first.
///
/// The words are the ones the reading view shows: the PDF's own, recognised
/// text, typed boxes, and a notebook's handwriting once it has been read.
/// Nothing is read off the page here.
///
/// `TranslationSession` needs iOS 18 or macOS 15. On an older system the menu
/// item is not there at all, iOS 17.4–17.x included (owner, 2026-12-04).
enum PageTranslation {
    /// What the title menu opens: the page's words, or none to say so.
    struct Request: Identifiable, Equatable {
        let id = UUID()
        let text: String
    }

    static var isAvailable: Bool {
        if #available(iOS 18, macOS 15, *) { return true }
        return false
    }

    /// The page's blocks as one text: headings and paragraphs, a blank line
    /// between them, the empty ones left out.
    static func text(from blocks: [ReflowBlock]) -> String {
        blocks.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    /// The text's paragraphs, translated one by one so the page keeps them.
    static func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// The language most of the text is in, read on the device
    /// (`NLLanguageRecognizer`); nil when it cannot tell.
    static func detectedLanguage(of text: String) -> Locale.Language? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage, language != .undetermined else { return nil }
        return Locale.Language(identifier: language.rawValue)
    }

    /// What to translate into at first: the app's own language when the page
    /// is in another, otherwise the first of English, French and Spanish
    /// that the page is not in.
    static func defaultTarget(source: Locale.Language?, interface: Locale.Language) -> Locale.Language {
        let candidates = [interface] + ["en", "fr", "es"].map(Locale.Language.init(identifier:))
        return candidates.first { !sameLanguage($0, source) } ?? Locale.Language(identifier: "en")
    }

    /// Whether two languages are the same language, whatever their region.
    static func sameLanguage(_ a: Locale.Language?, _ b: Locale.Language?) -> Bool {
        guard let a, let b else { return false }
        return a.languageCode == b.languageCode
    }

    /// Languages to offer: English, French and Spanish first, then the others
    /// the system offers, in the order of their names; each language once.
    /// Of a language's variants, the reader's own region's, else the plain
    /// language, else the first the system lists. The Mac lists English as
    /// "en-GB" before "en" (2026-12-07): keeping the first asked a US reader
    /// to download British English.
    static func ordered(_ languages: [Locale.Language], region: Locale.Region? = Locale.current.region,
                        names: (Locale.Language) -> String) -> [Locale.Language] {
        func code(_ language: Locale.Language) -> String { language.languageCode?.identifier ?? language.minimalIdentifier }
        var codes: [String] = []
        var variants: [String: [Locale.Language]] = [:]
        for language in languages {
            if variants[code(language)] == nil { codes.append(code(language)) }
            variants[code(language), default: []].append(language)
        }
        let unique: [Locale.Language] = codes.compactMap { code in
            guard let options = variants[code] else { return nil }
            return options.first { region != nil && $0.region == region } ?? options.first { $0.region == nil } ?? options.first
        }
        let first = ["en", "fr", "es"].compactMap { code in unique.first { $0.languageCode?.identifier == code } }
        let rest = unique.filter { language in !first.contains { sameLanguage($0, language) } }
            .sorted { names($0).localizedStandardCompare(names($1)) == .orderedAscending }
        return first + rest
    }

    /// A language's name in the app's language: "French", "Français".
    static func name(of language: Locale.Language) -> String {
        let code = language.languageCode?.identifier ?? language.minimalIdentifier
        return Locale.current.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }

    /// Reads `page`'s words, as the reading view does. A page that cannot be
    /// read gives no words, which the menu reports the same way.
    @MainActor static func request(for page: Page, in model: DocumentModel) async -> Request {
        guard let renderer = model.session.environment?.renderer else { return Request(text: "") }
        let box = TextBox()
        try? await renderer.textLayouts(for: [page], includingHandwriting: model.item?.kind == .notebook) { _, result in
            if case .success(let layout) = result {
                await box.set(text(from: Reflow.blocks(from: layout, geometry: page.geometry)))
            }
        }
        return Request(text: await box.text)
    }

    private actor TextBox {
        var text = ""
        func set(_ value: String) { text = value }
    }
}

/// Shows the translation screen for a request with words, and says so when
/// the page has none.
struct PageTranslationPresenter: ViewModifier {
    @Binding var request: PageTranslation.Request?

    private var withWords: Binding<PageTranslation.Request?> {
        Binding(get: { request.flatMap { $0.text.isEmpty ? nil : $0 } }, set: { if $0 == nil { request = nil } })
    }

    private var hasNone: Binding<Bool> {
        Binding(get: { request?.text.isEmpty ?? false }, set: { if !$0 { request = nil } })
    }

    @ViewBuilder func body(content: Content) -> some View {
        let shown = content.alert(L10n.translatePageNoText, isPresented: hasNone) {
            Button(L10n.ok, role: .cancel) {}
        }
        if #available(iOS 18, macOS 15, *) {
            shown.sheet(item: withWords) { request in PageTranslationSheet(text: request.text) }
        } else {
            shown
        }
    }
}
