#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import PaperTackUI

/// PaperTack > About PaperTack is the system's own About window, showing the
/// version people know, "Version 1.0.0", without the build number in
/// brackets after it (owner, 2026-12-14: "i want remove (1) from verion
/// numbering"; QA 3 found "Version 1.0.0 (2)" there once Settings showed
/// "1.0.0").
@Suite struct AboutPanelTests {
    /// Only the build number is changed, to an empty string. The version is
    /// left to the system (CFBundleShortVersionString), so no number is
    /// written here to go stale.
    @Test func theOptionsLeaveOnlyTheBuildNumberOut() {
        let options = AboutPanel.options
        #expect(options[.version] as? String == "")
        #expect(options.count == 1, "only the build number changes: \(options.keys.map(\.rawValue))")
    }

    /// The menu item that opens it: the Mac's commands replace the system's
    /// About item with one that passes these options. iPad keeps its menus.
    @Test func theMacsAboutItemOpensItWithTheseOptions() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/PaperTackUI/PaperTackCommands.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let replacement = try #require(source.range(of: "CommandGroup(replacing: .appInfo)"),
                                       "the Mac's About item is the system's own, which shows the build number")
        let macOnly = try #require(source.range(of: "#if os(macOS)", options: .backwards, range: source.startIndex..<replacement.lowerBound))
        let end = try #require(source.range(of: "#endif", range: macOnly.upperBound..<source.endIndex))
        #expect(replacement.upperBound <= end.lowerBound, "the replacement is not inside #if os(macOS)")
        #expect(source[replacement.upperBound..<end.lowerBound].contains("AboutPanel.show()"))
    }
}
#endif
