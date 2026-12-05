import XCTest
import PaperTackCore
import PaperTackStore

/// Smart names (PM, 2026-12-04: free): a document imported through the same
/// path as the file picker opens with a name drawn from its words, and the
/// folder it might go in; nothing changes until the person takes it.
///
/// `-PaperTackDebugAI fake` puts core's scripted model behind the real engine
/// and screen: its name is the first line ("Invoice 2041"), its folder the
/// first one named in the text ("Northwind").
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class NameSuggestionUITests: XCTestCase {
    private struct Seeded {
        let library: URL
        let file: URL
        let store: LibraryStore
        let folder: FolderID
    }

    private func seed(pages: [String] = ["Invoice 2041\nNorthwind Joinery\nTotal 120.00", "Thank you for your order."]) async throws -> Seeded {
        let library = URL(fileURLWithPath: "/tmp/papertack-names-\(UUID())")
        let files = URL(fileURLWithPath: "/tmp/papertack-names-file-\(UUID())")
        addTeardownBlock {
            try? FileManager.default.removeItem(at: library)
            try? FileManager.default.removeItem(at: files)
        }
        let store = try LibraryStore(directory: library)
        let folder = try await store.createFolder(named: "Northwind")
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        let file = files.appendingPathComponent("scan_0012.pdf")
        try SyntheticDocuments.textPDF(pages: pages).write(to: file)
        return Seeded(library: library, file: file, store: store, folder: folder.id)
    }

    /// Imports the file, answers where it goes (Home), and waits for the editor.
    private func importFile(_ seeded: Seeded, ai: String?, language: String = "en", size: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-PaperTackLibraryPath", seeded.library.path, "-PaperTackDebugSkipWelcome", "YES",
                         "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "\(language)_\(language.uppercased())",
                         "-PaperTackDebugImportFile", seeded.file.path]
        if let ai { arguments += ["-PaperTackDebugAI", ai] }
        if let size { arguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.buttons["import-location-save"].waitForExistence(timeout: 20), "no destination sheet")
        app.buttons["import-location-save"].tap()
        XCTAssertTrue(app.images["document-page-image"].waitForExistence(timeout: 30), "the import did not open")
        return app
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
        let folder = URL(fileURLWithPath: "/tmp/pn-name-suggestion")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func imported(_ store: LibraryStore) async throws -> PaperTackCore.LibraryItem {
        let items = try await store.items(in: .all)
        return try XCTUnwrap(items.first?.item, "nothing imported")
    }

    func testAfterAnImportANameFromItsWordsIsOfferedAndTaken() async throws {
        let seeded = try await seed()
        let app = importFile(seeded, ai: "fake")
        defer { app.terminate() }
        let bar = element("name-suggestion", in: app)
        XCTAssertTrue(bar.waitForExistence(timeout: 20), "no name suggested")
        XCTAssertEqual(element("name-suggestion-title", in: app).label, "Invoice 2041")
        let folder = app.switches["name-suggestion-folder"]
        XCTAssertTrue(folder.exists, "no folder offered")
        XCTAssertEqual(folder.label, "Move to “Northwind”")
        XCTAssertEqual(folder.value as? String, "1", "the folder is offered switched on")
        XCTAssertFalse(app.switches["name-suggestion-label"].exists, "the scripted model gives no label")
        snap(app, "offered-en")
        // Nothing has changed yet.
        var item = try await imported(seeded.store)
        XCTAssertEqual(item.name, "scan_0012")
        XCTAssertNil(item.folderID)

        app.buttons["name-suggestion-apply"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "the bar stayed after Use Name")
        XCTAssertTrue(app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Invoice 2041")).firstMatch
            .waitForExistence(timeout: 10), "the title did not change")
        item = try await imported(seeded.store)
        XCTAssertEqual(item.name, "Invoice 2041")
        XCTAssertEqual(item.folderID, seeded.folder, "not moved to Northwind")
    }

    func testTheFolderCanBeLeftOutAndNotNowChangesNothing() async throws {
        do {
            let seeded = try await seed()
            let app = importFile(seeded, ai: "fake")
            let folder = app.switches["name-suggestion-folder"]
            XCTAssertTrue(folder.waitForExistence(timeout: 20), "no folder offered")
            folder.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            XCTAssertEqual(folder.value as? String, "0", "the folder could not be left out")
            app.buttons["name-suggestion-apply"].tap()
            XCTAssertTrue(element("name-suggestion", in: app).waitForNonExistence(timeout: 10))
            let item = try await imported(seeded.store)
            XCTAssertEqual(item.name, "Invoice 2041")
            XCTAssertNil(item.folderID, "moved although the folder was switched off")
            app.terminate()
        }
        let seeded = try await seed()
        let app = importFile(seeded, ai: "fake")
        defer { app.terminate() }
        let bar = element("name-suggestion", in: app)
        XCTAssertTrue(bar.waitForExistence(timeout: 20), "no name suggested")
        app.buttons["name-suggestion-dismiss"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "the bar stayed after Not Now")
        let item = try await imported(seeded.store)
        XCTAssertEqual(item.name, "scan_0012")
        XCTAssertNil(item.folderID)
    }

    /// Where on-device AI can't run there is no bar at all, and none for a
    /// document without words (nothing is recognised just to name it).
    func testNothingIsOfferedWithoutOnDeviceAIOrWithoutWords() async throws {
        for ai in ["aiOff", "notEligible", "notReady"] {
            let seeded = try await seed()
            let app = importFile(seeded, ai: ai)
            XCTAssertFalse(element("name-suggestion", in: app).waitForExistence(timeout: 6), "\(ai): a name was suggested")
            app.terminate()
        }
        let blank = try await seed(pages: [""])
        let app = importFile(blank, ai: "fake")
        defer { app.terminate() }
        XCTAssertFalse(element("name-suggestion", in: app).waitForExistence(timeout: 6), "a page without words was named")
        let item = try await imported(blank.store)
        XCTAssertEqual(item.name, "scan_0012")
    }

    /// Apple's own model, where the simulator runs it (no debug choice): what
    /// it suggests is recorded, not judged here, and nothing changes before the
    /// person takes it. Where it does not run, there is no bar.
    func testWithApplesModelNothingChangesUntilTaken() async throws {
        let seeded = try await seed()
        let app = importFile(seeded, ai: nil)
        defer { app.terminate() }
        let bar = element("name-suggestion", in: app)
        let offered = bar.waitForExistence(timeout: 45)
        var record = offered ? "title: \(element("name-suggestion-title", in: app).label)" : "no suggestion"
        if offered, app.switches["name-suggestion-folder"].exists { record += " | \(app.switches["name-suggestion-folder"].label)" }
        if offered, app.switches["name-suggestion-label"].exists { record += " | \(app.switches["name-suggestion-label"].label)" }
        try? record.write(toFile: "/tmp/pn-name-suggestion-real.txt", atomically: true, encoding: .utf8)
        if offered { snap(app, "offered-apple-model") }
        let item = try await imported(seeded.store)
        XCTAssertEqual(item.name, "scan_0012", "renamed without being asked")
        XCTAssertNil(item.folderID, "moved without being asked")
    }

    /// French and Spanish at the largest text size: the bar's words whole,
    /// its buttons reachable, and taking the name works.
    func testInFrenchAndSpanishAtTheLargestSize() async throws {
        let words = [("fr", "Nom suggéré", "Déplacer dans «\u{00A0}Northwind\u{00A0}»", "Plus tard", "Utiliser ce nom"),
                     ("es", "Nombre sugerido", "Mover a “Northwind”", "Ahora no", "Usar este nombre")]
        for (language, header, move, notNow, use) in words {
            let seeded = try await seed()
            let app = importFile(seeded, ai: "fake", language: language, size: "UICTContentSizeCategoryAccessibilityXXXL")
            let bar = element("name-suggestion", in: app)
            XCTAssertTrue(bar.waitForExistence(timeout: 20), "\(language): no name suggested")
            XCTAssertEqual(element("name-suggestion-header", in: app).label, header, language)
            XCTAssertEqual(app.switches["name-suggestion-folder"].label, move, language)
            let dismiss = app.buttons["name-suggestion-dismiss"], apply = app.buttons["name-suggestion-apply"]
            XCTAssertEqual(dismiss.label, notNow, language)
            XCTAssertEqual(apply.label, use, language)
            var clipped: [String] = []
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                if let found = issue.element, found.identifier.hasPrefix("name-suggestion") || [header, move, notNow, use].contains(found.label) {
                    clipped.append("\(found.identifier) \(found.label)")
                }
                return true // the rest of the editor is not this check's
            }
            XCTAssertEqual(clipped, [], "\(language): the bar's words are cut off")
            snap(app, "offered-\(language)-axxxl")
            // In sight without scrolling: only the bar's words scroll.
            XCTAssertTrue(apply.isHittable && dismiss.isHittable, "\(language): the buttons are out of sight")
            XCTAssertLessThan(bar.frame.height, app.frame.height * 0.6, "\(language): the bar covers most of the page")
            XCTAssertGreaterThanOrEqual(apply.frame.height, 44, "\(language): \(use) is under 44 points")
            apply.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "\(language): the bar stayed")
            let item = try await imported(seeded.store)
            XCTAssertEqual(item.name, "Invoice 2041", language)
            app.terminate()
        }
    }
}
