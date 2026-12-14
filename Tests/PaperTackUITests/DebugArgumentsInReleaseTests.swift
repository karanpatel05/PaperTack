import Foundation
import Testing

/// Debug launch arguments do nothing in a build readers get (QA 3's Release
/// check of ee2e9c8, 2026-12-12: `-PaperTackLibraryPath` and
/// `-PaperTackDebugTemporaryLibrary` stopped the editor's tool settings being
/// saved, and `-PaperTackDebugZoomTrace` printed pinch traces, in Release).
/// Readers cannot pass launch arguments, so it was harmless, but a build that
/// ships must not depend on them. Read from the sources, as `LocalizationTests`
/// reads `tr("…")`: every literal read of one, `forKey: "PaperTackDebug…"` or
/// `forKey: "PaperTackLibraryPath"`, sits inside a `#if DEBUG` branch. A read
/// through a named key (`DebugFullDisk.key`) is that key's own file's affair.
@Suite struct DebugArgumentsInReleaseTests {
    static let sources: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources")

    /// Lines that read a debug argument outside every `#if DEBUG` branch.
    static func readsOutsideDebug(in text: String) -> [Int] {
        let read = try! NSRegularExpression(pattern: #"forKey:\s*"(PaperTackDebug[A-Za-z]+|PaperTackLibraryPath)""#)
        // Each open `#if`: whether it is about DEBUG, and whether the branch
        // the line is in is a debug one (`#else` after `#if !DEBUG` is).
        var branches: [(aboutDebug: Bool, inDebug: Bool)] = []
        var found: [Int] = []
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let aboutDebug = trimmed.contains("DEBUG")
            let debug = aboutDebug && !trimmed.contains("!DEBUG")
            if trimmed.hasPrefix("#if") {
                branches.append((aboutDebug, debug))
            } else if trimmed.hasPrefix("#elseif") {
                if !branches.isEmpty { branches[branches.count - 1] = (aboutDebug, debug) }
            } else if trimmed.hasPrefix("#else") {
                if let last = branches.last {
                    branches[branches.count - 1] = (last.aboutDebug, last.aboutDebug && !last.inDebug)
                }
            } else if trimmed.hasPrefix("#endif") {
                if !branches.isEmpty { branches.removeLast() }
            } else if !trimmed.hasPrefix("//"),
                      read.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil,
                      !branches.contains(where: \.inDebug) {
                found.append(index + 1)
            }
        }
        return found
    }

    @Test func theRuleSeesAReadOutsideDebugAndNotOneInside() {
        let text = """
        let a = defaults.bool(forKey: "PaperTackDebugZoomTrace")
        #if DEBUG
        let b = defaults.string(forKey: "PaperTackLibraryPath")
        #else
        let c = defaults.string(forKey: "PaperTackLibraryPath")
        #endif
        #if os(iOS)
        #if DEBUG
        let d = defaults.bool(forKey: "PaperTackDebugAds")
        #endif
        #endif
        #if !DEBUG
        let e = defaults.bool(forKey: "PaperTackDebugAI")
        #else
        let f = defaults.bool(forKey: "PaperTackDebugAI")
        #endif
        """
        #expect(Self.readsOutsideDebug(in: text) == [1, 5, 13])
    }

    @Test func everyDebugArgumentIsReadOnlyInDebugBuilds() throws {
        let files = FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(files.count > 100, "the sources were not found at \(Self.sources.path)")
        var outside: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in Self.readsOutsideDebug(in: text) {
                outside.append("\(file.path.replacingOccurrences(of: Self.sources.path + "/", with: "")):\(line)")
            }
        }
        #expect(outside.isEmpty, "debug arguments read in a Release build: \(outside.sorted())")
    }

    /// The hooks that open a screen at launch, so it can be seen and measured
    /// without clicks where no UI test taps (the Mac): each is read in the
    /// sources, and, by the test above, only in debug builds. Profile's is the
    /// newest (the PM, 2026-12-14: nothing opened the Mac's Profile without
    /// clicks on the owner's screen, and nobody had measured it).
    @Test func theScreenHooksAreRead() throws {
        let files = FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        let text = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
        for key in ["PaperTackDebugShowSettings", "PaperTackDebugShowTools", "PaperTackDebugShowProfile"] {
            #expect(text.contains("forKey: \"\(key)\""), "nothing reads \(key)")
        }
    }
}
