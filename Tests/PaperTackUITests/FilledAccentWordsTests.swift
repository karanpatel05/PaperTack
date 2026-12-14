import Foundation
import SwiftUI
import Testing
@testable import PaperTackUI

/// An accent-filled button's words stay readable where the Mac draws the
/// button without its fill, in a window that is not key: in `Theme.onAccent`
/// they were white on white by day, 1.0:1, and 2.40:1 at night (Profile's
/// Upgrade to Pro, QA 3; the PM: "fix it", 2026-12-14).
@Suite struct FilledAccentWordsTests {
    /// The system's plain button where the Mac drops the fill: the middle of
    /// Profile's Upgrade to Pro in an inactive window, by day rgb(255,255,255)
    /// and at night rgb(94,94,96) in most of the pixels sampled either side
    /// of the words (QA 3, 2026-12-14, read as drawn, before any display
    /// profile).
    static func fillGone(dark: Bool) -> DesignTokenTests.RGB {
        DesignTokenTests.rgb(hex: dark ? 0x5E5E60 : 0xFFFFFF)
    }

    @MainActor @Test(arguments: [false, true])
    func theWordsReadWithoutTheFill(dark: Bool) {
        let words = DesignTokenTests.rgb(FilledAccentButtonStyle.labelColour(fillShown: false), dark: dark)
        let ratio = DesignTokenTests.contrast(words, Self.fillGone(dark: dark))
        #expect(ratio >= 4.5, "without the fill the words are \(ratio):1 \(dark ? "at night" : "by day")")
    }

    @MainActor @Test(arguments: [false, true])
    func theWordsReadOnTheFill(dark: Bool) {
        let words = DesignTokenTests.rgb(FilledAccentButtonStyle.labelColour(fillShown: true), dark: dark)
        let ratio = DesignTokenTests.contrast(words, DesignTokenTests.rgb(Theme.accent, dark: dark))
        #expect(ratio >= 4.5, "on the fill the words are \(ratio):1 \(dark ? "at night" : "by day")")
    }

    /// A label that colours its own words keeps that colour where the fill
    /// is gone: the paywall's purchase button set `Theme.onAccent` itself.
    /// Only the style (`Theme.swift`) picks the words' colour on the accent.
    @Test func noLabelSetsTheWordsColourOnTheAccent() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "Theme.swift" } ?? []
        #expect(files.count > 100, "the sources were not found at \(sources.path)")
        let colour = try Regex(#"\.foreground(?:Style|Color)\([^)]*(?:Theme\.onAccent|purchaseLabelColour)"#)
        var offenders: [String] = []
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains(colour) {
                offenders.append("\(file.lastPathComponent):\(index + 1)")
            }
        }
        #expect(offenders.isEmpty, "these words keep the accent's colour without the fill: \(offenders.sorted())")
    }
}
