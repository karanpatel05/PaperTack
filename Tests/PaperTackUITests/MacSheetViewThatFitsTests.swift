import Foundation
import Testing

/// No `ViewThatFits` in the Mac's sheets that sit in a `NavigationStack`
/// with a toolbar, nor in their rows. There it makes an AttributeGraph
/// cycle as the sheet opens: the toolbar's preference waits on the layout
/// that picks a child, and that layout on the toolbar. On the Mac the Ask
/// sheet logged 46 cycles as it opened, Key Details 33 and Profile 1 (its
/// "PaperTack Pro" title; 2026-12-16). When the
/// system switched to Dark with the Ask sheet open, the cycle came back on
/// every pass and the app hung (Video Engine and QA 3, 2026-12-16).
/// ExportSheet met it first and lays its tiles out in one row on the Mac.
/// These files use a plain layout on the Mac and keep `ViewThatFits` for
/// iOS, where it has caused no cycle. Read from the sources, as
/// `ChainedFontWeightTests` reads them.
@Suite struct MacSheetViewThatFitsTests {
    static let sources: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/PaperTackUI")

    /// The sheets and their rows: Ask and Summarize, Key Details, a mark's
    /// link, handwriting, a recording's summary, Export, and Profile and the
    /// paywall.
    static let files = ["DocumentAssistant.swift", "KeyDetails.swift", "MarkLinkSheet.swift", "HandwritingSheet.swift",
                        "TranscriptSummary.swift", "ExportSheet.swift", "SubscriptionViews.swift"]

    /// The lines (from 1) holding `ViewThatFits(` that a Mac build compiles:
    /// outside `#if os(iOS)` and outside the `#else` of `#if os(macOS)`, and
    /// not in a comment.
    static func macLines(in text: String) -> [Int] {
        var excluded: [Bool] = []      // per open #if: whether the Mac skips this branch
        var kinds: [String] = []       // per open #if: "ios", "macos" or "other"
        var found: [Int] = []
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#if ") {
                let kind = line.hasPrefix("#if os(iOS)") ? "ios" : line.hasPrefix("#if os(macOS)") ? "macos" : "other"
                kinds.append(kind)
                excluded.append(kind == "ios")
            } else if line.hasPrefix("#else"), let kind = kinds.last {
                if kind != "other" { excluded[excluded.count - 1].toggle() }
            } else if line.hasPrefix("#endif"), !kinds.isEmpty {
                kinds.removeLast()
                excluded.removeLast()
            } else if !line.hasPrefix("//"), !excluded.contains(true), line.contains("ViewThatFits(") {
                found.append(index + 1)
            }
        }
        return found
    }

    @Test func theRuleSeesOnlyWhatTheMacCompiles() {
        let text = """
        ViewThatFits(in: .horizontal) { a; b }
        #if os(iOS)
        ViewThatFits(in: .horizontal) { a; b }
        #endif
        #if os(macOS)
        HStack { a }
        #else
        ViewThatFits(in: .horizontal) { a; b }
        #endif
        #if os(macOS)
        ViewThatFits(in: .horizontal) { a; b }
        #endif
        #if DEBUG
        ViewThatFits(in: .horizontal) { a; b }
        #else
        ViewThatFits(in: .horizontal) { a; b }
        #endif
        // ViewThatFits(in: .horizontal) is named in a comment
        """
        #expect(Self.macLines(in: text) == [1, 11, 14, 16])
    }

    @Test func noMacSheetWithAToolbarUsesViewThatFits() throws {
        var offending: [String] = []
        for file in Self.files {
            let text = try String(contentsOf: Self.sources.appendingPathComponent(file), encoding: .utf8)
            offending += Self.macLines(in: text).map { "\(file):\($0)" }
        }
        #expect(offending.isEmpty, "ViewThatFits the Mac compiles, in a sheet with a toolbar: \(offending)")
    }
}
