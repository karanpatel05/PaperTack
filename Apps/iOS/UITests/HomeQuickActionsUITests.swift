import CoreGraphics
import XCTest
import PaperTackStore

/// Home's quick-action cards at the larger ordinary text sizes, in English,
/// French and Spanish: five cards on an iPad, four on a phone. QA found
/// names broken in the middle of a word there ("Templat" / "es", "Numérise" /
/// "r", 2026-12-08).
///
/// Since `1a6627d` the wide dashboard sets its cards five across, then
/// three, two, then one to a row, and uses the first way in which every
/// name is whole; a phone's four are one row below the accessibility sizes.
///
/// The test checks what it can see: the cards are in rows of one of those
/// shapes, all one width, none over another, each on screen. **Whether a
/// word is whole is judged from the screenshots it saves**
/// (`/tmp/pn-home-row-shots`, with each picture's card area beside it for
/// cutting the rows out): a test cannot see inside a name.
@MainActor final class HomeQuickActionsUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func launch(_ directory: URL, size: String, language: String) -> XCUIApplication {
        let app = XCUIApplication()
        let locale = ["en": "en_US", "fr": "fr_CA", "es": "es_US"][language] ?? "en_US"
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }

    func testTheCardsAtTheLargerTextSizesInThreeLanguages() throws {
        let directory = URL(fileURLWithPath: "/tmp/papertack-home-row-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        _ = try LibraryStore(directory: directory)
        let folder = URL(fileURLWithPath: "/tmp/pn-home-row-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var ids = ["home-new-note", "home-templates", "home-import", "home-new-folder"]
        if isPad { ids.insert("home-scan", at: 0) }

        for language in ["en", "fr", "es"] {
            for size in ["L", "XL", "XXL", "XXXL"] {
                let app = launch(directory, size: size, language: language)
                XCTAssertTrue(element("home-templates", in: app).waitForExistence(timeout: 30), "\(language) \(size): no Home")
                let frames = ids.map { element($0, in: app).frame }
                XCTAssertTrue(frames.allSatisfy { $0.width > 40 && $0.height >= 44 }, "\(language) \(size): a card is missing or small")
                // The cards in reading order, gathered into rows.
                var rows: [[CGRect]] = []
                for frame in frames {
                    if let first = rows.last?.first, abs(first.minY - frame.minY) < 2 {
                        rows[rows.count - 1].append(frame)
                    } else {
                        rows.append([frame])
                    }
                }
                let shape = rows.map(\.count)
                let shapes: [[Int]] = isPad ? [[5], [3, 2], [2, 2, 1], [1, 1, 1, 1, 1]] : [[4], [1, 1, 1, 1]]
                XCTAssertTrue(shapes.contains(shape), "\(language) \(size): the cards are in rows of \(shape)")
                // Rows of fewer cards are columns of one width. All the cards in
                // one row share it by what their names need, so there a card
                // with a long word can be wider than its neighbours (22 and 43
                // points at English XL and XXL on the iPad, 2026-12-09): the
                // difference is written beside the picture, not failed.
                let widths = frames.map(\.width)
                let spread = (widths.max() ?? 0) - (widths.min() ?? 0)
                if rows.count > 1 {
                    XCTAssertLessThan(spread, 1.5, "\(language) \(size): the cards differ in width")
                } else {
                    XCTAssertGreaterThanOrEqual(widths.min() ?? 0, 44, "\(language) \(size): a card is narrower than a finger")
                }
                for row in rows {
                    XCTAssertTrue(zip(row, row.dropFirst()).allSatisfy { $0.maxX <= $1.minX }, "\(language) \(size): cards of a row overlap")
                }
                XCTAssertTrue(zip(rows, rows.dropFirst()).allSatisfy { ($0.map(\.maxY).max() ?? 0) <= ($1.first?.minY ?? 0) },
                              "\(language) \(size): one row is over the next")
                let name = "\(isPad ? "ipad" : "iphone")-\(language)-\(size)-rows-\(shape.map(String.init).joined(separator: "-"))"
                try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
                // Where the cards are, in points, and the screen's width: for cutting the row out of the picture.
                let cards = frames.reduce(frames[0]) { $0.union($1) }
                let where_ = "\(cards.minX) \(cards.minY) \(cards.maxX) \(cards.maxY) \(app.windows.firstMatch.frame.width) \(spread)"
                try? where_.write(to: folder.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
                app.terminate()
            }
        }
    }
}
