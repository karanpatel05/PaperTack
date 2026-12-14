import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Reference palette with explicit dark counterparts; document paper stays white.
enum Theme {
    static let accent = adaptive(0x7545F8, 0xC5AEFF)
    /// Solid backgrounds behind white action labels; accent is for text and outlines.
    static let filledAction = adaptive(0x7545F8, 0x6839D8)
    static let violet = adaptive(0xB9A5FF, 0xB9A5FF)
    static let libraryBackground = adaptive(0xF7F7F5, 0x141415)
    static let sidebar = adaptive(0xF1F1EF, 0x0F0F10)
    static let canvas = adaptive(0xFAF9FF, 0x11101A)
    static let surface = adaptive(0xFFFFFF, 0x1C1C1F)
    static let preview = adaptive(0xEEF0FA, 0x1C2031)
    static let paperShadow = Color.black.opacity(0.12)
    static let separator = adaptive(0xE6E6E3, 0x2E2E33)
    static let selection = adaptive(0xE4DAFF, 0x443361)
    static let primaryText = adaptive(0x17172B, 0xF6F2FF)
    static let secondaryText = adaptive(0x62636E, 0xA1A1A6)
    /// Secondary text on `selection`, where `secondaryText` was 4.47:1 by day
    /// and 4.32:1 at night (a selected library row, the Mac's Pro card; QA 3,
    /// 2026-12-13).
    static let secondaryTextOnSelection = adaptive(0x56575F, 0xB4B4BA)
    /// Panels and sheets' sections. Same as `Radius.panel`.
    static let radius = Radius.panel
    // Calm, papery surfaces (owner, 2026-11-22): neutral chrome, violet only
    // for the primary action, the selection and links; the pages carry colour.
    /// Inputs, icon tiles and thumbnail wells: one step above the page.
    static let raised = adaptive(0xF0F0ED, 0x232326)
    /// Buttons, inputs and rows. Same as `Radius.control`.
    static let controlRadius = Radius.control
    /// Cards. Same as `Radius.card`.
    static let cardRadius = Radius.card

    /// The spacing scale, a 4-point grid (design-system audit, 2026-11-24).
    /// Paddings and stack gaps take a step from here; a 2-point nudge inside
    /// a small control is fine, odd values are not (`DesignTokenTests`).
    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48
    }

    /// Corner sizes. A corner inside another is the outer one minus the
    /// padding between them, and never under 4.
    enum Radius {
        /// Tags, keycaps and small thumbnails.
        static let small: CGFloat = 6
        /// Buttons, inputs and rows.
        static let control: CGFloat = 10
        /// Cards.
        static let card: CGFloat = 14
        /// Panels, floating toolbars and sheets' sections.
        static let panel: CGFloat = 18
    }

    // Status colours. Dark enough to read as text on white (each is at least
    // 4.5:1 there; the system orange is about 2:1), lighter in dark mode.
    /// Something needs a look: a loss, a stale value, a size over a limit.
    static let warning = adaptive(0xB45309, 0xF5A524)
    /// Done and checked.
    static let success = adaptive(0x15803D, 0x4CC38A)
    /// Failed, or about to delete.
    static let danger = adaptive(0xC81E1E, 0xF2555A)
    /// The fill of a destructive button, with the system's white words: the
    /// danger red by day, a deeper red at night than `danger`'s, on which
    /// white was 3.4:1 (Redact's apply, QA 3 and the PM, 2026-12-13).
    static let dangerFill = adaptive(0xC81E1E, 0xD03030)
    // Home dashboard, owner palette of 2026-11-13. The dark values are this
    // app's own: the brief gives light colours and asks for native dark mode.
    static let deepAccent = adaptive(0x5521CB, 0x9A7BFF)
    static let lavender = adaptive(0xF2EDFF, 0x2A2440)
    static let homeBackground = adaptive(0xF7F7F5, 0x141415)
    static let border = adaptive(0xE6E6E3, 0x2E2E33)
    static let navy = adaptive(0x172347, 0xF6F2FF)
    /// Words on a button filled with the accent (`.filledAccent`): white on
    /// the violet by day, navy on the accent's lavender at night, where the
    /// system's white is about 1.9:1. The paywall's purchase button first
    /// (b2a4af3); then every such button, after Profile's Upgrade took its
    /// screen's navy by day, 2.6:1 (QA 3, 2026-12-12).
    static let onAccent = adaptive(0xFFFFFF, 0x172347)
    /// Violet words on a lavender fill: the accent's light wash, as a bordered
    /// button under the accent's tint draws it (the Export bar), and
    /// `selection` (the gallery's chosen chip): the deep violet by day,
    /// a pale lavender at night. The accent's own violet was 4.1:1 there by
    /// day (QA 3, 2026-12-12).
    static let accentOnTint = adaptive(0x5521CB, 0xE4DAFF)
    // Filled actions retain contrast with their existing white labels in both appearances.
    static let gradient = LinearGradient(colors: [adaptive(0x7545F8, 0x6839D8), adaptive(0x6737DA, 0x7545F8)], startPoint: .leading, endPoint: .trailing)
    static let headerGradient = LinearGradient(colors: [Color(red: 0.12, green: 0.21, blue: 0.38), Color(red: 0.39, green: 0.30, blue: 0.48)], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// A text field's prompt, in the readable grey: the system's placeholder
    /// grey was 1.7:1 by day and 2.4:1 at night (the Export sheet's Header
    /// and Footer, QA 3, 2026-12-13). Every field's prompt goes through here
    /// or `namePrompt` (`DesignTokenTests`).
    ///
    /// On the Mac, AppKit draws a placeholder in its own grey whatever the
    /// prompt's colour (Home's search stayed 4.04:1 by day and 2.62:1 at
    /// night; QA 3's Mac picture at `0dd6971`). There the prompt is empty, and
    /// the field draws its words itself with `.readablePrompt`.
    static func prompt(_ text: String, in colour: Color = Theme.secondaryText) -> Text {
        #if os(macOS)
        return Text(verbatim: "")
        #else
        return Text(text).foregroundStyle(colour)
        #endif
    }

    /// For a field whose name is all it shows while empty. iOS shows the name
    /// inside the empty field, in the placeholder grey: there it becomes a
    /// prompt in the readable grey. A Mac form shows the name beside the
    /// field, where a prompt would show it a second time: nil, the Mac as it was.
    static func namePrompt(_ title: String, in colour: Color = Theme.secondaryText) -> Text? {
        #if os(iOS)
        return prompt(title, in: colour)
        #else
        return nil
        #endif
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        func components(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
            (CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255)
        }
        let l = components(light), d = components(dark)
        #if os(iOS)
        return Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? d : l
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #else
        return Color(nsColor: NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l
            return NSColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #endif
    }
}

extension View {
    /// A field's prompt words, readable on the Mac: drawn over the field in
    /// `Theme.secondaryText` while it is empty (a native placeholder stays
    /// with the caret in the field too), hidden from VoiceOver, which reads
    /// the field's own title. On iOS the prompt itself carries the colour
    /// (`Theme.prompt`), and nothing is added. First among the field's
    /// modifiers, so its font and style reach these words as well. `inset`:
    /// how far a bezelled field's text sits from its edge.
    @ViewBuilder func readablePrompt(_ text: String, empty: Bool, alignment: Alignment = .leading,
                                     inset: CGFloat = 0) -> some View {
        #if os(macOS)
        overlay(alignment: alignment) {
            if empty {
                Text(text).foregroundStyle(Theme.secondaryText).lineLimit(1)
                    .padding(.horizontal, inset)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        #else
        self
        #endif
    }
}

extension View {
    /// Text a Mac form would draw in the system's own secondary grey (a
    /// footer, a `LabeledContent`'s value) takes `Theme.secondaryText` there:
    /// "None chosen" and "1.0.0 (1)" in Settings were 3.35:1 by day (QA 3,
    /// 2026-12-14), and the Mac is measured with Increase Contrast off (PM,
    /// 2026-12-14). On iOS the system's colours stay (PM, 2026-12-12).
    @ViewBuilder func macSecondaryText() -> some View {
        #if os(macOS)
        foregroundStyle(Theme.secondaryText)
        #else
        self
        #endif
    }
}

struct PremiumCard: ViewModifier {
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content: Content) -> some View {
        content
            .background(Theme.surface.opacity(reduceTransparency ? 1 : 0.92), in: RoundedRectangle(cornerRadius: Theme.radius))
            .overlay { RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.separator.opacity(hovered ? 1 : 0.65), lineWidth: hovered ? 1 : 0.5) }
            .shadow(color: .black.opacity(0.035), radius: 12, y: 4)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovered)
            .onHover { hovered = $0 }
    }
}

struct PremiumButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A disabled button dims. Without this a custom label kept its full
    /// colour while it could not be pressed (audit, 2026-11-24).
    @Environment(\.isEnabled) private var isEnabled

    /// How far a disabled button fades.
    static let disabledOpacity = 0.45

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : Self.disabledOpacity)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

/// A button filled with the accent, the app's main action in a sheet or a
/// bar: the system's prominent button on `Theme.accent`, its words in
/// `Theme.onAccent` whatever tint or foreground the screen around it sets.
/// A button filled with another colour (`Theme.filledAction`,
/// `Theme.dangerFill`, the scanner's violet) keeps `.borderedProminent` with its
/// own tint and the system's white words (`DesignTokenTests`).
struct FilledAccentButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FilledAccentButton(configuration: configuration)
    }

    /// The button's words: `Theme.onAccent` on the accent's fill. The Mac
    /// draws the button without its fill in an inactive window (another app
    /// or another of its windows in front), and there the words are the
    /// app's text colour, `Theme.navy`, on the system's plain button: in
    /// `Theme.onAccent` they were white on white by day, 1.0:1, and 2.40:1 at
    /// night (Profile's Upgrade to Pro, QA 3, 2026-12-14).
    nonisolated static func labelColour(fillShown: Bool) -> Color {
        fillShown ? Theme.onAccent : Theme.navy
    }
}

private struct FilledAccentButton: View {
    let configuration: PrimitiveButtonStyleConfiguration
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    #endif

    var body: some View {
        // The colour on the label itself: a foreground set around the
        // button reached its words.
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundStyle(FilledAccentButtonStyle.labelColour(fillShown: fillShown))
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
    }

    /// iPhone and iPad always fill the button. The Mac drops the fill in an
    /// inactive window: another app or another of its windows in front (QA 3
    /// measured it so). A main window whose sheet or panel is key draws its
    /// controls as active (`.active`), and is taken to keep the fill: not
    /// seen yet, since only the app in front, on the owner's screen, has it.
    private var fillShown: Bool {
        #if os(macOS)
        activeState != .inactive
        #else
        true
        #endif
    }
}

extension PrimitiveButtonStyle where Self == FilledAccentButtonStyle {
    static var filledAccent: FilledAccentButtonStyle { FilledAccentButtonStyle() }
}
