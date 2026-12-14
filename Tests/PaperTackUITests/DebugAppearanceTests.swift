#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import PaperTackUI

/// `-PaperTackDebugAppearance dark|light` (DEBUG, the Mac): the value names
/// the appearance the app is given at launch; anything else leaves it alone.
@Suite struct DebugAppearanceTests {
    @Test func theArgumentNamesAnAppearance() {
        #expect(DebugAppearance.name(for: "dark") == .darkAqua)
        #expect(DebugAppearance.name(for: "light") == .aqua)
        #expect(DebugAppearance.name(for: "Dark") == .darkAqua)
        #expect(DebugAppearance.name(for: nil) == nil)
        #expect(DebugAppearance.name(for: "blue") == nil)
    }

    /// The Release guard (`DebugArgumentsInReleaseTests`, from `d009a92`)
    /// sees this argument's read, and finds it inside `#if DEBUG`: a Release
    /// build never reads it (the PM, 2026-12-14).
    @Test func theReleaseGuardSeesItsReadInsideDebug() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/PaperTackUI/DebugAppearance.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains(#"forKey: "PaperTackDebugAppearance""#))
        #expect(DebugArgumentsInReleaseTests.readsOutsideDebug(in: text).isEmpty)
    }
}
#endif
