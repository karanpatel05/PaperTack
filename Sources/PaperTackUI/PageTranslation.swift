import PaperTackCore
import PaperTackRender
import SwiftUI
#if canImport(Translation)
import Translation
#endif

/// Translate Page (PM, 2026-12-04; free): a page's own words handed to the
/// system's translation sheet, which translates on the device between the
/// languages it offers (English, French and Spanish among them). The words
/// are the ones the reading view shows: the PDF's own, recognised text, typed
/// boxes, and a notebook's handwriting once it has been read. Nothing is read
/// off the page here.
///
/// The sheet is Apple's Translation framework (iOS 17.4, macOS 14.4). On an
/// older system the menu item is not there at all.
enum PageTranslation {
    /// What the title menu opens: the page's words, or none to say so.
    struct Request: Identifiable, Equatable {
        let id = UUID()
        let text: String
    }

    static var isAvailable: Bool {
        if #available(iOS 17.4, macOS 14.4, *) { return true }
        return false
    }

    /// The page's blocks as one text: headings and paragraphs, a blank line
    /// between them, the empty ones left out.
    static func text(from blocks: [ReflowBlock]) -> String {
        blocks.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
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

/// Shows the system's translation sheet for a request with words, and says
/// so when the page has none.
struct PageTranslationPresenter: ViewModifier {
    @Binding var request: PageTranslation.Request?

    private var hasWords: Binding<Bool> {
        Binding(get: { request.map { !$0.text.isEmpty } ?? false }, set: { if !$0 { request = nil } })
    }

    private var hasNone: Binding<Bool> {
        Binding(get: { request?.text.isEmpty ?? false }, set: { if !$0 { request = nil } })
    }

    @ViewBuilder func body(content: Content) -> some View {
        let shown = content.alert(L10n.translatePageNoText, isPresented: hasNone) {
            Button(L10n.ok, role: .cancel) {}
        }
        #if canImport(Translation)
        if #available(iOS 17.4, macOS 14.4, *) {
            shown.translationPresentation(isPresented: hasWords, text: request?.text ?? "")
        } else {
            shown
        }
        #else
        shown
        #endif
    }
}
