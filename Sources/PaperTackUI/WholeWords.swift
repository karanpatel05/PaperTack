import SwiftUI

/// Words that are never laid out narrower than they can be set whole, so
/// none breaks in the middle ("Synchronisatio" / "n iCloud", 2026-12-08).
///
/// The view's ideal width is the least its words need, and that is what
/// `ViewThatFits` compares with the room there is. Put the arrangement that
/// leaves the words less room first, with its words in `WholeWords`, and one
/// that gives them more room after it: the first is used only while every
/// word fits it whole.
///
/// The widths come from the words themselves, laid out alone and hidden in
/// the font given for them. Nothing is measured by hand, so they follow the
/// text size, the language and the platform.
struct WholeWords<Content: View>: View {
    /// What is shown, text by text, each with the font it is shown in.
    let texts: [(text: String, font: Font)]
    /// The most lines a text may take, or any number. With any number the
    /// least width is the widest word's. With two (Home's cards) it is the
    /// narrowest that sets the text in two whole lines: "Importer un" over
    /// "fichier", or "Importer" over "un fichier". One line is the whole
    /// text's width. Three or more are counted as any number.
    var lines: Int?
    @ViewBuilder let content: () -> Content

    init(texts: [(text: String, font: Font)], lines: Int? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.texts = texts
        self.lines = lines
        self.content = content
    }

    /// One piece of text that must fit on a line, in one way of setting one
    /// of the texts.
    private struct Ruler: Identifiable {
        let id: Int
        let place: WholeWordsLayout.Place
        let words: String
        let font: Font
    }

    private var rulers: [Ruler] {
        var all: [Ruler] = []
        for (index, entry) in texts.enumerated() {
            let words = entry.text.split(whereSeparator: \.isWhitespace).map(String.init)
            guard !words.isEmpty else { continue }
            let ways: [[String]]
            if lines == 1 {
                ways = [[words.joined(separator: " ")]]
            } else if lines == 2, words.count > 1 {
                ways = (1..<words.count).map { split in
                    [words[..<split].joined(separator: " "), words[split...].joined(separator: " ")]
                }
            } else {
                ways = [words]
            }
            for (way, pieces) in ways.enumerated() {
                for piece in pieces {
                    all.append(Ruler(id: all.count, place: .init(text: index, way: way), words: piece, font: entry.font))
                }
            }
        }
        return all
    }

    var body: some View {
        WholeWordsLayout {
            content()
            ForEach(rulers) { ruler in
                Text(verbatim: ruler.words).font(ruler.font).lineLimit(1).fixedSize().hidden().accessibilityHidden(true)
                    .layoutValue(key: WholeWordsLayout.PlaceKey.self, value: ruler.place)
            }
        }
    }
}

/// Lays out its first child, never narrower than the others say it needs:
/// the rulers, which are not shown. Each ruler is one line of one way of
/// setting one text. A way needs its widest line, a text its narrowest way,
/// and the whole the widest of its texts.
struct WholeWordsLayout: Layout {
    struct Place: Hashable {
        var text = 0
        var way = 0
    }

    struct PlaceKey: LayoutValueKey {
        static let defaultValue = Place()
    }

    private func leastWidth(_ subviews: Subviews) -> CGFloat {
        var ways: [Place: CGFloat] = [:]
        for ruler in subviews.dropFirst() {
            let place = ruler[PlaceKey.self]
            ways[place] = max(ways[place] ?? 0, ruler.sizeThatFits(.unspecified).width)
        }
        var texts: [Int: CGFloat] = [:]
        for (place, width) in ways { texts[place.text] = min(texts[place.text] ?? .infinity, width) }
        // A whole point up, so a line as wide as its ruler never wraps over
        // a rounding.
        return (texts.values.max() ?? 0).rounded(.up)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let shown = subviews.first else { return .zero }
        let least = leastWidth(subviews)
        // Asked for its ideal size, it answers with the least its words need.
        let width = max(proposal.width ?? least, least)
        let size = shown.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
        return CGSize(width: max(size.width, least), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        for ruler in subviews.dropFirst() { ruler.place(at: bounds.origin, proposal: .unspecified) }
    }
}
