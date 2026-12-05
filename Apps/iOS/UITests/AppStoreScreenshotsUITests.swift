import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// Makes the App Store screenshots (owner, 2026-12-04: "Yes go ahead"). Skips
/// unless the runner is given an output folder:
///
///     TEST_RUNNER_PAPERTACK_SHOTS_OUT=<dir> TEST_RUNNER_PAPERTACK_SHOTS_LIBRARY=/tmp/pt-appstore-lib- \
///     scripts/ui-test-one.sh --device <udid> AppStoreScreenshotsUITests
///
/// The libraries `<prefix>en`, `<prefix>fr` and `<prefix>es` are seeded first
/// from `Samples/` by the seeder, with names in each language (see
/// `docs/screenshots/appstore/README.md`). This adds a notebook of synthetic
/// handwriting and synthetic markup on the letter, nobody's real hand.
@MainActor final class AppStoreScreenshotsUITests: XCTestCase {
    private struct Words {
        let letter, notebook, margin: String
        let notes: String
    }

    private let words: [String: Words] = [
        "en": Words(letter: "Welcome Letter", notebook: "Meeting Notes", margin: "important",
                    notes: "notes for monday\nbuy paper\nsend the draft"),
        "fr": Words(letter: "Lettre de bienvenue", notebook: "Notes de réunion", margin: "important",
                    notes: "notes du lundi\nacheter du papier\nenvoyer le brouillon"),
        "es": Words(letter: "Carta de bienvenida", notebook: "Notas de reunión", margin: "importante",
                    notes: "notas del lunes\ncomprar papel\nenviar el borrador"),
    ]

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func testAppStoreScreenshots() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let out = environment["PAPERTACK_SHOTS_OUT"], let prefix = environment["PAPERTACK_SHOTS_LIBRARY"] else {
            throw XCTSkip("Set TEST_RUNNER_PAPERTACK_SHOTS_OUT and TEST_RUNNER_PAPERTACK_SHOTS_LIBRARY to make the screenshots.")
        }
        let languages = environment["PAPERTACK_SHOTS_LANGUAGES"]?.split(separator: ",").map(String.init) ?? ["en", "fr", "es"]
        for language in languages {
            let library = URL(fileURLWithPath: prefix + language)
            let words = try XCTUnwrap(self.words[language])
            try await prepare(library, words: words)
            let folder = URL(fileURLWithPath: out).appendingPathComponent(language)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try shoot(library, language: language, words: words, into: folder)
        }
    }

    // MARK: - The library's synthetic additions

    private func ink(_ points: [CGPoint], on page: PageID, z: String, tool: InkStroke.Tool = .pen,
                     color: RGBAColor = .init(red: 0.1, green: 0.16, blue: 0.4), width: Double = 2.6) -> PageObject {
        PageObject(pageID: page, zKey: z,
                   payload: .ink(InkStroke(tool: tool, color: color, width: width, points: points.map { InkPoint(x: $0.x, y: $0.y) })),
                   modifiedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    private func prepare(_ library: URL, words: Words) async throws {
        let store = try LibraryStore(directory: library)
        let items = try await store.items(in: .all)
        // The letter: its total highlighted, a word circled and a note beside it.
        if let letter = items.first(where: { $0.item.name == words.letter })?.item,
           let page = try await store.pages(of: letter.id).first, try await store.objects(on: page.id).isEmpty {
            let yellow = RGBAColor(red: 1, green: 0.82, blue: 0) // the highlighter adds its own translucency
            try await store.saveObject(ink([CGPoint(x: 70, y: 180), CGPoint(x: 250, y: 181)], on: page.id, z: "m000",
                                     tool: .highlighter, color: yellow, width: 16))
            try await store.saveObject(ink([CGPoint(x: 70, y: 158), CGPoint(x: 400, y: 159)], on: page.id, z: "m001",
                                     tool: .highlighter, color: yellow, width: 16))
            let circle = (0...36).map { step -> CGPoint in
                let angle = Double(step) / 36 * 2 * .pi
                return CGPoint(x: 160 + 108 * cos(angle), y: 180 + 20 * sin(angle))
            }
            try await store.saveObject(ink(circle, on: page.id, z: "m002", color: .init(red: 0.85, green: 0.15, blue: 0.2)))
            for (index, path) in try SyntheticHandwriting.strokes(words.margin, origin: CGPoint(x: 330, y: 250), size: 22).enumerated() {
                try await store.saveObject(ink(path, on: page.id, z: String(format: "m1%02d", index),
                                         color: .init(red: 0.85, green: 0.15, blue: 0.2)))
            }
            try await store.saveObject(ink([CGPoint(x: 325, y: 238), CGPoint(x: 275, y: 200)], on: page.id, z: "m200",
                                     color: .init(red: 0.85, green: 0.15, blue: 0.2)))
        }
        // A notebook written by hand.
        if !items.contains(where: { $0.item.name == words.notebook }) {
            let lined: [LibraryStore.NewPage] = [.init(sourceSize: CGSize(width: 612, height: 792), content: .template(.lined))]
            let notebook = try await store.createItem(kind: .notebook, name: words.notebook, pages: lined, assets: [])
            let pages = try await store.pages(of: notebook.id)
            let page = try XCTUnwrap(pages.first)
            for (index, path) in try SyntheticHandwriting.strokes(words.notes, origin: CGPoint(x: 70, y: 150), size: 22).enumerated() {
                try await store.saveObject(ink(path, on: page.id, z: String(format: "h%03d", index)))
            }
        }
    }

    // MARK: - The screens

    private func launch(_ library: URL, language: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let locale = ["en": "en_US", "fr": "fr_CA", "es": "es_MX"][language] ?? "en_US"
        app.launchArguments = ["-PaperTackLibraryPath", library.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + extra
        app.launch()
        return app
    }

    private func save(_ name: String, in folder: URL) throws {
        sleep(2) // animations and thumbnails settle
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func shoot(_ library: URL, language: String, words: Words, into folder: URL) throws {
        var app = launch(library, language: language)
        XCTAssertTrue(element("home-profile", in: app).waitForExistence(timeout: 30), "\(language): no Home")
        try save("01-home", in: folder)
        if isPad {
            element("sidebar-documents", in: app).tap()
        } else {
            element("home-files", in: app).tap()
            let documents = app.cells.containing(.any, identifier: "files-documents").firstMatch
            XCTAssertTrue(documents.waitForExistence(timeout: 10), "\(language): no All Documents")
            documents.tap()
        }
        XCTAssertTrue(element("library-filter-recent", in: app).waitForExistence(timeout: 10), "\(language): no library")
        // The grid: the first of the layout control's two segments.
        let layout = element("library-layout", in: app)
        if layout.exists, layout.buttons.count == 2 { layout.buttons.element(boundBy: 0).tap() }
        try save("02-library", in: folder)
        app.terminate()

        for name in ["03-markup", "04-notebook", "05-document-tools", "06-reading"] {
            let item = name == "04-notebook" ? words.notebook : words.letter
            app = launch(library, language: language, extra: ["-PaperTackDebugOpenItem", item])
            let panels = element("editor-panels", in: app)
            XCTAssertTrue(panels.waitForExistence(timeout: 30), "\(language): \(item) did not open")
            sleep(2) // an iPad opens with Document Tools beside the page
            let tools = element("pdf-tools-list", in: app)
            switch name {
            case "05-document-tools":
                if !tools.exists { panels.tap() }
                XCTAssertTrue(tools.waitForExistence(timeout: 10), "\(language): no Document Tools")
            case "06-reading":
                let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", item)).firstMatch
                XCTAssertTrue(title.waitForExistence(timeout: 10), "\(language): no title menu")
                title.tap()
                // A menu's items lose their identifiers: found by their words.
                let label = ["en": "Reading View", "fr": "Mode lecture", "es": "Vista de lectura"][language] ?? "Reading View"
                let reading = app.buttons[label].firstMatch
                XCTAssertTrue(reading.waitForExistence(timeout: 10), "\(language): no Reading View")
                reading.tap()
                sleep(2)
            default:
                if tools.exists { panels.tap() } // the page itself, as large as it goes
            }
            try save(name, in: folder)
            app.terminate()
        }
    }
}
