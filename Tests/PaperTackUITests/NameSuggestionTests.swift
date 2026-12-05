import Foundation
import PaperTackCore
import Testing
@testable import PaperTackAI
@testable import PaperTackUI

/// What the smart-name bar offers for the engine's suggestion: a new name,
/// and a folder or label only where it changes something.
@Suite struct NameSuggestionTests {
    let receipts = PaperTackCore.Folder(name: "Receipts", createdAt: .now, modifiedAt: .now)
    let work = PaperTackCore.Folder(name: "Work", createdAt: .now, modifiedAt: .now)

    func item(_ name: String, folder: FolderID? = nil, label: ItemColor? = nil) -> PaperTackCore.LibraryItem {
        PaperTackCore.LibraryItem(kind: .document, name: name, folderID: folder, colorLabel: label, createdAt: .now, modifiedAt: .now)
    }

    @Test func aNewNameIsOfferedWithTheFolderAndLabel() {
        let suggestion = NameSuggestion(title: "Invoice 2041 - Northwind Joinery", folderID: receipts.id, label: .green)
        let offer = NameSuggestions.offer(for: suggestion, item: item("scan_0012"), folders: [work, receipts])
        #expect(offer == NameSuggestions.Offer(title: "Invoice 2041 - Northwind Joinery",
                                               folder: .init(id: receipts.id, name: "Receipts"), label: .green))
    }

    @Test func theNameItAlreadyHasIsNoOffer() {
        let suggestion = NameSuggestion(title: "  invoice   2041 ", folderID: receipts.id, label: .green)
        #expect(NameSuggestions.offer(for: suggestion, item: item("Invoice 2041"), folders: [receipts]) == nil)
        let accented = NameSuggestion(title: "Facture été", folderID: nil, label: nil)
        #expect(NameSuggestions.offer(for: accented, item: item("Facture Ete"), folders: []) == nil)
    }

    @Test func theFolderAndLabelItAlreadyHasAreLeftOut() {
        let suggestion = NameSuggestion(title: "Lease 2027", folderID: work.id, label: .blue)
        let offer = NameSuggestions.offer(for: suggestion, item: item("Scan", folder: work.id, label: .blue), folders: [work])
        #expect(offer == NameSuggestions.Offer(title: "Lease 2027", folder: nil, label: nil))
    }

    @Test func aFolderNoLongerThereIsLeftOut() {
        let suggestion = NameSuggestion(title: "Lease 2027", folderID: receipts.id, label: nil)
        #expect(NameSuggestions.offer(for: suggestion, item: item("Scan"), folders: [work])?.folder == nil)
    }
}
