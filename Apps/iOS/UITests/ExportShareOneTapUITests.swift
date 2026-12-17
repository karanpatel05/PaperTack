import XCTest
import PaperTackCore
import PaperTackStore

/// One tap on Export's Share makes the file and then shows the share sheet:
/// no second tap. Video Engine's iPad capture (build `d4c1df4`) saw the first
/// tap end on "Ready: 473 KB" and the sheet only after a third tap (the PM,
/// 2026-12-16). One tap was enough on the iPhone and the 13-inch iPad at both
/// sizes; the iPad's first share sheet of a launch came about 3.7 s after
/// "Ready", and a tap in that gap asked for the sheet again. So, the PM's
/// ruling: Share stays off from the tap until its sheet is closed, and while
/// the sheet loads the bar says so, not "Ready". The tests watch a quarter
/// second at a time; a three-page export is made before the first look, so
/// its progress is not timed. The sheet counts as up once its container is in
/// the tree: its list (`ActivityListView`) came up to 1.6 s after the sheet
/// was on screen on the iPhone. `-PaperTackDebugShareDelay 3` (debug builds
/// only) holds the sheet back as the iPad's first one was, so the iPhone shows
/// the opening line and a second tap can land on Share.
@MainActor final class ExportShareOneTapUITests: XCTestCase {
    private static let openingLines = ["en": "Opening share sheet…", "fr": "Ouverture du partage…", "es": "Abriendo Compartir…"]

    private func openExport(language: String = "en", largest: Bool, extra: [String] = []) async throws -> XCUIApplication {
        let directory = URL(fileURLWithPath: "/tmp/papertack-share-one-tap-\(UUID())")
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
                               "-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_US"]
            + (largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : []) + extra
        app.launch()
        if !app.buttons["export-format-pdf"].waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(app.buttons["export-format-pdf"].waitForExistence(timeout: 30), "the export did not open")
        return app
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func said(_ time: TimeInterval?) -> String { time.map { String(format: "%.2f s", $0) } ?? "never" }

    /// The share sheet is on screen: its container, or its list.
    private func sheetIsUp(_ app: XCUIApplication) -> Bool {
        app.otherElements["ShareSheet.RemoteContainerView"].exists || app.otherElements["ActivityListView"].exists
    }

    private func waitForTheSheet(_ app: XCUIApplication, timeout: TimeInterval = 30) async throws -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if sheetIsUp(app) { return true }
            try await Task.sleep(for: .milliseconds(250))
        }
        return sheetIsUp(app)
    }

    private static let shareDelay = ["-PaperTackDebugShareDelay", "3"]

    /// The share sheet, closed without sharing: its close button on a phone,
    /// a tap outside its popover on an iPad.
    private func closeTheSheet(_ app: XCUIApplication) async throws {
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 30), "the share sheet's list never came")
        let sheet = app.otherElements["ActivityListView"]
        let close = app.buttons["Close"].firstMatch
        if close.exists, close.isHittable {
            close.tap()
        } else if app.otherElements["PopoverDismissRegion"].exists {
            app.otherElements["PopoverDismissRegion"].tap()
        } else {
            sheet.swipeDown(velocity: .fast)
        }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "the share sheet did not close")
        let start = Date()
        while sheetIsUp(app), Date().timeIntervalSince(start) < 10 { try await Task.sleep(for: .milliseconds(250)) }
        XCTAssertFalse(sheetIsUp(app), "the share sheet's container stayed after it closed")
    }

    private func shareOnce(largest: Bool, _ label: String) async throws {
        let app = try await openExport(largest: largest)
        defer { app.terminate() }
        let share = app.buttons["export-destination-share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10) && share.isEnabled, "no Share button to tap (\(label))")
        let ready = app.descendants(matching: .any)["export-ready"]
        let start = Date()
        share.tap()
        var sawReady: TimeInterval?, sawSheet: TimeInterval?
        while Date().timeIntervalSince(start) < 30 {
            let now = Date().timeIntervalSince(start)
            if sawReady == nil, ready.exists { sawReady = now; snap(app, "\(label)-ready") }
            if sheetIsUp(app) { sawSheet = now; break }
            try await Task.sleep(for: .milliseconds(250))
        }
        snap(app, "\(label)-after-one-tap")
        let timeline = "Ready \(said(sawReady)), share sheet \(said(sawSheet))"
        XCTAssertNotNil(sawSheet, "one tap on Share did not show the share sheet within 30 s (\(label)): \(timeline)")
        XCTContext.runActivity(named: "\(label): \(timeline)") { _ in }
    }

    func testOneTapOnShareShowsTheShareSheet() async throws {
        try await shareOnce(largest: false, "default")
    }

    func testOneTapOnShareShowsTheShareSheetAtTheLargestTextSize() async throws {
        try await shareOnce(largest: true, "largest")
    }

    /// From the tap until its sheet is closed, Share is off; the bar says the
    /// sheet is opening, and Ready only after that; a second tap while the
    /// sheet is held back gives one sheet, and none comes back after it is
    /// closed. Nothing here is timed against the sheet's place in the tree,
    /// which came up to 1.7 s after the sheet was on screen on the iPhone.
    func testShareWaitsForItsSheetAndSaysItIsOpening() async throws {
        let app = try await openExport(largest: false, extra: Self.shareDelay)
        defer { app.terminate() }
        let share = app.buttons["export-destination-share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10) && share.isEnabled, "no Share button to tap")
        let list = app.otherElements["ActivityListView"]
        let ready = app.descendants(matching: .any)["export-ready"]
        let opening = app.descendants(matching: .any)["export-share-opening"]
        let start = Date()
        share.tap()
        var sawOpening: TimeInterval?, sawReady: TimeInterval?, enabledAgain: TimeInterval?
        var secondTap: TimeInterval?, sawList: TimeInterval?
        while Date().timeIntervalSince(start) < 30 {
            let now = Date().timeIntervalSince(start)
            if sawOpening == nil, opening.exists { sawOpening = now; snap(app, "opening") }
            if sawReady == nil, ready.exists { sawReady = now; snap(app, "ready") }
            if enabledAgain == nil, share.exists, share.isEnabled { enabledAgain = now }
            if sawOpening != nil, secondTap == nil, share.exists, share.isHittable { secondTap = now; share.tap() }
            if list.exists { sawList = now; break }
            try await Task.sleep(for: .milliseconds(250))
        }
        let timeline = "opening line \(said(sawOpening)), Ready \(said(sawReady)), Share on again \(said(enabledAgain)), "
            + "second tap \(said(secondTap)), the sheet's list \(said(sawList))"
        XCTContext.runActivity(named: timeline) { _ in }
        XCTAssertNotNil(sawList, "the share sheet did not come: \(timeline)")
        XCTAssertNotNil(sawOpening, "the bar never said the share sheet was opening: \(timeline)")
        if let sawReady, let sawOpening {
            XCTAssertGreaterThan(sawReady, sawOpening, "the bar said Ready before it said the sheet was opening: \(timeline)")
        }
        XCTAssertNil(enabledAgain, "Share was on again before its sheet was closed: \(timeline)")
        guard sawList != nil else { return }
        XCTAssertFalse(share.isEnabled, "Share was on while its sheet was up: \(timeline)")
        try await closeTheSheet(app)
        try await Task.sleep(for: .seconds(5))
        XCTAssertFalse(sheetIsUp(app), "a second share sheet came after the first was closed: \(timeline)")
    }

    /// Closed without sharing, the sheet gives Share back, the bar says Ready,
    /// and Share opens the sheet again.
    func testShareComesBackWhenItsSheetIsClosed() async throws {
        let app = try await openExport(largest: false)
        defer { app.terminate() }
        let share = app.buttons["export-destination-share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10) && share.isEnabled, "no Share button to tap")
        share.tap()
        let cameUp = try await waitForTheSheet(app)
        XCTAssertTrue(cameUp, "the share sheet did not come")
        try await closeTheSheet(app)
        let ready = app.descendants(matching: .any)["export-ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 5), "the bar did not say Ready once the sheet was closed")
        let back = NSPredicate(format: "isEnabled == true")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: back, object: share)], timeout: 5), .completed,
                       "Share did not come back once its sheet was closed")
        snap(app, "share-back")
        share.tap()
        let cameAgain = try await waitForTheSheet(app)
        XCTAssertTrue(cameAgain, "Share did not open the sheet again")
    }

    /// The opening line, in each language, at the default size and the
    /// largest: on screen while the sheet loads, and every word of it whole.
    func testTheOpeningLineIsWholeInEveryLanguage() async throws {
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            for largest in [false, true] {
                let label = "\(language)-\(largest ? "xxxl" : "default")"
                let app = try await openExport(language: language, largest: largest, extra: Self.shareDelay)
                let share = app.buttons["export-destination-share"].firstMatch
                XCTAssertTrue(share.waitForExistence(timeout: 10), "no Share button (\(label))")
                share.tap()
                let opening = app.descendants(matching: .any)["export-share-opening"]
                guard opening.waitForExistence(timeout: 20) else {
                    broken.append("\(label): the opening line was never on screen")
                    app.terminate(); continue
                }
                let picture = opening.screenshot().image
                let shot = XCTAttachment(image: picture)
                shot.name = "opening-\(label)"; shot.lifetime = .keepAlways; add(shot)
                let read = try WordsOnScreen.lines(in: picture)
                let missing = WordsOnScreen.notWhole(Self.openingLines[language, default: ""], in: read)
                if !missing.isEmpty { broken.append("\(label): \(missing) (read: \(read))") }
                app.terminate()
            }
        }
        XCTAssertTrue(broken.isEmpty, "The opening line:\n" + broken.joined(separator: "\n"))
    }
}
