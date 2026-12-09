import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// Found by the accessibility audit (2026-12-04): Home's See All buttons and
/// Profile's Restore Purchases and Manage Subscription were as tall as their
/// words (17–18 points), and at accessibility sizes Home's "Recent Documents"
/// broke in the middle of a word beside See All.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class AccessibilityTargetsUITests: XCTestCase {
    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func library() async throws -> URL {
        let directory = URL(fileURLWithPath: "/tmp/papertack-a11y-targets-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let page: [LibraryStore.NewPage] = [.init(sourceSize: CGSize(width: 612, height: 792), content: .template(.lined))]
        _ = try await store.createItem(kind: .notebook, name: "Biology", pages: page, assets: [])
        _ = try await store.createItem(kind: .notebook, name: "Art History", pages: page, assets: [])
        _ = try await store.createFolder(named: "Coursework")
        return directory
    }

    private func launch(_ directory: URL, size: String? = nil, language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        let locale = ["en": "en_US", "fr": "fr_FR", "es": "es_ES"][language] ?? "en_US"
        var arguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                         "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        if let size { arguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// The whole 44 points takes the tap: the control's own frame is that
    /// tall, not only the space around it.
    func testSeeAllAndTheSubscriptionLinksAreAtLeast44PointsTall() async throws {
        let app = launch(try await library())
        defer { app.terminate() }
        for id in ["home-see-all", "home-folders-all"] {
            let control = element(id, in: app)
            XCTAssertTrue(control.waitForExistence(timeout: 30), "no \(id)")
            XCTAssertGreaterThanOrEqual(control.frame.height, 44, "\(id) is \(control.frame.height) points tall")
        }
        element("home-profile", in: app).tap()
        for id in ["pro-restore", "pro-manage"] {
            let control = element(id, in: app)
            XCTAssertTrue(control.waitForExistence(timeout: 10), "no \(id)")
            XCTAssertGreaterThanOrEqual(control.frame.height, 44, "\(id) is \(control.frame.height) points tall")
        }
    }

    /// Found by the audit at the largest text size (2026-12-04): with no
    /// bookmarks, the empty browser's privacy note stopped after a few lines
    /// ("…The…"). Xcode's own clipped-text audit must not find it cut off.
    func testAtTheLargestSizeTheBrowsersPrivacyNoteIsWhole() async throws {
        let app = launch(try await library(), size: "UICTContentSizeCategoryAccessibilityXXXL")
        defer { app.terminate() }
        if UIDevice.current.userInterfaceIdiom == .pad {
            // An iPad has the web browser in its sidebar, and no Library menu
            // (TEST_MATRIX, QA, 2026-12-04).
            let row = element("sidebar-web", in: app)
            XCTAssertTrue(row.waitForExistence(timeout: 30), "no Web Browser in the sidebar at this size")
            row.tap()
        } else {
            let menu = app.buttons["home-navigation-menu"]
            XCTAssertTrue(menu.waitForExistence(timeout: 30), "no Library menu at this size")
            menu.tap()
            let browser = element("browser-tab", in: app)
            XCTAssertTrue(browser.waitForExistence(timeout: 5), "no Web Browser in the Library menu")
            browser.tap()
        }
        let note = element("web-privacy", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 15), "no privacy note")
        var clipped: [String] = []
        try app.performAccessibilityAudit(for: .textClipped) { issue in
            if issue.element?.identifier == "web-privacy" { clipped.append(issue.compactDescription) }
            return true // the address field's placeholder is flagged too, and fits (TEST_MATRIX)
        }
        XCTAssertEqual(clipped, [], "the privacy note is cut off")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "browser-axxxl"; shot.lifetime = .keepAlways; add(shot)
    }

    private func openAllDocuments(_ app: XCUIApplication) {
        if UIDevice.current.userInterfaceIdiom == .pad {
            // An iPad has All Documents in its sidebar, and no Files tab.
            let row = element("sidebar-documents", in: app)
            XCTAssertTrue(row.waitForExistence(timeout: 30), "no All Documents in the sidebar")
            row.tap()
            return
        }
        if !element("home-files", in: app).exists, app.buttons["home-navigation-menu"].waitForExistence(timeout: 30) {
            app.buttons["home-navigation-menu"].tap() // the tab bar is a Library menu at accessibility sizes
        }
        let files = element("home-files", in: app)
        XCTAssertTrue(files.waitForExistence(timeout: 30), "no Files")
        files.tap()
        let documents = app.cells.containing(.any, identifier: "files-documents").firstMatch
        XCTAssertTrue(documents.waitForExistence(timeout: 10), "no All Documents in Files")
        documents.tap()
    }

    private func folderCard(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier != %@",
                                         "library-folder-", "library-folder-parent")).firstMatch
    }

    /// Found by the audit at the largest text size (2026-12-04): words broke
    /// in the middle in the Files tab ("Coursewo" / "rk") and the library
    /// ("Rece" / "nt", "Favor" / "ites", "Coursew" / "ork"). The Files rows
    /// show words only, the two filters stack, and a folder card is as wide
    /// as its name needs (it was a fixed 180 points, 204 with its padding).
    func testAtTheLargestSizeFilesAndTheLibraryKeepTheirWordsWhole() async throws {
        let app = launch(try await library(), size: "UICTContentSizeCategoryAccessibilityXXXL")
        defer { app.terminate() }
        if UIDevice.current.userInterfaceIdiom == .pad {
            // An iPad has no Files tab: its sidebar has shown words only at
            // accessibility sizes all along (`usesLargeSidebar`), so only the
            // library is checked there.
            openAllDocuments(app)
        } else {
            if !element("home-files", in: app).exists, app.buttons["home-navigation-menu"].waitForExistence(timeout: 30) {
                app.buttons["home-navigation-menu"].tap()
            }
            let files = element("home-files", in: app)
            XCTAssertTrue(files.waitForExistence(timeout: 30), "no Files")
            files.tap()
            XCTAssertTrue(element("sidebar-folder", in: app).waitForExistence(timeout: 10), "no folder row")
            // The folder row is the one whose word broke. The audit also flags
            // All Documents, which is whole on screen (TEST_MATRIX, slice 5).
            var clipped: [String] = []
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                if issue.element?.identifier == "sidebar-folder" { clipped.append(issue.element?.label ?? "") }
                return true
            }
            XCTAssertEqual(clipped, [], "the folder's name is cut off")
            let rows = XCTAttachment(screenshot: app.screenshot())
            rows.name = "files-axxxl"; rows.lifetime = .keepAlways; add(rows)

            let documents = app.cells.containing(.any, identifier: "files-documents").firstMatch
            XCTAssertTrue(documents.waitForExistence(timeout: 10), "no All Documents in Files")
            documents.tap()
        }
        let recent = element("library-filter-recent", in: app), favorites = element("library-filter-favorites", in: app)
        XCTAssertTrue(recent.waitForExistence(timeout: 10) && favorites.exists, "no filters")
        XCTAssertGreaterThanOrEqual(favorites.frame.minY, recent.frame.maxY - 1,
                                    "the filters are side by side: Recent \(recent.frame), Favorites \(favorites.frame)")
        let card = folderCard(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no folder card")
        XCTAssertGreaterThan(card.frame.width, 205, "the folder card is \(card.frame.width) points wide")
        let library = XCTAttachment(screenshot: app.screenshot())
        library.name = "library-axxxl"; library.lifetime = .keepAlways; add(library)
    }

    /// QA, 2026-12-04: in Spanish at the largest size "Eliminados
    /// recientemente" still broke in the middle ("recientement" / "e"), a word
    /// longer than the row, which the English test cannot see. Whole, it is
    /// two lines; broken, three. A line is taller than the row's padding, so
    /// two lines stay under twice the height of Favoritos (one line) and three
    /// go over it. The phone's Files tab only: an iPad's sidebar is wider.
    func testInSpanishAtTheLargestSizeRecentlyDeletedKeepsItsWordsWhole() async throws {
        if UIDevice.current.userInterfaceIdiom == .pad {
            throw XCTSkip("The Files tab is the phone's; an iPad's sidebar is wider.")
        }
        let app = launch(try await library(), size: "UICTContentSizeCategoryAccessibilityXXXL", language: "es")
        defer { app.terminate() }
        let menu = app.buttons["home-navigation-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 30), "no Library menu at this size")
        menu.tap()
        let files = element("home-files", in: app)
        XCTAssertTrue(files.waitForExistence(timeout: 10), "no Files in the Library menu")
        files.tap()
        let deleted = element("files-recently-deleted", in: app), favorites = element("files-favorites", in: app)
        XCTAssertTrue(deleted.waitForExistence(timeout: 10) && favorites.exists, "no Files rows")
        XCTAssertEqual(deleted.label, "Eliminados recientemente")
        XCTAssertLessThan(deleted.frame.height, favorites.frame.height * 2,
                          "Eliminados recientemente takes three lines: \(deleted.frame.height) points against Favoritos' \(favorites.frame.height)")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "files-es-axxxl"; shot.lifetime = .keepAlways; add(shot)
    }

    /// At the default size nothing of that changes: the filters side by side,
    /// a folder card 100 points wide (124 with its padding).
    func testAtTheDefaultSizeTheLibraryFiltersStaySideBySide() async throws {
        let app = launch(try await library())
        defer { app.terminate() }
        openAllDocuments(app)
        let recent = element("library-filter-recent", in: app), favorites = element("library-filter-favorites", in: app)
        XCTAssertTrue(recent.waitForExistence(timeout: 10) && favorites.exists, "no filters")
        XCTAssertEqual(favorites.frame.minY, recent.frame.minY, accuracy: 1, "the filters are not side by side")
        let card = folderCard(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no folder card")
        XCTAssertEqual(card.frame.width, 124, accuracy: 1)
    }

    /// At an accessibility size, See All goes under the heading, which keeps
    /// its words whole, rather than squeezing it beside the heading.
    func testAtAnAccessibilitySizeSeeAllGoesUnderTheHeading() async throws {
        let app = launch(try await library(), size: "UICTContentSizeCategoryAccessibilityXL")
        defer { app.terminate() }
        let heading = element("home-recent-heading", in: app)
        let seeAll = element("home-see-all", in: app)
        XCTAssertTrue(heading.waitForExistence(timeout: 30), "no Recent Documents heading")
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5), "no See All")
        XCTAssertEqual(heading.label, "Recent Documents")
        if seeAll.frame.minY < heading.frame.maxY - 2 {
            // Beside it only where both fit on one line: an iPad has the room,
            // and ViewThatFits keeps See All there (TEST_MATRIX, QA, 2026-12-04).
            // The heading is then one line, as tall as My Folders' short one.
            let oneLine = element("home-folders-heading", in: app)
            XCTAssertTrue(oneLine.waitForExistence(timeout: 5), "no My Folders heading")
            XCTAssertEqual(heading.frame.height, oneLine.frame.height, accuracy: 2,
                           "See All is beside a heading that wraps: heading \(heading.frame), See All \(seeAll.frame)")
        }
        XCTAssertGreaterThanOrEqual(seeAll.frame.height, 44)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "home-headings-axxl"; shot.lifetime = .keepAlways; add(shot)
    }

    /// The iPad's sidebar at large text, read off the screen (PM, 2026-12-08).
    /// In French the card at its foot broke "Synchronisation iCloud" in the
    /// middle of the word, beside its symbol: at XXL and XXXL in the narrow
    /// sidebar ("Synchronisatio" / "n iCloud") and at the largest
    /// accessibility size in the wide one. The audit passes that, and a
    /// height says nothing here (whole or broken, the title is two lines), so
    /// each row's own picture is read: every word of its name must be whole
    /// on one line (`WordsOnScreen`).
    func testOnAnIPadTheSidebarsWordsAreWholeAtLargeTextSizes() async throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("The sidebar is the iPad's.") }
        let directory = try await library()
        // Something in Recently Deleted, so its row has a count beside its
        // long name, as Folders has.
        let store = try LibraryStore(directory: directory)
        let page: [LibraryStore.NewPage] = [.init(sourceSize: CGSize(width: 612, height: 792), content: .template(.lined))]
        let old = try await store.createItem(kind: .notebook, name: "Old Notes", pages: page, assets: [])
        try await store.moveToRecentlyDeleted([old.id])
        let rows = ["sidebar-home", "sidebar-notes", "sidebar-documents", "sidebar-folders", "sidebar-favorites",
                    "sidebar-recently-deleted", "sidebar-web", "sidebar-wifi"]
        let cases = [("fr", "L"), ("es", "L"), ("fr", "XXL"), ("fr", "XXXL"), ("es", "XXXL"),
                     ("fr", "AccessibilityXXXL"), ("es", "AccessibilityXXXL")]
        for (language, size) in cases {
            let app = launch(directory, size: "UICTContentSizeCategory\(size)", language: language)
            let card = element("sidebar-sync", in: app)
            XCTAssertTrue(card.waitForExistence(timeout: 30), "\(language) \(size): no sidebar")
            sleep(1) // the sidebar's rows settle
            for id in rows {
                let row = element(id, in: app)
                guard row.exists else { XCTFail("\(language) \(size): no \(id)"); continue }
                let name = row.label
                XCTAssertFalse(name.isEmpty, "\(language) \(size): \(id) has no name")
                let words = try row.wordsNotWhole(of: [name])
                XCTAssertEqual(words.missing, [], "\(language) \(size): “\(name)” is on screen as \(words.read)")
            }
            let title = card.label, status = card.value as? String ?? ""
            XCTAssertFalse(title.isEmpty || status.isEmpty, "\(language) \(size): the sync card has no words")
            let words = try card.wordsNotWhole(of: [title, status])
            XCTAssertEqual(words.missing, [], "\(language) \(size): “\(title)”, “\(status)” is on screen as \(words.read)")
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "sidebar-\(language)-\(size)"; shot.lifetime = .keepAlways; add(shot)
            let folder = URL(fileURLWithPath: "/tmp/pn-sidebar-words")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(language)-\(size).png"))
            app.terminate()
        }
    }

    /// Home's quick-action cards on the iPad, read off the screen (QA,
    /// 2026-12-09). Five across whatever the room, their names broke in the
    /// middle once the row was tight: "Numérise" / "r" in French at XXL, and
    /// more of them once the sidebar grew with the text ("Templ" / "ates").
    /// The row now puts as many cards across as keep every name whole in its
    /// two lines. Each card's own picture is read (`WordsOnScreen`); at the
    /// default size the five are still one row.
    func testOnAnIPadHomesQuickActionsKeepTheirNamesWholeAtLargeTextSizes() async throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("The wide dashboard is the iPad's.") }
        let directory = try await library()
        let cards = ["home-scan", "home-new-note", "home-templates", "home-import", "home-new-folder"]
        let cases = [("en", "L"), ("fr", "L"), ("fr", "XL"), ("fr", "XXL"), ("fr", "XXXL"), ("en", "XXXL"),
                     ("es", "XXXL"), ("fr", "AccessibilityXXXL")]
        for (language, size) in cases {
            let app = launch(directory, size: "UICTContentSizeCategory\(size)", language: language)
            XCTAssertTrue(element("home-new-folder", in: app).waitForExistence(timeout: 30), "\(language) \(size): no Home")
            sleep(1) // the cards settle
            var tops: [CGFloat] = []
            for id in cards {
                let card = element(id, in: app)
                guard card.exists else { XCTFail("\(language) \(size): no \(id)"); continue }
                let name = card.label
                XCTAssertFalse(name.isEmpty, "\(language) \(size): \(id) has no name")
                let words = try card.wordsNotWhole(of: [name])
                XCTAssertEqual(words.missing, [], "\(language) \(size): “\(name)” is on screen as \(words.read)")
                tops.append(card.frame.minY)
            }
            if size == "L", let first = tops.first {
                XCTAssertTrue(tops.allSatisfy { abs($0 - first) <= 1 }, "\(language) L: the five cards are not one row: \(tops)")
            }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "home-cards-\(language)-\(size)"; shot.lifetime = .keepAlways; add(shot)
            let folder = URL(fileURLWithPath: "/tmp/pn-home-cards")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(language)-\(size).png"))
            app.terminate()
        }
    }

    /// The phone's bottom bar and Home's four cards, read off the screen at
    /// every text size from the default to the largest ordinary one and at
    /// one accessibility size, in English, French and Spanish.
    ///
    /// QA (2026-12-09): the bar's names broke in the middle in French and
    /// Spanish from the first larger size ("Navigateu" / "r", "Navegad" /
    /// "or"), and at the largest three were on two lines with their glyphs
    /// pushed up and cut. The cards kept their words whole by shrinking a
    /// long name, so "Templates" was smaller than its neighbours.
    ///
    /// Now the bar's names stop growing at the largest size at which all
    /// five are whole on one line, and the cards go four, two and two, or
    /// one across. Names in one row are one size (PM): nothing in either
    /// row scales a name down, which the test cannot see; it sees that each
    /// name is whole, the tabs are one row of one width and height, and the
    /// cards are in rows of one width. At an accessibility size the bar is
    /// the Library menu and the cards are a list.
    func testOnAPhoneTheBottomBarAndHomesCardsKeepTheirNamesWhole() async throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("The bottom bar and the four cards are the phone's.") }
        let directory = try await library()
        let cards = ["home-new-note", "home-templates", "home-import", "home-new-folder"]
        let tabs = ["home-tab", "home-notes", "library-scan", "home-files", "browser-tab"]
        let folder = URL(fileURLWithPath: "/tmp/pn-phone-names")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var notes: [String] = []
        for language in ["en", "fr", "es"] {
            for size in ["L", "XL", "XXL", "XXXL", "AccessibilityL"] {
                let at = "\(language) \(size)"
                let app = launch(directory, size: "UICTContentSizeCategory\(size)", language: language)
                XCTAssertTrue(element("home-new-folder", in: app).waitForExistence(timeout: 30), "\(at): no Home")
                sleep(1) // Home settles
                // The cards: every name whole, in rows of one width.
                var frames: [CGRect] = []
                for id in cards {
                    let card = element(id, in: app)
                    guard card.exists else { XCTFail("\(at): no \(id)"); continue }
                    let name = card.label
                    XCTAssertFalse(name.isEmpty, "\(at): \(id) has no name")
                    let words = try card.wordsNotWhole(of: [name])
                    XCTAssertEqual(words.missing, [], "\(at): the card “\(name)” is on screen as \(words.read)")
                    frames.append(card.frame)
                }
                var rows: [[CGRect]] = []
                for frame in frames {
                    if let first = rows.last?.first, abs(first.minY - frame.minY) < 2 {
                        rows[rows.count - 1].append(frame)
                    } else {
                        rows.append([frame])
                    }
                }
                let shape = rows.map(\.count)
                let accessibility = size.hasPrefix("Accessibility")
                let shapes: [[Int]] = accessibility ? [[1, 1, 1, 1]] : [[4], [2, 2], [1, 1, 1, 1]]
                XCTAssertTrue(shapes.contains(shape), "\(at): the cards are in rows of \(shape)")
                let widths = frames.map(\.width)
                let spread = (widths.max() ?? 0) - (widths.min() ?? 0)
                XCTAssertLessThan(spread, 1.5, "\(at): the cards differ in width: \(widths)")
                var note = "\(at): cards \(shape), \(widths.first.map { String(format: "%.1f", $0) } ?? "?") wide"

                if accessibility {
                    // The bar is one Library menu, with full-size names inside.
                    let menu = element("home-navigation-menu", in: app)
                    XCTAssertTrue(menu.exists, "\(at): no Library menu")
                    let words = try menu.wordsNotWhole(of: [menu.label])
                    XCTAssertEqual(words.missing, [], "\(at): the menu “\(menu.label)” is on screen as \(words.read)")
                    note += "; bar: the Library menu"
                } else {
                    var bar: [CGRect] = []
                    for id in tabs {
                        let tab = element(id, in: app)
                        guard tab.exists else { XCTFail("\(at): no \(id)"); continue }
                        let name = tab.label
                        XCTAssertFalse(name.isEmpty, "\(at): \(id) has no name")
                        let words = try tab.wordsNotWhole(of: [name])
                        XCTAssertEqual(words.missing, [], "\(at): the tab “\(name)” is on screen as \(words.read)")
                        // The whole name on one line. (Lines aren't counted: the
                        // Scan glyph is read as a letter at the larger sizes.)
                        let plain = WordsOnScreen.plain(name)
                        XCTAssertTrue(words.read.map(WordsOnScreen.plain).contains { WordsOnScreen.holds($0, plain) },
                                      "\(at): the tab “\(name)” is not on one line: \(words.read)")
                        bar.append(tab.frame)
                    }
                    if let first = bar.first {
                        // One row, every tab one width and one height: a name on
                        // two lines made its tab taller and pushed its glyph up.
                        XCTAssertTrue(bar.allSatisfy { abs($0.minY - first.minY) <= 1 && abs($0.height - first.height) <= 1 },
                                      "\(at): the tabs are not one row of one height: \(bar)")
                        let tabWidths = bar.map(\.width)
                        XCTAssertLessThan((tabWidths.max() ?? 0) - (tabWidths.min() ?? 0), 1.5, "\(at): the tabs differ in width: \(tabWidths)")
                        XCTAssertTrue(zip(bar, bar.dropFirst()).allSatisfy { $0.maxX <= $1.minX + 0.5 }, "\(at): tabs overlap: \(bar)")
                        let screen = app.windows.firstMatch.frame
                        XCTAssertTrue(bar.allSatisfy { $0.minX >= 0 && $0.maxX <= screen.maxX && $0.maxY <= screen.maxY },
                                      "\(at): a tab is off the screen: \(bar)")
                        note += String(format: "; tabs %.1f wide, %.1f tall", first.width, first.height)
                    }
                }
                notes.append(note)
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "phone-names-\(language)-\(size)"; shot.lifetime = .keepAlways; add(shot)
                try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(language)-\(size)-rows-\(shape.map(String.init).joined(separator: "-")).png"))
                app.terminate()
            }
        }
        try? notes.joined(separator: "\n").write(to: folder.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
    }
}
