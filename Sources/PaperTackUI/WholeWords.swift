import SwiftUI

/// Words that are never laid out narrower than their widest word, so none
/// breaks in the middle ("Synchronisatio" / "n iCloud", 2026-12-08).
///
/// The view's ideal width is its widest word's, and that is what
/// `ViewThatFits` compares with the room there is. Put the arrangement that
/// leaves the words less room first, with its words in `WholeWords`, and one
/// that gives them more room after it: the first is used only while every
/// word fits it whole.
///
/// The widths come from the words themselves, each laid out alone and hidden
/// in the font given for it. Nothing is measured by hand, so they follow the
/// text size, the language and the platform.
struct WholeWords<Content: View>: View {
    /// What is shown, text by text, each with the font it is shown in.
    let texts: [(text: String, font: Font)]
    @ViewBuilder let content: () -> Content

    private var words: [(text: String, font: Font)] {
        texts.flatMap { entry in entry.text.split(whereSeparator: \.isWhitespace).map { (String($0), entry.font) } }
    }

    var body: some View {
        WholeWordsLayout {
            content()
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                Text(verbatim: word.text).font(word.font).fixedSize().hidden().accessibilityHidden(true)
            }
        }
    }
}

/// Lays out its first child, never narrower than the widest of the others:
/// the rulers, one word each, which are not shown.
struct WholeWordsLayout: Layout {
    private func widestWord(_ subviews: Subviews) -> CGFloat {
        subviews.dropFirst().map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let shown = subviews.first else { return .zero }
        let widest = widestWord(subviews)
        // Asked for its ideal size, it answers with its widest word's width.
        let width = max(proposal.width ?? widest, widest)
        let size = shown.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
        return CGSize(width: max(size.width, widest), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        for ruler in subviews.dropFirst() { ruler.place(at: bounds.origin, proposal: .unspecified) }
    }
}
