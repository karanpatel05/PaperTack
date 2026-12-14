import Foundation
import Testing

/// On the Mac, Settings opens in a window of its own (PaperTack → Settings…,
/// ⌘,), built for that window: tabs, and the window's own close button, no
/// Done. Shown in a sheet it had no way to close (the owner on TestFlight
/// build 2, from Profile's Settings, 2026-12-14). Read from the sources, as
/// `DebugArgumentsInReleaseTests` reads debug arguments: in the shared code
/// every `SettingsView(` sits in an iOS-only branch, and the Mac app builds
/// it only in its `Settings` scene.
@Suite struct SettingsWindowOnMacTests {
    static let root: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private enum Platform { case iOS, mac, other }

    /// What an `#if`/`#elseif` condition is about. The shared code builds for
    /// iOS and the Mac only, so `!os(macOS)` is iOS and `!os(iOS)` the Mac.
    private static func platform(of condition: String) -> Platform {
        if condition.contains("!os(iOS)") || condition.contains("!canImport(UIKit)") { return .mac }
        if condition.contains("!os(macOS)") || condition.contains("!canImport(AppKit)") { return .iOS }
        if condition.contains("os(iOS)") || condition.contains("canImport(UIKit)") { return .iOS }
        if condition.contains("os(macOS)") || condition.contains("canImport(AppKit)") { return .mac }
        return .other
    }

    /// Lines that build a `SettingsView` where the Mac compiles them: outside
    /// every iOS-only branch (`#else` after a Mac-only `#if` is iOS-only).
    static func buildsOnTheMac(in text: String) -> [Int] {
        let builds = try! NSRegularExpression(pattern: #"\bSettingsView\("#)
        var branches: [(platform: Platform, iOSOnly: Bool)] = []
        var found: [Int] = []
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if") {
                let platform = platform(of: trimmed)
                branches.append((platform, platform == .iOS))
            } else if trimmed.hasPrefix("#elseif") {
                let platform = platform(of: trimmed)
                if !branches.isEmpty { branches[branches.count - 1] = (platform, platform == .iOS) }
            } else if trimmed.hasPrefix("#else") {
                if let last = branches.last { branches[branches.count - 1] = (last.platform, last.platform == .mac) }
            } else if trimmed.hasPrefix("#endif") {
                if !branches.isEmpty { branches.removeLast() }
            } else if !trimmed.hasPrefix("//"),
                      builds.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil,
                      !branches.contains(where: \.iOSOnly) {
                found.append(index + 1)
            }
        }
        return found
    }

    /// Swift files under a folder of the checkout, with their text.
    private static func swiftFiles(under folder: String) throws -> [(path: String, text: String)] {
        let base = root.appendingPathComponent(folder)
        let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)
        var files: [(String, String)] = []
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let path = String(url.path.dropFirst(root.path.count + 1))
            files.append((path, try String(contentsOf: url, encoding: .utf8)))
        }
        return files
    }

    @Test func theRuleSeesASheetOnTheMacAndNotOneForIOS() {
        let text = """
        .sheet(isPresented: $a) { SettingsView(session: session) }
        #if os(iOS)
        .sheet(isPresented: $b) { SettingsView(session: session) }
        #else
        .sheet(isPresented: $c) { SettingsView(session: session) }
        #endif
        #if os(macOS)
        let d = SettingsView(session: session)
        #else
        let e = SettingsView(session: session)
        #endif
        #if DEBUG
        #if canImport(UIKit)
        let f = SettingsView(session: session)
        #endif
        let g = SettingsView(session: session)
        #endif
        // SettingsView(session: session) in a comment
        let h = SettingsView.versionText(info: nil)
        """
        #expect(Self.buildsOnTheMac(in: text) == [1, 5, 8, 16])
    }

    @Test func theSharedCodeBuildsSettingsOnlyForIOS() throws {
        let files = try Self.swiftFiles(under: "Sources")
        #expect(files.count > 100, "the sources were not found under \(Self.root.path)")
        var onTheMac: [String] = []
        for file in files {
            for line in Self.buildsOnTheMac(in: file.text) { onTheMac.append("\(file.path):\(line)") }
        }
        #expect(onTheMac.isEmpty, "the Mac presents Settings outside its window at \(onTheMac.sorted())")
    }

    @Test func theMacAppBuildsSettingsOnlyInItsSettingsScene() throws {
        let files = try Self.swiftFiles(under: "Apps/Mac/Sources")
        var scenes = 0
        var elsewhere: [String] = []
        for file in files {
            var previous = ""
            for (index, line) in file.text.components(separatedBy: "\n").enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed.hasPrefix("//") { continue }
                if trimmed.range(of: #"\bSettingsView\("#, options: .regularExpression) != nil {
                    if previous.hasSuffix("Settings {") { scenes += 1 } else { elsewhere.append("\(file.path):\(index + 1)") }
                }
                previous = trimmed
            }
        }
        #expect(scenes == 1)
        #expect(elsewhere.isEmpty, "the Mac app builds Settings outside its Settings scene at \(elsewhere)")
    }
}
