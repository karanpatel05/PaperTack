import SwiftUI
import Testing
@testable import PaperTackUI

/// `WholeWords` (2026-12-08): words are never laid out narrower than their
/// widest word, and `ViewThatFits` passes over an arrangement in which one
/// would break in the middle ("Synchronisatio" / "n iCloud" in the sidebar's
/// sync card).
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

    private func whole(_ words: String) -> some View {
        WholeWords(texts: [(words, Self.font)]) { text(words) }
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
}
