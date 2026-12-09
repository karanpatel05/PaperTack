import SwiftUI
import Testing
@testable import PaperTackUI

/// `WholeWords` (2026-12-08): words are never laid out narrower than they
/// can be set whole, and `ViewThatFits` passes over an arrangement in which
/// one would break in the middle ("Synchronisatio" / "n iCloud" in the
/// sidebar's sync card).
@MainActor @Suite struct WholeWordsTests {
    static let font = Font.system(size: 20)
    static let title = "Synchronisation iCloud"

    /// A view's size as it is drawn, in points.
    private func size(_ view: some View) throws -> CGSize {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return CGSize(width: image.width, height: image.height)
    }

    private func text(_ words: String) -> some View { Text(verbatim: words).font(Self.font) }

    private func whole(_ words: String, lines: Int? = nil) -> some View {
        WholeWords(texts: [(words, Self.font)], lines: lines) { text(words).lineLimit(lines) }
    }

    @Test func itsIdealWidthIsItsWidestWordsAndTheWordsWrapWhole() throws {
        let widestWord = try size(text("Synchronisation").fixedSize())
        let oneLine = try size(text(Self.title).fixedSize())
        let ideal = try size(whole(Self.title).fixedSize())
        #expect(abs(ideal.width - widestWord.width) <= 1)
        #expect(ideal.width < oneLine.width)
        // Two lines there: "Synchronisation", then "iCloud".
        #expect(ideal.height >= oneLine.height * 1.8)
        #expect(ideal.height <= oneLine.height * 2.2)
    }

    /// 40 points taken beside the words, as a symbol takes them. The first
    /// arrangement is 10 points tall and the second 30, to tell them apart.
    private func heightChosen(room: CGFloat, words: some View) throws -> CGFloat {
        try size(ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                Color.red.frame(width: 40)
                words
            }
            .frame(height: 10)
            Color.blue.frame(width: 1, height: 30)
        }
        .frame(width: room)).height
    }

    @Test func anArrangementIsUsedOnlyWhileEveryWordFitsItWhole() throws {
        let widestWord = try size(text("Synchronisation").fixedSize()).width
        #expect(try heightChosen(room: 40 + widestWord + 2, words: whole(Self.title)) == 10)
        #expect(try heightChosen(room: 40 + widestWord - 2, words: whole(Self.title)) == 30)
    }

    /// Why the plain text won't do: it asks for the whole line, so the first
    /// arrangement is passed over although its words would wrap whole.
    @Test func plainTextAsksForItsWholeLine() throws {
        let widestWord = try size(text("Synchronisation").fixedSize()).width
        let oneLine = try size(text(Self.title).fixedSize()).width
        #expect(try heightChosen(room: 40 + widestWord + 2, words: text(Self.title)) == 30)
        #expect(try heightChosen(room: 40 + oneLine + 2, words: text(Self.title)) == 10)
    }

    @Test func givenRoomItIsOneLineLikeTheTextItself() throws {
        let oneLine = try size(text(Self.title).fixedSize())
        let roomy = try size(whole(Self.title).frame(width: oneLine.width + 40, alignment: .leading))
        #expect(abs(roomy.height - oneLine.height) <= 1)
    }

    /// Three words in two lines (Home's cards): "Importer un" over "fichier"
    /// needs the first line's width, "Importer" over "un fichier" the
    /// second's. The least is the narrower of the two, wider than the widest
    /// word, and there the text is two whole lines.
    @Test func inTwoLinesItNeedsTheNarrowestWayOfSplittingIt() throws {
        func width(_ words: String) throws -> CGFloat { try size(text(words).fixedSize()).width }
        let name = "Importer un fichier"
        let ways = [max(try width("Importer un"), try width("fichier")), max(try width("Importer"), try width("un fichier"))]
        let least = try #require(ways.min())
        let ideal = try size(whole(name, lines: 2).fixedSize())
        #expect(ideal.width >= least - 0.5)
        #expect(ideal.width <= least + 1.5)
        #expect(ideal.width > (try width("Importer")))
        let oneLine = try size(text(name).fixedSize())
        #expect(ideal.height >= oneLine.height * 1.8)
        #expect(ideal.height <= oneLine.height * 2.2)
        // One word, or one line: the word's width, the whole text's.
        #expect(abs(try size(whole("Numériser", lines: 2).fixedSize()).width - (try width("Numériser"))) <= 1)
        #expect(abs(try size(whole(name, lines: 1).fixedSize()).width - oneLine.width) <= 1)
    }
}

/// Home's quick actions on the wide dashboard (iPad, Mac): as many cards
/// across as keep every name whole in its two lines, then fewer (QA,
/// 2026-12-09: five across broke "Numérise" / "r" once the row was tight).
@MainActor @Suite struct HomeQuickActionsRowTests {
    private func row(_ names: [String], phone: Bool = false) -> HomeQuickActionsRow {
        let glyphs: [TwoToneGlyph] = [.scan, .newNote, .templates, .importFile, .newFolder]
        return HomeQuickActionsRow(actions: names.enumerated().map { index, name in
            HomeQuickAction(id: "card-\(index)", title: name, glyph: glyphs[index % glyphs.count]) {}
        }, tinted: phone)
    }

    private func height(_ names: [String], width: CGFloat) throws -> CGFloat {
        let renderer = ImageRenderer(content: row(names).frame(width: width))
        renderer.scale = 1
        return CGFloat(try #require(renderer.cgImage).height)
    }

    static let french = ["Numériser", "Nouvelle note", "Modèles", "Importer un fichier", "Nouveau dossier"]

    @Test func theWaysToTryAreAllHalfTwoAndOne() {
        #expect(HomeQuickActionsRow.columnCounts(for: 5) == [5, 3, 2, 1])
        #expect(HomeQuickActionsRow.columnCounts(for: 4) == [4, 2, 1])
        #expect(HomeQuickActionsRow.columnCounts(for: 3) == [3, 2, 1])
        #expect(HomeQuickActionsRow.columnCounts(for: 2) == [2, 1])
        #expect(HomeQuickActionsRow.columnCounts(for: 1) == [1])
    }

    /// With room, one row of five. As the row narrows the cards go to two
    /// rows (three and two), then three (two, two and one), then five.
    @Test func fewerCardsGoAcrossAsTheRowNarrows() throws {
        let oneRow = try height(Self.french, width: 1400)
        var heights: [CGFloat] = []
        for width in stride(from: CGFloat(1400), through: 150, by: -50) { heights.append(try height(Self.french, width: width)) }
        // Never shorter as it narrows, and each of the four ways is reached.
        #expect(zip(heights, heights.dropFirst()).allSatisfy { $0 <= $1 + 1 })
        // Rows are 12 points apart: n rows of one row's height are n × (row + 12) − 12 tall, or more.
        let rows = Set(heights.map { Int((($0 + 12) / (oneRow + 12)).rounded(.down)) })
        #expect(rows.isSuperset(of: [1, 2, 3]), "rows reached: \(rows.sorted())")
        #expect(try height(Self.french, width: 150) >= oneRow * 5 + 48 - 1)
    }

    /// At a width where five French names can't each be whole, the row is
    /// not still one row of five: before, it always was.
    @Test func fiveAcrossIsGivenUpBeforeANameWouldBreak() throws {
        let oneRow = try height(Self.french, width: 1400)
        // Too narrow for five cards to hold these names in two lines each.
        #expect(try height(Self.french, width: 520) >= oneRow * 1.8)
        // Short names still go five across there.
        #expect(try height(["A", "B", "C", "D", "E"], width: 520) <= oneRow * 1.2)
    }

    /// Three cards that need 40, 40 and 100 points, 10 apart: side by side
    /// they would fit 200, but one width for all three needs 320.
    private func threeCards() -> some View {
        EqualColumns(columns: 3, spacing: 10) {
            ForEach(Array([CGFloat(40), 40, 100].enumerated()), id: \.offset) { card in
                Color.red.frame(minWidth: 0, idealWidth: card.element, maxWidth: .infinity).frame(height: 10)
            }
        }
    }

    private func size(_ view: some View) throws -> CGSize {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return CGSize(width: image.width, height: image.height)
    }

    /// Every card of a row is one width, so a row needs its columns times
    /// its widest card: "Templates" took 43 points from "Scan" in English at
    /// XXL when the row only added the cards' needs up (2026-12-09).
    @Test func aRowNeedsItsWidestCardInEveryColumn() throws {
        #expect(abs(try size(threeCards().fixedSize()).width - 320) <= 1)
        func chosen(room: CGFloat) throws -> CGFloat {
            try size(ViewThatFits(in: .horizontal) {
                threeCards()
                Color.blue.frame(width: 1, height: 30)
            }
            .frame(width: room)).height
        }
        #expect(try chosen(room: 330) == 10)
        // Room for the three side by side (200), not for three of one width.
        #expect(try chosen(room: 250) == 30)
    }

    /// A phone's four cards (PM, 2026-12-09): one row while every name is
    /// whole in it at its full size, then two and two, then one to a row.
    /// Before, the row was always four across and shrank a long name to fit,
    /// down to 70 %: "Templates" was smaller than "New Note" beside it.
    @Test func aPhonesCardsGoTwoAndTwoBeforeANameWouldShrink() throws {
        let names = ["Nouvelle note", "Modèles", "Importer un fichier", "Nouveau dossier"]
        func tall(_ width: CGFloat) throws -> CGFloat {
            let renderer = ImageRenderer(content: row(names, phone: true).frame(width: width))
            renderer.scale = 1
            return CGFloat(try #require(renderer.cgImage).height)
        }
        let oneRow = try tall(900)
        var heights: [CGFloat] = []
        for width in stride(from: CGFloat(900), through: 60, by: -20) { heights.append(try tall(width)) }
        // Never shorter as it narrows.
        #expect(zip(heights, heights.dropFirst()).allSatisfy { $0 <= $1 + 1 })
        // One row and two rows are each reached; three never is.
        let rows = Set(heights.map { Int((($0 + 12) / (oneRow + 12)).rounded(.down)) })
        #expect(rows.isSuperset(of: [1, 2]), "rows reached: \(rows.sorted())")
        #expect(!rows.contains(3), "rows reached: \(rows.sorted())")
        #expect(try tall(60) >= oneRow * 4 - 1)
    }

    /// The phone's bottom bar tries the reader's text size first and then
    /// each smaller one, and never an accessibility size: there the bar is
    /// the Library menu.
    @Test func theBottomBarTriesTheReadersSizeThenSmallerOnes() {
        #expect(RootView.tabTextSizes(upTo: .large) == [.large, .medium, .small, .xSmall])
        #expect(RootView.tabTextSizes(upTo: .xxxLarge).prefix(4) == [.xxxLarge, .xxLarge, .xLarge, .large])
        #expect(RootView.tabTextSizes(upTo: .xSmall) == [.xSmall])
        #expect(RootView.tabTextSizes(upTo: .accessibility3).first == .xxxLarge)
    }
}
