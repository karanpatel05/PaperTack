import CoreGraphics
import Foundation
import PaperTackCore

extension LibraryStore {
    /// Opaque, in-session undo token. The complete stored row and related data
    /// protect against edits that do not increment the page revision (e.g. OCR).
    public struct NotebookPageChange: Sendable {
        public let page: Page
        public let isDeleted: Bool
        fileprivate let row: [String?]
        fileprivate let objects: [PageObject]
        fileprivate let recognition: PageRecognition?
        fileprivate let surroundingOrder: [String]
    }

    /// The size of every new notebook page: A4, in points.
    public static let notebookPageSize = CGSize(width: 595.28, height: 841.89)

    /// A new page of `template`, with `headings` written on it as ordinary
    /// text boxes in the same transaction, so the page never exists without
    /// them and undo, which restores the page with its objects, brings back
    /// exactly these.
    public func addNotebookPage(_ template: PageTemplate, to itemID: ItemID, after anchor: PageID?,
                                headings: [TextBox] = []) throws -> NotebookPageChange {
        try db.transaction {
            try requireActiveNotebook(itemID)
            let inserted = try insertPages([
                .init(sourceSize: Self.notebookPageSize, content: .template(template))
            ], into: itemID, after: anchor, assets: [])
            try writeHeadings(headings, on: inserted[0])
            // After the headings, so the undo token carries them.
            return try notebookPageChange(inserted[0], deleted: false)
        }
    }

    /// A new page made from a saved template, after `anchor`: its size,
    /// content, crop and rotation, and copies of its marks under new
    /// identities, in one transaction, so undo takes them away together. The
    /// page is an ordinary page; the template is not linked to it.
    public func addNotebookPage(fromTemplate templateID: SavedTemplateID, to itemID: ItemID,
                                after anchor: PageID?) throws -> NotebookPageChange {
        try db.transaction {
            try requireActiveNotebook(itemID)
            guard let template = try savedTemplate(templateID) else { throw StoreError.itemNotFound }
            for asset in template.assetIDs where try assetRecord(asset) == nil { throw StoreError.assetMissing(asset.sha256) }
            let inserted = try insertPages([
                .init(sourceSize: template.sourceSize, content: template.content, transform: template.transform)
            ], into: itemID, after: anchor, assets: [])
            let page = inserted[0]
            let timestamp = now()
            for (payload, key) in zip(template.objects, SortKey.evenlySpaced(count: template.objects.count)) {
                try upsertObjectRow(PageObject(pageID: page.id, zKey: key, payload: payload, modifiedAt: timestamp))
            }
            // Typed text from the template becomes findable on the page.
            try reindexTypedText(on: page)
            return try notebookPageChange(page, deleted: false)
        }
    }

    /// A new notebook and its first page of `template`, with that page's
    /// headings, in one transaction.
    public func createNotebook(named name: String, folderID: FolderID?, template: PageTemplate,
                               headings: [TextBox] = []) throws -> LibraryItem {
        try db.transaction {
            let item = try createItem(kind: .notebook, name: name, folderID: folderID,
                                      pages: [.init(sourceSize: Self.notebookPageSize, content: .template(template))],
                                      assets: [])
            if let first = try pages(of: item.id).first { try writeHeadings(headings, on: first) }
            return item
        }
    }

    /// One page of a notebook made from a ready-made document: its paper and
    /// the headings written on it.
    public struct DesignedPage: Sendable {
        public var template: PageTemplate
        public var headings: [TextBox]

        public init(template: PageTemplate, headings: [TextBox]) {
            self.template = template
            self.headings = headings
        }
    }

    /// A new notebook of several pages, each with its headings, in one
    /// transaction: the notebook a ready-made document (`DocumentTemplate`)
    /// makes. It exists whole or not at all, and it is an ordinary notebook.
    public func createNotebook(named name: String, folderID: FolderID?, pages designed: [DesignedPage]) throws -> LibraryItem {
        try db.transaction {
            let item = try createItem(kind: .notebook, name: name, folderID: folderID,
                                      pages: designed.map { .init(sourceSize: Self.notebookPageSize, content: .template($0.template)) },
                                      assets: [])
            for (page, design) in zip(try pages(of: item.id), designed) { try writeHeadings(design.headings, on: page) }
            return item
        }
    }

    /// Typed text like any other: editable, exported as real text, and
    /// findable. The caller owns the transaction.
    private func writeHeadings(_ headings: [TextBox], on page: Page) throws {
        guard !headings.isEmpty else { return }
        let timestamp = now()
        for (box, key) in zip(headings, SortKey.evenlySpaced(count: headings.count)) {
            try upsertObjectRow(PageObject(pageID: page.id, zKey: key, payload: .text(box), modifiedAt: timestamp))
        }
        try reindexTypedText(on: page)
    }

    /// Append a fresh sheet, not a duplicate of its writing. Checking the tail
    /// inside the transaction prevents two windows from appending from stale state.
    ///
    /// `headings` are written on the new sheet in the same transaction. A
    /// paper appends bare, as it always has; a document page is not a page
    /// without its labels, so its caller passes them.
    public func appendNotebookPage(matching expected: Page, headings: [TextBox] = []) throws -> NotebookPageChange {
        try db.transaction {
            try requireActiveNotebook(expected.itemID)
            guard try pages(of: expected.itemID).last == expected else { throw StoreError.notebookPageChanged }
            let template: PageTemplate
            if case .template(let paper) = expected.content { template = paper }
            else { template = .blank }
            let inserted = try insertPages([
                .init(sourceSize: expected.sourceSize, content: .template(template), transform: expected.transform)
            ], into: expected.itemID, after: expected.id, assets: [])
            try writeHeadings(headings, on: inserted[0])
            return try notebookPageChange(inserted[0], deleted: false)
        }
    }

    /// Toggles only the same content state that produced the token. A failure changes
    /// nothing, including when another window edited, moved or deleted a page.
    public func toggleNotebookPage(_ expected: NotebookPageChange) throws -> NotebookPageChange {
        try db.transaction {
            try requireActiveNotebook(expected.page.itemID)
            let current = try notebookPageChange(expected.page, deleted: expected.isDeleted)
            // Fully undone ink restores content but advances cache revisions/timestamps.
            // Keep every semantic field (including deletion identity), objects and OCR guarded.
            let semanticColumns = Array(0..<10) + [11, 13]
            guard semanticColumns.allSatisfy({ current.row[$0] == expected.row[$0] }),
                  current.objects == expected.objects,
                  current.recognition == expected.recognition,
                  current.surroundingOrder == expected.surroundingOrder else {
                throw StoreError.notebookPageChanged
            }
            if expected.isDeleted {
                try restorePages([DeletedPage(page: expected.page)])
            } else {
                _ = try deletePages([expected.page.id])
            }
            return try notebookPageChange(expected.page, deleted: !expected.isDeleted)
        }
    }

    private func requireActiveNotebook(_ id: ItemID) throws {
        guard let item = try item(id), item.kind == .notebook, !item.isDeleted else { throw StoreError.itemNotFound }
    }

    private func notebookPageChange(_ page: Page, deleted: Bool) throws -> NotebookPageChange {
        let rows = try db.query("""
            SELECT id, item_id, sort_key, source_width, source_height, content_kind,
                   asset_id, pdf_page_index, template, transform_json, revision,
                   created_at, modified_at, deleted_at FROM pages WHERE id = ?
            """, [.text(page.id.rawValue)]) { statement in
                (0..<14).map { statement.optionalText(Int32($0)) }
            }
        guard let row = rows.first, (row[13] != nil) == deleted else { throw StoreError.notebookPageChanged }
        let order = try pages(of: page.itemID).filter { $0.id != page.id }.map { "\($0.id.rawValue):\($0.sortKey)" }
        return NotebookPageChange(page: page, isDeleted: deleted, row: row,
                                  objects: try objects(on: page.id), recognition: try recognition(for: page.id),
                                  surroundingOrder: order)
    }
}
