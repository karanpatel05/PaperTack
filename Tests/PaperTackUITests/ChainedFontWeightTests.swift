import Foundation
import Testing

/// Every weight of the app's face is asked for through
/// `Font.app(_:weight:)`, never chained after it: a `.weight(_:)` or
/// `.bold()` chained on `Font.app(_:)` sets the weight past the place that
/// decides it, and Bold Text (the reader's setting, a step heavier, the PM's
/// plan of 2026-12-15) can only make the app's words heavier there. Read
/// from the sources, as `DebugArgumentsInReleaseTests` reads debug arguments.
@Suite struct ChainedFontWeightTests {
    static let sources: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources")

    /// `.app(…)`, then any font modifiers, then `.weight(…)` or `.bold()`.
    static let chained = try! NSRegularExpression(pattern: #"\.app\([^()]*\)(\.[A-Za-z]+\([^()]*\))*\.(weight\(|bold\(\))"#)

    static func chainedLines(in text: String) -> [Int] {
        text.components(separatedBy: "\n").enumerated().compactMap { index, line in
            line.trimmingCharacters(in: .whitespaces).hasPrefix("//") ? nil
                : chained.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)).map { _ in index + 1 }
        }
    }

    @Test func theRuleSeesAChainedWeightAndNotOneAskedFor() {
        let text = """
        Text("a").font(.app(.title2).weight(.semibold))
        Text("b").font(.app(.title2, weight: .semibold))
        Text("c").font(.app(.largeTitle).bold())
        Text("d").font(.app(.footnote).monospacedDigit().weight(.semibold))
        Text("e").font(.app(.footnote, weight: .semibold).monospacedDigit())
        // Text("f").font(.app(.body).weight(.medium))
        Image(systemName: "xmark").font(.body.weight(.semibold))
        """
        #expect(Self.chainedLines(in: text) == [1, 3, 4])
    }

    @Test func noViewChainsAWeightOnTheAppsFace() throws {
        let files = FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "Typography.swift" } ?? []
        #expect(files.count > 100, "the sources were not found at \(Self.sources.path)")
        var chained: [String] = []
        for file in files {
            for line in Self.chainedLines(in: try String(contentsOf: file, encoding: .utf8)) {
                chained.append("\(file.lastPathComponent):\(line)")
            }
        }
        #expect(chained.isEmpty, "use Font.app(_:weight:) at \(chained.count) places: \(chained.sorted().prefix(20))")
    }

    /// A `.fontWeight(_:)` set to a weight of its own keeps it with Bold Text
    /// on, while the words around it go a step heavier: Find & Redact's
    /// "cannot be undone" lost its emphasis that way. It takes the rule's
    /// weight, `AppFont.weight(_:bold:)`.
    @Test func noViewSetsAFontWeightOfItsOwn() throws {
        let literal = try NSRegularExpression(pattern: #"\.fontWeight\(\s*\."#)
        let files = FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        var own: [String] = []
        for file in files {
            for (index, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated()
            where literal.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                own.append("\(file.lastPathComponent):\(index + 1)")
            }
        }
        #expect(own.isEmpty, "use AppFont.weight(_:bold:) at \(own.sorted())")
    }
}
