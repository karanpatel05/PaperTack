import SwiftUI

/// One of Home's quick actions.
struct HomeQuickAction: Identifiable {
    let id: String
    let title: String
    let glyph: TwoToneGlyph
    var isEnabled = true
    /// Read out when the action is unavailable on this device.
    var hint = ""
    /// When there are any, the card opens them as a menu rather than acting
    /// at once (Import: Files or Photos).
    var choices: [Choice] = []
    let action: () -> Void

    /// One item of a card's menu.
    struct Choice: Identifiable {
        let id: String
        let title: String
        let systemImage: String
        let action: () -> Void
    }
}

/// The single row of quick actions under the greeting. Every platform shows
/// this once and nowhere else on Home.
struct HomeQuickActionsRow: View {
    let actions: [HomeQuickAction]
    /// The phone's cards are tinted lavender; the wide dashboard's are white.
    var tinted = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var glyphSize: CGFloat = 24
    @ScaledMetric(relativeTo: .title2) private var tileSize: CGFloat = 36

    /// Four or more of the phone's cards in one row (since Templates,
    /// 2026-12-08): less air between and inside them, so a one-word name is
    /// whole at its full size. With the usual air "Templates" broke as
    /// "Templat" / "es".
    private func crowded(_ across: Int) -> Bool { tinted && across > 3 }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) { cards(actions, across: 1) }
            } else {
                // As many cards across as keep every name whole in its two
                // lines at its full size, then fewer: five, three and two,
                // two, one on the wide dashboard; four, two, one on a phone.
                // Always one row, the names broke in the middle once it was
                // tight ("Numérise" / "r", "Templ" / "ates", QA, 2026-12-09),
                // and the phone's row shrank a long name instead, down to
                // 70 %, so "Templates" was smaller than "New Note" beside it.
                // Names in one row are one size (PM, 2026-12-09). The last
                // way is one card to a row, its name set as it will go.
                ViewThatFits(in: .horizontal) {
                    ForEach(Self.columnCounts(for: actions.count), id: \.self) { count in
                        rows(of: count, wholeNames: count > 1)
                    }
                }
            }
        }
        .buttonStyle(PremiumButtonStyle())
    }

    /// How many cards across to try, most first: all in one row, about half,
    /// two, one.
    static func columnCounts(for cards: Int) -> [Int] {
        var counts: [Int] = []
        for count in [cards, (cards + 1) / 2, 2, 1] where count >= 1 && count <= max(cards, 1) && !counts.contains(count) {
            counts.append(count)
        }
        return counts
    }

    /// The cards in rows of `count`, every card one width and as tall as
    /// the tallest of its row: a row that is short keeps the columns of the
    /// rows above it (`EqualColumns`).
    private func rows(of count: Int, wholeNames: Bool) -> some View {
        let rows = stride(from: 0, to: actions.count, by: count).map { Array(actions[$0..<min($0 + count, actions.count)]) }
        let spacing: CGFloat = crowded(count) ? Self.crowdedSpacing : 12
        return VStack(spacing: spacing) {
            ForEach(rows.indices, id: \.self) { index in
                EqualColumns(columns: count, spacing: spacing) {
                    cards(rows[index], wholeNames: wholeNames, across: count)
                }
            }
        }
    }

    private func cards(_ items: [HomeQuickAction], wholeNames: Bool = false, across: Int) -> some View {
        ForEach(items) { item in
            card(item, wholeName: wholeNames, across: across)
                .disabled(!item.isEnabled)
                .accessibilityLabel(item.title)
                .accessibilityHint(item.hint)
                .accessibilityIdentifier(item.id)
        }
    }

    @ViewBuilder private func card(_ item: HomeQuickAction, wholeName: Bool, across: Int) -> some View {
        if item.choices.isEmpty {
            Button(action: item.action) { label(item, wholeName: wholeName, across: across) }
        } else {
            Menu {
                ForEach(item.choices) { choice in
                    Button(choice.title, systemImage: choice.systemImage, action: choice.action)
                        .accessibilityIdentifier(choice.id)
                }
            } label: { label(item, wholeName: wholeName, across: across) }
            // The card stays a card: the menu takes the row's button style.
            .menuStyle(.button)
        }
    }

    @ViewBuilder private func label(_ item: HomeQuickAction, wholeName: Bool, across: Int) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        Group {
            if large {
                HStack(spacing: 12) { icon(item); title(item); Spacer(minLength: 0) }
            } else if !tinted {
                HStack(spacing: 10) { icon(item); name(item, whole: wholeName) }
            } else {
                VStack(spacing: 8) { icon(item); name(item, whole: wholeName) }
            }
        }
        .padding(.horizontal, large ? 12 : sidePadding(across)).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: large || !tinted ? 48 : 80, maxHeight: large ? nil : .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay { RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.border, lineWidth: 1) }
        .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
    }

    /// The two-tone glyph in slate: violet is for the selection and the
    /// primary action only (owner, 2026-11-22). Wide cards set it on a tile.
    @ViewBuilder private func icon(_ item: HomeQuickAction) -> some View {
        if tinted {
            TwoToneIcon(glyph: item.glyph, palette: .slate, size: glyphSize + 4)
        } else {
            TwoToneIcon(glyph: item.glyph, palette: .slate, size: glyphSize)
                .frame(width: tileSize, height: tileSize)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private static var titleFont: Font { .app(.subheadline, weight: .medium) }

    /// The least air beside a card's glyph and name. A card centres them, so
    /// this shows only where the row is tight. At 12 points five cards of
    /// one width missed a 13-inch iPad's row by four points in English at
    /// the default size ("Templates"), and went to two rows.
    private func sidePadding(_ across: Int) -> CGFloat {
        tinted ? (crowded(across) ? Self.crowdedSidePadding : 12) : Self.wideSidePadding
    }
    static let wideSidePadding: CGFloat = 10
    /// The phone's four across: "Templates" at its full size is 70 points at
    /// the default text size, in a card of about 76.
    static let crowdedSidePadding: CGFloat = 2
    static let crowdedSpacing: CGFloat = 6

    /// A card's name, never narrower than it needs for two whole lines when
    /// the row was chosen for that (`wholeName`).
    @ViewBuilder private func name(_ item: HomeQuickAction, whole: Bool) -> some View {
        if whole {
            WholeWords(texts: [(item.title, Self.titleFont)], lines: 2) { title(item) }
        } else {
            title(item)
        }
    }

    @ViewBuilder private func title(_ item: HomeQuickAction) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let words = Text(item.title)
            .font(Self.titleFont)
            .foregroundStyle(Theme.navy)
            .multilineTextAlignment(large ? .leading : .center)
        if tinted && !large {
            // Room for two lines under every glyph, so the glyphs line up
            // whether a name takes one line ("Templates") or two ("Import
            // File"). Never scaled down: the row goes to fewer across.
            words.lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            words.lineLimit(large ? nil : 2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One row of cards in `columns` equal columns, every card as tall as the
/// tallest. Its ideal width is `columns` times what its widest card needs,
/// so `ViewThatFits` uses a row only where every card can be that one width:
/// laid out as a plain stack, a card whose name needed more took it from the
/// others ("Templates" 43 points wider than "Scan" in English at XXL,
/// templates engineer, 2026-12-09). Fewer cards than columns leave the
/// rest of the row empty.
struct EqualColumns: Layout {
    var columns: Int
    var spacing: CGFloat = 12

    private func column(in width: CGFloat) -> CGFloat {
        max((width - spacing * CGFloat(columns - 1)) / CGFloat(max(columns, 1)), 0)
    }

    private func widestCard(_ subviews: Subviews) -> CGFloat {
        subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = widestCard(subviews) * CGFloat(columns) + spacing * CGFloat(columns - 1)
        let width = proposal.width.map { $0.isFinite ? $0 : ideal } ?? ideal
        let each = column(in: width)
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: each, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let each = column(in: bounds.width)
        for (index, card) in subviews.enumerated() {
            card.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (each + spacing), y: bounds.minY),
                       proposal: ProposedViewSize(width: each, height: bounds.height))
        }
    }
}
