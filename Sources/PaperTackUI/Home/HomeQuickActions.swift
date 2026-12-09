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

    /// Four of the phone's cards in one row (since Templates, 2026-12-08):
    /// less air between and inside them, so a one-word name stays whole.
    /// With the usual air "Templates" broke as "Templat" / "es".
    private var crowded: Bool { tinted && actions.count > 3 }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) { cards(actions) }
            } else if tinted {
                // Every card is as tall as the tallest, so a label that wraps
                // in French or Spanish does not leave its neighbours short.
                HStack(alignment: .top, spacing: crowded ? 8 : 12) { cards(actions) }
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // The wide dashboard: as many cards across as keep every name
                // whole in its two lines, then fewer. Always five across, the
                // names broke in the middle once the row was tight: at large
                // text beside the sidebar ("Numérise" / "r", "Templ" / "ates",
                // QA, 2026-12-09). The last way is one card to a row, its
                // name set as it will go.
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

    /// The cards in rows of `count`, every card as wide as the others: a
    /// last row that is short keeps the columns of the rows above it.
    private func rows(of count: Int, wholeNames: Bool) -> some View {
        let rows = stride(from: 0, to: actions.count, by: count).map { Array(actions[$0..<min($0 + count, actions.count)]) }
        return VStack(spacing: 12) {
            ForEach(rows.indices, id: \.self) { index in
                // Every card is as tall as the tallest of its row.
                HStack(alignment: .top, spacing: 12) {
                    cards(rows[index], wholeNames: wholeNames)
                    ForEach(rows[index].count..<count, id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity).frame(height: 1).accessibilityHidden(true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func cards(_ items: [HomeQuickAction], wholeNames: Bool = false) -> some View {
        ForEach(items) { item in
            card(item, wholeName: wholeNames)
                .disabled(!item.isEnabled)
                .accessibilityLabel(item.title)
                .accessibilityHint(item.hint)
                .accessibilityIdentifier(item.id)
        }
    }

    @ViewBuilder private func card(_ item: HomeQuickAction, wholeName: Bool) -> some View {
        if item.choices.isEmpty {
            Button(action: item.action) { label(item, wholeName: wholeName) }
        } else {
            Menu {
                ForEach(item.choices) { choice in
                    Button(choice.title, systemImage: choice.systemImage, action: choice.action)
                        .accessibilityIdentifier(choice.id)
                }
            } label: { label(item, wholeName: wholeName) }
            // The card stays a card: the menu takes the row's button style.
            .menuStyle(.button)
        }
    }

    @ViewBuilder private func label(_ item: HomeQuickAction, wholeName: Bool) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        Group {
            if large {
                HStack(spacing: 12) { icon(item); title(item); Spacer(minLength: 0) }
            } else if !tinted {
                HStack(spacing: 10) {
                    icon(item)
                    if wholeName {
                        // Never narrower than its name needs for two whole lines.
                        WholeWords(texts: [(item.title, Self.titleFont)], lines: 2) { title(item) }
                    } else {
                        title(item)
                    }
                }
            } else {
                VStack(spacing: 8) { icon(item); title(item) }
            }
        }
        .padding(.horizontal, crowded && !large ? 4 : 12).padding(.vertical, 8)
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

    private static var titleFont: Font { .app(.subheadline).weight(.medium) }

    @ViewBuilder private func title(_ item: HomeQuickAction) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let words = Text(item.title)
            .font(Self.titleFont)
            .foregroundStyle(Theme.navy)
            .multilineTextAlignment(large ? .leading : .center)
        if crowded && !large {
            // Room for two lines under every glyph, so the glyphs line up
            // whether a name takes one line ("Templates") or two ("Import File").
            words.lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            words.lineLimit(large ? nil : 2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
