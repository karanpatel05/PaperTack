import Foundation
import PaperTackCore
import PaperTackRender

/// A page an AI result points to: by its ID, so it still points right after
/// pages are reordered, cropped or added, and by the number it had when the
/// text was read, for showing.
public struct PageCitation: Hashable, Sendable {
    public let pageID: PageID
    public let number: Int

    public init(pageID: PageID, number: Int) {
        self.pageID = pageID
        self.number = number
    }
}

/// A document's words, page by page, as the AI engines read them: what
/// find reads (`PageRenderer.textLayout`), so a page's PDF text, its
/// recognised text where it has none, the text typed onto it and, by
/// default, its handwriting as read. Words under a redaction or an edit, and
/// outside a crop, are not there.
///
/// Read on demand and never stored.
public struct DocumentText: Sendable {
    public struct Page: Sendable {
        public let pageID: PageID
        /// 1 for the first page read.
        public let number: Int
        public let layout: PageTextLayout

        public init(pageID: PageID, number: Int, layout: PageTextLayout) {
            self.pageID = pageID
            self.number = number
            self.layout = layout
        }

        /// The page's words as a reader would copy them, a line per line.
        public var text: String { layout.text }
        public var citation: PageCitation { PageCitation(pageID: pageID, number: number) }
    }

    public var pages: [Page]

    public init(pages: [Page]) {
        self.pages = pages
    }

    /// Whether any page has a word on it.
    public var isEmpty: Bool { pages.allSatisfy { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    /// The page with this ID, if it was read.
    public func page(_ id: PageID) -> Page? { pages.first { $0.pageID == id } }

    /// Reads `pages` in order. A page that cannot be read (its original is
    /// not on this device, say) is left out, and the rest are read; the
    /// numbers stay the pages' places in `pages`.
    public static func read(_ pages: [PaperTackCore.Page], renderer: PageRenderer,
                            includingHandwriting: Bool = true) async throws -> DocumentText {
        let collected = Collected()
        try await renderer.textLayouts(for: pages, includingHandwriting: includingHandwriting) { id, result in
            if case .success(let layout) = result { await collected.add(id, layout) }
        }
        let layouts = await collected.layouts
        return DocumentText(pages: pages.enumerated().compactMap { index, page in
            layouts[page.id].map { Page(pageID: page.id, number: index + 1, layout: $0) }
        })
    }

    private actor Collected {
        var layouts: [PageID: PageTextLayout] = [:]
        func add(_ id: PageID, _ layout: PageTextLayout) { layouts[id] = layout }
    }
}
