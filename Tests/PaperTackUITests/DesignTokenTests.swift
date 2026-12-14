import Foundation
import SwiftUI
import Testing
@testable import PaperTackUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Guards for the design tokens in `Theme` (design-system audit, owner
/// 2026-11-24: "Yes, fix them"). The source checks read the views the way
/// `AppFontTests.noViewSetsASystemTextStyle` does.
@Suite struct DesignTokenTests {
    /// Literal corner sizes left in the views. New code uses `Theme.Radius`;
    /// when you replace some literals, lower this number to the new count.
    static let cornerRadiusCeiling = 166

    /// Views that colour text with SwiftUI's `.secondary`, a faded version of
    /// whatever is around it: on Profile it measured 3.1:1 on white
    /// (accessibility pass, 2026-12-04). New code uses `Theme.secondaryText`;
    /// when you replace some, lower this number to the new count.
    ///
    /// The text-contrast pass (2026-12-12) moved every text use, and every
    /// icon that alone carries its meaning. The three left are pictures whose
    /// meaning the words beside them carry too:
    /// - `LibraryView`: the page icon in place of a missing thumbnail, with the item's name;
    /// - `PDFFormSheet`: the chevron at the end of a choice row, after the field's name and value;
    /// - `ReaderBookmarks`: the bookmark picture above "No bookmarks", hidden from VoiceOver.
    static let systemSecondaryCeiling = 3

    /// Paddings and stack spacing sit on a 2-point grid (`Theme.Space` for new
    /// code). A line that needs an odd value says why with "odd on purpose".
    @Test func paddingAndSpacingAreEven() throws {
        let pattern = try Regex(#"(?:\.padding\((?:\.[A-Za-z]+,\s*)?|spacing:\s*)(\d+(?:\.\d+)?)(?=\s*[,)])"#)
        var offenders: [String] = []
        for line in try Self.sourceLines() where !line.text.contains("odd on purpose") {
            for match in line.text.matches(of: pattern) {
                guard let value = match.output[1].substring.flatMap({ Double($0) }),
                      value.truncatingRemainder(dividingBy: 2) != 0 else { continue }
                offenders.append("\(line.file):\(line.number) (\(value))")
            }
        }
        #expect(offenders.isEmpty, "use an even value or Theme.Space: \(offenders.sorted())")
    }

    /// Warnings, errors and success use `Theme.warning`, `.danger` and
    /// `.success`: system orange is hard to read on white, and the three were
    /// different shades in every sheet. Colours that are not status (tag
    /// colours, the laser pointer, the PDF file badge) are written differently
    /// and are not caught.
    @Test func statusTextUsesTheThemeColours() throws {
        let pattern = try Regex(#"(?:\.foregroundStyle\(\s*|\.tint\(\s*|tint:\s*)(?:Color)?\.(?:red|orange|green)\b|Color\.(?:red|orange|green)\b"#)
        let offenders = try Self.sourceLines().filter { $0.text.contains(pattern) }.map { "\($0.file):\($0.number)" }
        #expect(offenders.isEmpty, "use Theme.warning, Theme.danger or Theme.success: \(offenders.sorted())")
    }

    @Test func literalCornerSizesDoNotGrow() throws {
        let pattern = try Regex(#"cornerRadius:\s*\d"#)
        let count = try Self.sourceLines().reduce(0) { $0 + $1.text.matches(of: pattern).count }
        #expect(count <= Self.cornerRadiusCeiling, "\(count) literal corner sizes: use Theme.Radius in new code")
    }

    /// The radius names and the older aliases agree, and the notes editor
    /// draws from the same tokens instead of a palette of its own.
    @Test func theEditorUsesTheThemeTokens() {
        #expect(Theme.Radius.small < Theme.Radius.control)
        #expect(Theme.Radius.control < Theme.Radius.card)
        #expect(Theme.Radius.card < Theme.Radius.panel)
        #expect(Theme.radius == Theme.Radius.panel)
        #expect(Theme.controlRadius == Theme.Radius.control)
        #expect(Theme.cardRadius == Theme.Radius.card)
        #expect(EditorChrome.panelRadius == Theme.Radius.panel)
        #expect(EditorChrome.controlRadius == Theme.Radius.control)
        #expect(EditorChrome.purple == Theme.accent)
        #expect(EditorChrome.surface == Theme.surface)
        #expect(EditorChrome.border == Theme.border)
        let spaces = [Theme.Space.xxs, Theme.Space.xs, Theme.Space.sm, Theme.Space.md,
                      Theme.Space.lg, Theme.Space.xl, Theme.Space.xxl, Theme.Space.xxxl]
        #expect(spaces == spaces.sorted())
        #expect(spaces.allSatisfy { $0.truncatingRemainder(dividingBy: 4) == 0 })
    }

    /// Status text is read at caption size, so it needs 4.5:1 on the surfaces
    /// it sits on, by day and at night.
    @MainActor @Test(arguments: [false, true])
    func statusColoursAreReadable(dark: Bool) {
        for (name, colour) in [("warning", Theme.warning), ("danger", Theme.danger), ("success", Theme.success)] {
            for background in [Theme.surface, Theme.homeBackground] {
                let ratio = Self.contrast(Self.rgb(colour, dark: dark), Self.rgb(background, dark: dark))
                #expect(ratio >= 4.5, "\(name) is \(ratio):1 \(dark ? "at night" : "by day")")
            }
        }
    }

    /// Secondary text is read at caption and footnote sizes, so the theme's
    /// colour for it needs 4.5:1 on every surface it sits on, by day and at night.
    ///
    /// Not here: `Theme.selection` (4.47:1 by day, 4.32:1 at night). Text on
    /// it takes colours of its own (`textOnTheSelectionIsReadable`). This
    /// comment once said no secondary text sat on it; a selected library row
    /// and the Mac's Pro card did (QA 3, 2026-12-13).
    @MainActor @Test(arguments: [false, true])
    func secondaryTextIsReadable(dark: Bool) {
        for (name, background) in [("surface", Theme.surface), ("homeBackground", Theme.homeBackground),
                                   ("libraryBackground", Theme.libraryBackground), ("raised", Theme.raised),
                                   ("lavender", Theme.lavender), ("sidebar", Theme.sidebar),
                                   ("canvas", Theme.canvas), ("preview", Theme.preview)] {
            let ratio = Self.contrast(Self.rgb(Theme.secondaryText, dark: dark), Self.rgb(background, dark: dark))
            #expect(ratio >= 4.5, "secondary text on \(name) is \(ratio):1 \(dark ? "at night" : "by day")")
        }
    }

    /// The same on the backgrounds the system draws behind the sheets' forms
    /// and lists, where most secondary text is. iOS's values are Apple's
    /// published ones, written out because a Mac run cannot resolve `UIColor`:
    /// light, dark, and dark in a sheet ("elevated"). The Mac's own window and
    /// control backgrounds are resolved here, on the Mac.
    @MainActor @Test(arguments: [false, true])
    func secondaryTextIsReadableOnSystemBackgrounds(dark: Bool) {
        let iOS: [(name: String, light: Int, dark: Int, elevated: Int)] = [
            ("systemBackground", 0xFFFFFF, 0x000000, 0x1C1C1E),
            ("secondarySystemBackground", 0xF2F2F7, 0x1C1C1E, 0x2C2C2E),
            ("systemGroupedBackground", 0xF2F2F7, 0x000000, 0x1C1C1E),
            ("secondarySystemGroupedBackground", 0xFFFFFF, 0x1C1C1E, 0x2C2C2E),
        ]
        let text = Self.rgb(Theme.secondaryText, dark: dark)
        for background in iOS {
            for (level, hex) in dark ? [("", background.dark), (" in a sheet", background.elevated)] : [("", background.light)] {
                let ratio = Self.contrast(text, Self.rgb(hex: hex))
                #expect(ratio >= 4.5, "secondary text on iOS \(background.name)\(level) is \(ratio):1 \(dark ? "at night" : "by day")")
            }
        }
        #if os(macOS)
        for (name, background) in [("windowBackgroundColor", Color(nsColor: .windowBackgroundColor)),
                                   ("controlBackgroundColor", Color(nsColor: .controlBackgroundColor))] {
            let ratio = Self.contrast(text, Self.rgb(background, dark: dark))
            #expect(ratio >= 4.5, "secondary text on the Mac's \(name) is \(ratio):1 \(dark ? "at night" : "by day")")
        }
        #endif
    }

    /// The paywall's plan prices: grey on a plain card, navy on a selected one
    /// (owner, 2026-12-04: 4.5:1 by day and at night; the grey was 4.47:1 and
    /// 4.32:1 on `Theme.selection`).
    @MainActor @Test(arguments: [false, true])
    func planPricesAreReadable(dark: Bool) {
        for (selected, background) in [(false, Theme.surface), (true, Theme.selection)] {
            let colour = ProPaywallView.planDetailColour(selected: selected)
            let ratio = Self.contrast(Self.rgb(colour, dark: dark), Self.rgb(background, dark: dark))
            #expect(ratio >= 4.5, "\(selected ? "a selected" : "a") plan's price is \(ratio):1 \(dark ? "at night" : "by day")")
        }
    }

    /// The paywall's purchase button: its words on the accent, 4.5:1 by day
    /// and at night (PM, 2026-12-12).
    @MainActor @Test(arguments: [false, true])
    func thePurchaseButtonsWordsAreReadable(dark: Bool) {
        let ratio = Self.contrast(Self.rgb(ProPaywallView.purchaseLabelColour, dark: dark), Self.rgb(Theme.accent, dark: dark))
        #expect(ratio >= 4.5, "the purchase button's words are \(ratio):1 on the accent \(dark ? "at night" : "by day")")
    }

    /// Words on a button filled with the accent (`.filledAccent`), by day
    /// and at night.
    @MainActor @Test(arguments: [false, true])
    func wordsOnTheAccentAreReadable(dark: Bool) {
        let ratio = Self.contrast(Self.rgb(Theme.onAccent, dark: dark), Self.rgb(Theme.accent, dark: dark))
        #expect(ratio >= 4.5, "words on the accent are \(ratio):1 \(dark ? "at night" : "by day")")
    }

    /// A button filled with the accent says what colour its words are:
    /// `.filledAccent`. The system's white is about 1.9:1 on the accent at
    /// night, and a screen's own foreground reached the words of Profile's
    /// Upgrade by day: navy on violet, 2.6:1 (QA 3, 2026-12-12).
    /// `.borderedProminent` stays only with a tint of its own, on its line or
    /// the next two.
    @Test func accentFilledButtonsUseTheFilledAccentStyle() throws {
        let lines = try Self.sourceLines()
        var offenders: [String] = []
        for (index, line) in lines.enumerated() where line.text.contains(".buttonStyle(.borderedProminent)") {
            if line.file == "Theme.swift" { continue } // the style itself
            let window = lines[index...min(index + 2, lines.count - 1)].filter { $0.file == line.file }.map(\.text).joined()
            let ownTint = window.contains(".tint(") && !window.contains(".tint(Theme.accent)")
                && !window.contains(".tint(EditorChrome.purple)")
            if !ownTint { offenders.append("\(line.file):\(line.number)") }
        }
        #expect(offenders.isEmpty, "use .buttonStyle(.filledAccent): \(offenders.sorted())")
    }

    /// Text fields left with the system's placeholder grey, in a system alert
    /// that draws its own field, where the placeholder says what the alert
    /// does not (PM, 2026-12-13): "Template name" under "Save Page as
    /// Template", and "Name" in the folder alert, whose "New Folder" does not
    /// say it. Measured at 4.3:1 at night with Increase Contrast on, and
    /// accepted. The other alert fields show no placeholder (`String()`).
    static let fieldsWithoutPromptCeiling = 2

    /// Each text field's call, up to three lines, stopping at the next field.
    static func fieldCalls() throws -> [(place: String, text: String)] {
        let lines = try sourceLines()
        let start = try Regex(#"\b(?:TextField|SecureField)\("#)
        var calls: [(place: String, text: String)] = []
        for (index, line) in lines.enumerated() where line.text.contains(start) {
            var text = String(line.text)
            for next in lines[(index + 1)..<min(index + 4, lines.count)] {
                guard next.file == line.file, !next.text.contains(start) else { break }
                text += "\n" + next.text
            }
            calls.append((place: "\(line.file):\(line.number)", text: text))
        }
        return calls
    }

    /// A field's prompt is in the readable grey (`Theme.prompt`,
    /// `Theme.namePrompt`): the system's placeholder grey was 1.7:1 by day
    /// and 2.4:1 at night, and 4.3:1 at night even with Increase Contrast on
    /// (the Export sheet's Header and Footer, QA 3, 2026-12-13).
    @Test func textFieldPromptsAreInTheReadableGrey() throws {
        let calls = try Self.fieldCalls()
        #expect(calls.count > 30)
        let unstyled = calls.filter { $0.text.contains("prompt:") && !$0.text.contains("prompt: Theme.prompt(")
            && !$0.text.contains("prompt: Theme.namePrompt(") }.map(\.place)
        #expect(unstyled.isEmpty, "give the prompt Theme.prompt: \(unstyled.sorted())")
        let bare = calls.filter { !$0.text.contains("prompt:") && !$0.text.contains("Field(String(),") }.map(\.place)
        #expect(bare.count <= Self.fieldsWithoutPromptCeiling,
                "\(bare.count) fields show their name in the system's grey; give them prompt: Theme.namePrompt(…), or in an alert that says what goes there, no placeholder (String()): \(bare.sorted())")
    }

    /// On the Mac, AppKit draws a field's placeholder in its own grey and
    /// ignores the prompt's colour: Home's search stayed 4.04:1 by day and
    /// 2.62:1 at night with `Theme.prompt` (QA 3's Mac picture at `0dd6971`).
    /// So a field with `Theme.prompt` also draws its words itself
    /// (`.readablePrompt`), which the Mac shows over the empty field.
    @Test func promptedFieldsDrawTheirWordsOnTheMac() throws {
        let lines = try Self.sourceLines()
        let start = try Regex(#"\b(?:TextField|SecureField)\("#)
        var missing: [String] = []
        for (index, line) in lines.enumerated() where line.text.contains(start) {
            let call = lines[index..<min(index + 3, lines.count)].filter { $0.file == line.file }.map(\.text).joined()
            guard call.contains("prompt: Theme.prompt(") else { continue }
            let after = lines[index..<min(index + 12, lines.count)].filter { $0.file == line.file }.map(\.text).joined()
            if !after.contains(".readablePrompt(") { missing.append("\(line.file):\(line.number)") }
        }
        #expect(missing.isEmpty, "draw the prompt's words with .readablePrompt (the Mac ignores its colour): \(missing.sorted())")
    }

    /// `Theme.namePrompt` gives the Mac nothing, because a Mac form shows a
    /// field's name beside it. Outside a form, the Mac shows the name in the
    /// field in its placeholder grey: Home's search measured 4.04:1 by day and
    /// 2.62:1 at night (QA 3, 2026-12-13). So `namePrompt` is only for these
    /// files' fields, all in a form (the scanner's is iOS only); a field
    /// elsewhere takes `Theme.prompt`.
    static let namePromptFiles: Set<String> = [
        "DetailsSheet.swift", "DocumentAssistant.swift", "DocumentToolsSheet.swift", "ExportSheet.swift",
        "FindRedactSheet.swift", "ImportLocationSheet.swift", "MeasureOverlay.swift", "NotebookCreationSheet.swift",
        "PDFFormSheet.swift", "StampSheet.swift", "TextBoxSheet.swift", "ScannerWorkspaceView.swift",
    ]

    @Test func namePromptsAreOnlyForFieldsInAForm() throws {
        let outside = try Self.fieldCalls().filter { $0.text.contains("Theme.namePrompt(")
            && !Self.namePromptFiles.contains(String($0.place.split(separator: ":")[0])) }.map(\.place)
        #expect(outside.isEmpty, "outside a form the Mac shows the name in its grey; use Theme.prompt: \(outside.sorted())")
    }

    /// The scanner's name field sits on the scanner's own dark chrome in
    /// either appearance, so its prompt is the scanner's grey, not the theme's.
    /// `ScannerChrome` is iOS-only: its two values are written out here.
    @Test func theScannersPromptIsReadable() {
        let raised: RGB = (0.165, 0.153, 0.235) // ScannerChrome.raised
        let grey: RGB = (raised.red + (1 - raised.red) * 0.7, raised.green + (1 - raised.green) * 0.7,
                         raised.blue + (1 - raised.blue) * 0.7) // ScannerChrome.secondaryText: white at 70%
        let ratio = Self.contrast(grey, raised)
        #expect(ratio >= 4.5, "the scanner's prompt is \(ratio):1")
    }

    /// A destructive button's red fill: its white words at 4.5:1, and the
    /// button itself at 3:1 against the bar it sits on (`EditorChrome.surface`),
    /// by day and at night.
    @MainActor @Test(arguments: [false, true])
    func theDestructiveFillIsReadable(dark: Bool) {
        let fill = Self.rgb(Theme.dangerFill, dark: dark)
        let words = Self.contrast(Self.rgb(Color.white, dark: dark), fill)
        let shape = Self.contrast(fill, Self.rgb(Theme.surface, dark: dark))
        #expect(words >= 4.5, "white on the destructive fill is \(words):1 \(dark ? "at night" : "by day")")
        #expect(shape >= 3, "the destructive fill is \(shape):1 on the bar \(dark ? "at night" : "by day")")
    }

    /// `Theme.danger` is for words: at night it is a light red, on which a
    /// filled button's white words were 3.4:1 (Redact's apply, 2026-12-13).
    /// A red-filled button uses `Theme.dangerFill`.
    @Test func redFilledButtonsUseTheFillRed() throws {
        let lines = try Self.sourceLines()
        var offenders: [String] = []
        for (index, line) in lines.enumerated() where line.text.contains(".buttonStyle(.borderedProminent)") {
            let window = lines[index...min(index + 2, lines.count - 1)].filter { $0.file == line.file }.map(\.text).joined()
            if window.contains(".tint(Theme.danger)") { offenders.append("\(line.file):\(line.number)") }
        }
        #expect(offenders.isEmpty, "tint a red-filled button with Theme.dangerFill: \(offenders.sorted())")
    }

    /// `.filledAccent` colours its button's words on the label, and a colour
    /// set inside the label wins: Signature's Place kept white of its own,
    /// 1.9:1 on the accent at night (2026-12-13). So a file with an
    /// accent-filled button sets no white words.
    @Test func accentFilledButtonsKeepTheStylesWords() throws {
        let lines = try Self.sourceLines()
        let files = Set(lines.filter { $0.text.contains(".buttonStyle(.filledAccent)") }.map(\.file))
        let white = try Regex(#"\.foreground(?:Style|Color)\(\s*(?:Color)?\.white\s*\)"#)
        let offenders = lines.filter { files.contains($0.file) && $0.text.contains(white) }.map { "\($0.file):\($0.number)" }
        #expect(!files.isEmpty)
        #expect(offenders.isEmpty, "the style sets these words' colour: \(offenders.sorted())")
    }

    /// The Export bar's words on the accent's light wash: a bordered button
    /// under the accent's tint, over the bar's own background
    /// (`EditorChrome.surface`). How strong the system makes that wash is not
    /// published: the accent's own words at QA 3's 4.1:1 by day put it near
    /// 18%. Checked from 10% to 40%, by day and at night.
    @MainActor @Test(arguments: [false, true])
    func theExportBarsWordsAreReadable(dark: Bool) {
        let surface = Self.rgb(Theme.surface, dark: dark), accent = Self.rgb(Theme.accent, dark: dark)
        let words = Self.rgb(Theme.accentOnTint, dark: dark)
        for wash in [0.10, 0.15, 0.20, 0.25, 0.30, 0.40] {
            let fill: RGB = (surface.red + (accent.red - surface.red) * wash,
                             surface.green + (accent.green - surface.green) * wash,
                             surface.blue + (accent.blue - surface.blue) * wash)
            let ratio = Self.contrast(words, fill)
            #expect(ratio >= 4.5, "the Export bar's words are \(ratio):1 on a \(Int(wash * 100))% wash \(dark ? "at night" : "by day")")
        }
    }

    /// Every text the app draws on `Theme.selection`, as the views colour it:
    /// 4.5:1 by day and at night. The gallery's chosen chip was 3.51:1 at
    /// night in `deepAccent`; secondary text on a selected row was 4.47:1 by
    /// day and 4.32:1 at night (QA 3, 2026-12-13).
    @MainActor @Test(arguments: [false, true])
    func textOnTheSelectionIsReadable(dark: Bool) {
        var pairs: [(String, Color)] = [
            ("the gallery's chosen category", TemplateGalleryView.chipTextColour(selected: true)),
            ("a selected list row's caption", ItemCell.captionColour(onSelection: true)),
            ("the chosen document tab", DocumentWorkspace.tabLabelColour),
            ("the selected plan's price", ProPaywallView.planDetailColour(selected: true)),
            ("primary text", Theme.primaryText),
            ("navy", Theme.navy),
        ]
        #if os(macOS)
        pairs.append(("the Mac's Pro card message", ProUpgradeCard.messageColour))
        #endif
        let fill = Self.rgb(Theme.selection, dark: dark)
        for (name, colour) in pairs {
            let ratio = Self.contrast(Self.rgb(colour, dark: dark), fill)
            #expect(ratio >= 4.5, "\(name) on the selection is \(ratio):1 \(dark ? "at night" : "by day")")
        }
    }

    /// Uses of `Theme.selection`, each checked for what sits on it. A new one
    /// needs its text in `textOnTheSelectionIsReadable`, then a higher number:
    /// - text: the gallery's chip, the document tab, a selected list row, the
    ///   Mac's Pro card, the paywall's selected plan;
    /// - icons only: the inline text tools, the notebook tool icons (×1 line);
    /// - a PDF tool row while pressed (its words `primaryText`), a text box
    ///   being placed (the reader's own text);
    /// - decoration: the paywall's mark circle and art.
    static let selectionUsesCeiling = 11

    @Test func selectionUsesDoNotGrow() throws {
        let uses = try Self.sourceLines().filter { $0.file != "Theme.swift" && $0.text.contains("Theme.selection")
            && !$0.text.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        #expect(uses.count <= Self.selectionUsesCeiling,
                "\(uses.count) uses of Theme.selection: check the text on the new one: \(uses.map { "\($0.file):\($0.number)" })")
    }

    /// A Mac form draws a footer and a `LabeledContent`'s value in the
    /// system's own secondary grey: "None chosen" and "1.0.0 (1)" in Settings
    /// measured 3.35:1 by day (QA 3, 2026-12-14). On the Mac they take
    /// `Theme.secondaryText` (`.macSecondaryText()`, which the footer helpers
    /// `settingsFooter` and `sheetFooter` carry), so the Mac passes with
    /// Increase Contrast off (PM, 2026-12-14); iOS keeps the system's colours.
    /// A text value given as `value:` is coloured by the system, so it is
    /// written as `LabeledContent(…) { Text(…).macSecondaryText() }`.
    @Test func theMacsFormGreysAreReadable() throws {
        let lines = try Self.sourceLines()
        let marks = [".macSecondaryText()", ".settingsFooter()", ".sheetFooter()", "foregroundStyle(", "PanelNote("]
        var offenders: [String] = []
        for (index, line) in lines.enumerated() {
            let text = String(line.text)
            let next = index + 1 < lines.count && lines[index + 1].file == line.file ? String(lines[index + 1].text) : ""
            let opensValue = text.contains("LabeledContent(") && (text.contains(", value:")
                || (text.hasSuffix(",") && next.trimmingCharacters(in: .whitespaces).hasPrefix("value:")))
            if opensValue { offenders.append("\(line.file):\(line.number) (value:)"); continue }
            let opensClosure = text.range(of: #"(LabeledContent\([^)]*\)|LabeledContent)\s*\{|\bfooter:\s*\{"#,
                                          options: .regularExpression) != nil
            guard opensClosure else { continue }
            // The closure, to where its braces close (at most 15 lines).
            var depth = 0, body = ""
            for later in lines[index..<min(index + 15, lines.count)] where later.file == line.file {
                let piece = later.number == line.number
                    ? String(text[text.range(of: #"(LabeledContent|footer:)"#, options: .regularExpression)!.lowerBound...])
                    : String(later.text)
                body += piece + "\n"
                depth += piece.filter { $0 == "{" }.count - piece.filter { $0 == "}" }.count
                if depth <= 0 && body.contains("{") { break }
            }
            guard body.contains("Text(") else { continue }
            if !marks.contains(where: { body.contains($0) }) { offenders.append("\(line.file):\(line.number)") }
        }
        #expect(offenders.isEmpty, "\(offenders.count) Mac form greys: \(offenders.sorted())")
    }

    @Test func systemSecondaryTextDoesNotGrow() throws {
        let pattern = try Regex(#"\.foregroundStyle\(\.secondary\)"#)
        let count = try Self.sourceLines().reduce(0) { $0 + $1.text.matches(of: pattern).count }
        #expect(count <= Self.systemSecondaryCeiling, "\(count) views colour text with .secondary: use Theme.secondaryText in new code")
    }

    /// A disabled primary button fades; it used to keep its full colour.
    @MainActor @Test func aDisabledPrimaryButtonDims() throws {
        func centreAlpha(enabled: Bool) throws -> Double {
            let view = Button {} label: { Color.black.frame(width: 20, height: 20) }
                .buttonStyle(PremiumButtonStyle())
                .disabled(!enabled)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            var pixel = [UInt8](repeating: 0, count: 4)
            pixel.withUnsafeMutableBytes { bytes in
                let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                        space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                let size = CGSize(width: image.width, height: image.height)
                context?.draw(image, in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
            }
            return Double(pixel[3]) / 255
        }
        #expect(try centreAlpha(enabled: true) > 0.95)
        let disabled = try centreAlpha(enabled: false)
        #expect(abs(disabled - PremiumButtonStyle.disabledOpacity) < 0.05, "disabled alpha \(disabled)")
    }

    // MARK: - Helpers

    struct SourceLine {
        let file: String
        let number: Int
        let text: Substring
    }

    static func sourceLines() throws -> [SourceLine] {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/PaperTackUI")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(files.count > 50)
        return try files.flatMap { file in
            try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .enumerated()
                .map { SourceLine(file: file.lastPathComponent, number: $0.offset + 1, text: $0.element) }
        }
    }

    typealias RGB = (red: Double, green: Double, blue: Double)

    @MainActor static func rgb(_ colour: Color, dark: Bool) -> RGB {
        #if os(macOS)
        var result: RGB = (0, 0, 0)
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            if let c = NSColor(colour).usingColorSpace(.sRGB) {
                result = (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
            }
        }
        return result
        #else
        let c = UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
        #endif
    }

    static func rgb(hex: Int) -> RGB {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        func luminance(_ c: RGB) -> Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue)
        }
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}
