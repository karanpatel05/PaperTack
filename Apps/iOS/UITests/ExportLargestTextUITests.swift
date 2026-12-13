import XCTest
import PaperTackCore
import PaperTackStore

/// The Export panel (iPad) and sheet (iPhone) at the largest text size: the
/// document's name and the bar's buttons keep their words whole, read from
/// the picture (`WordsOnScreen`). On the 13-inch at AccessibilityXXXL the
/// name broke as "Stateme / nt" beside its cover, and the bar's tiles as
/// "Sav / e t…", "Co / py" and "Sh / are" (QA 3, 2026-12-12).
@MainActor final class ExportLargestTextUITests: XCTestCase {
    /// The words each element must show whole, by language.
    private static let words: [String: [String: [String]]] = [
        "en": ["export-document": ["Statement", "pages"], "export-destination-save": ["Save to Files"],
               "export-destination-copy": ["Copy"], "export-destination-share": ["Share"]],
        "fr": ["export-document": ["Statement", "pages"], "export-destination-save": ["Enregistrer dans Fichiers"],
               "export-destination-copy": ["Copier"], "export-destination-share": ["Partager"]],
        "es": ["export-document": ["Statement", "páginas"], "export-destination-save": ["Guardar en Archivos"],
               "export-destination-copy": ["Copiar"], "export-destination-share": ["Compartir"]],
    ]

    /// The element named `id`. The document card had no identifier before
    /// this test (2026-12-12): there it is the element whose combined label
    /// starts with the name, so the test reads the same card on either build.
    private static func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let named = app.descendants(matching: .any)[id].firstMatch
        guard id == "export-document", !named.waitForExistence(timeout: 5) else { return named }
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Statement' AND label CONTAINS ','")).firstMatch
    }

    private func openExport(_ language: String) async throws -> XCUIApplication {
        let directory = URL(fileURLWithPath: "/tmp/papertack-export-largest-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: ["One", "Two", "Three"]), kind: .pdf,
                                           originalFilename: "Statement.pdf")
        _ = try await store.createItem(kind: .document, name: "Statement", pages: (0..<3).map {
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: $0))
        }, assets: [asset])
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Statement", "-PaperTackDebugShowExport", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_US",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        if !app.buttons["export-format-pdf"].waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(app.buttons["export-format-pdf"].waitForExistence(timeout: 30), "\(language): the export did not open")
        return app
    }

    func testTheNameAndTheBarKeepTheirWordsWholeAtTheLargestTextSize() async throws {
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            let app = try await openExport(language)
            for (id, texts) in Self.words[language, default: [:]].sorted(by: { $0.key < $1.key }) {
                let element = Self.element(id, in: app)
                guard element.waitForExistence(timeout: 10) else { broken.append("\(language) \(id): not found"); continue }
                // The name heads the form and the bar is pinned: both are in
                // sight when the panel opens; nothing is scrolled.
                let shot = XCTAttachment(screenshot: element.screenshot())
                shot.name = "\(language)-\(id)"; shot.lifetime = .keepAlways; add(shot)
                let (missing, read) = try element.wordsNotWhole(of: texts)
                if !missing.isEmpty { broken.append("\(language) \(id): \(missing) (read: \(read))") }
            }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "\(language)-export-largest"; shot.lifetime = .keepAlways; add(shot)
            // For the record: how much of the screen the bar's buttons take.
            let screen = app.windows.firstMatch.frame
            let top = ["save", "copy", "share"].map { app.buttons["export-destination-\($0)"].frame.minY }.min() ?? screen.maxY
            print(String(format: "ExportLargestText %@: the bar's buttons take %.0f of %.0f points (%.0f%%)",
                         language, screen.maxY - top, screen.height, 100 * (screen.maxY - top) / screen.height))
            app.terminate()
        }
        XCTAssertTrue(broken.isEmpty, "Not whole at the largest text size:\n" + broken.joined(separator: "\n"))
    }
}
