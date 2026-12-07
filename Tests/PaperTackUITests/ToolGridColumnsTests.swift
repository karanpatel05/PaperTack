import Foundation
import Testing
@testable import PaperTackUI

/// How many Document Tools tiles go across on a Mac, chosen from the tiles'
/// own names (PM, 2026-12-07): four when the widest word fits a tile there,
/// otherwise three with narrower padding, so no name breaks in the middle of
/// a word ("Commentai" / "res").
@Suite struct ToolGridColumnsTests {
    static func names(_ language: String) throws -> [String] {
        let path = try #require(ResourceBundle.ui.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        return ToolTileNames.keys.map { bundle.localizedString(forKey: $0, value: "\u{1}missing", table: nil) }
    }

    @Test(arguments: ["en", "fr", "es"])
    func everyTileNameIsThereInEachLanguage(_ language: String) throws {
        let missing = zip(ToolTileNames.keys, try Self.names(language)).filter { $0.1.hasPrefix("\u{1}") }.map(\.0)
        #expect(missing.isEmpty, "\(language): \(missing)")
    }

    @Test func fourAcrossWhenTheWidestWordFitsAndThreeWithNarrowPaddingWhenNot() {
        #expect(ToolGridLayout.macTiles(widestWord: 40) == .init(maximumColumns: nil, padding: 4))
        // A tile's text is 54 points at four across, and a name may shrink to 0.85.
        #expect(ToolGridLayout.macTiles(widestWord: 63) == .init(maximumColumns: nil, padding: 4))
        #expect(ToolGridLayout.macTiles(widestWord: 64) == .init(maximumColumns: 3, padding: 2))
        #expect(ToolGridLayout.macTiles(widestWord: 77.8) == .init(maximumColumns: 3, padding: 2))
    }

    @Test func theGridHoldsToItsMaximum() {
        #expect(ToolGridLayout(minimumWidth: 58).columns(for: 272) == 4)
        #expect(ToolGridLayout(minimumWidth: 58).columns(for: 352) == 5)
        #expect(ToolGridLayout(minimumWidth: 58, maximumColumns: 3).columns(for: 272) == 3)
        #expect(ToolGridLayout(minimumWidth: 58, maximumColumns: 3).columns(for: 352) == 3)
        #expect(ToolGridLayout(minimumWidth: 58, maximumColumns: 3).columns(for: 150) == 2)
    }

    #if os(macOS)
    /// Measured in the tiles' own face, as the panel measures them.
    static func widestWord(_ language: String) throws -> CGFloat {
        ToolGridLayout.widestWord(in: try names(language), measure: ToolTileNames.measure)
    }

    @Test(arguments: ["en", "fr", "es"])
    func noTileNameIsWiderThanItsTile(_ language: String) throws {
        #expect(AppFont.isAvailable, "the tiles' face isn't registered, so the widths aren't its own")
        let widest = try Self.widestWord(language)
        let tiles = ToolGridLayout.macTiles(widestWord: widest)
        let columns = CGFloat(tiles.maximumColumns ?? 4)
        let text = (272 - (columns - 1) * 8) / columns - 2 * tiles.padding
        let shrink = tiles.maximumColumns == nil ? UtilityTileFaceMetrics.macSmallestScale : 1
        #expect(widest * shrink <= text, "\(language): widest word \(widest) pt, a tile's text \(text) pt")
    }

    /// Today: English "Attachments" (67 pt), French "Commentaires" (78 pt) and
    /// Spanish "Comentarios" (68 pt) are each too wide for four across.
    @Test(arguments: ["en", "fr", "es"])
    func todaysNamesGoThreeAcross(_ language: String) throws {
        #expect(ToolGridLayout.macTiles(widestWord: try Self.widestWord(language)).maximumColumns == 3, "\(language)")
    }
    #endif
}
