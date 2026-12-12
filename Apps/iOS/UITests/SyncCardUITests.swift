import XCTest
import PaperTackCore
import PaperTackStore

/// When PaperTack's data is removed from iCloud on another device, sync is
/// turned off here and the library keeps the reason. The sync card in
/// Settings says so, also after the app is opened again, until the reader
/// dismisses it; everything stays on the device. A build made without
/// iCloud shows it too (a library can come from a build that had it), beside
/// its "not set up" line, which is how a test reaches it.
@MainActor final class SyncCardUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// A library whose sync went off because iCloud's data was removed.
    private func library() async throws -> (URL, LibraryStore) {
        let directory = URL(fileURLWithPath: "/tmp/papertack-synccard-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        _ = try await store.createItem(kind: .notebook, name: "Journal", pages: [
            .init(sourceSize: CGSize(width: 600, height: 800), content: .template(.blank)),
        ], assets: [])
        try await store.syncSetMetaString(SyncMetaKey.stoppedBecause, SyncMetaKey.cloudDataDeleted)
        return (directory, store)
    }

    private func launch(_ directory: URL, language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    /// Settings, opened from the sidebar's sync card, scrolled until the
    /// sync section is in reach.
    private func openSyncSettings(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let card = app.descendants(matching: .any)["sidebar-sync"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30), "no sync card in the sidebar", file: file, line: line)
        card.tap()
        let notSetUp = app.descendants(matching: .any)["sync-not-configured"].firstMatch
        for _ in 0..<14 where !(notSetUp.exists && notSetUp.isHittable) { app.swipeUp() }
        XCTAssertTrue(notSetUp.exists, "the sync section is not in Settings", file: file, line: line)
        return notSetUp
    }

    func testTheCardSaysWhySyncWentOffAndCanBeDismissed() async throws {
        try XCTSkipUnless(isPad, "the route from the sidebar's sync card is an iPad's")
        let (directory, store) = try await library()
        var app = launch(directory)
        let notSetUp = openSyncSettings(app)
        let issue = app.descendants(matching: .any)["sync-issue"].firstMatch
        let dismiss = app.buttons["sync-issue-dismiss"]
        for _ in 0..<4 where !(dismiss.exists && dismiss.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(issue.exists, "the card does not say why sync is off")
        XCTAssertTrue(issue.label.contains("iCloud") && issue.label.contains("still on this device"),
                      "the reason does not say what was removed and what stays: “\(issue.label)”")
        XCTAssertFalse(issue.label.contains("Turn sync on"), "the card tells the reader to turn on a sync this build does not have")
        XCTAssertTrue(notSetUp.exists, "the “not set up” line went")
        XCTAssertTrue(dismiss.exists && dismiss.isHittable, "nothing to dismiss the reason with")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "sync-card-reason"; shot.lifetime = .keepAlways; add(shot)

        dismiss.tap()
        XCTAssertTrue(issue.waitForNonExistence(timeout: 5), "the reason stayed after Dismiss")
        XCTAssertFalse(dismiss.exists, "Dismiss stayed")
        XCTAssertTrue(notSetUp.exists, "the “not set up” line went with the reason")
        var kept: String? = "?"
        for _ in 0..<20 {
            kept = try await store.syncMetaString(SyncMetaKey.stoppedBecause)
            if kept == nil { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        XCTAssertNil(kept, "the library still holds the reason after Dismiss")
        app.terminate()

        // Opened again: it is not said a second time.
        app = launch(directory)
        defer { app.terminate() }
        _ = openSyncSettings(app)
        XCTAssertFalse(app.descendants(matching: .any)["sync-issue"].firstMatch.exists, "the reason came back after a relaunch")
    }

    /// The reason and Dismiss, whole at the largest text size in English,
    /// French and Spanish, read from pictures of Settings.
    func testTheReasonKeepsItsWordsWholeAtTheLargestTextSize() async throws {
        try XCTSkipUnless(isPad, "the route from the sidebar's sync card is an iPad's")
        let words = [
            "en": ["The data PaperTack kept in iCloud was removed, so sync was turned off. Everything is still on this device.", "Dismiss"],
            "fr": ["Les données de PaperTack dans iCloud ont été supprimées, la synchronisation a donc été désactivée. Tout est toujours sur cet appareil.", "Masquer"],
            "es": ["Los datos de PaperTack en iCloud se eliminaron, así que la sincronización se desactivó. Todo sigue en este dispositivo.", "Ocultar"],
        ]
        for language in ["en", "fr", "es"] {
            let (directory, _) = try await library()
            let app = launch(directory, language: language,
                             extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            _ = openSyncSettings(app)
            let dismiss = app.buttons["sync-issue-dismiss"]
            // Dismiss is looked for while reading, not before: at the largest
            // size in Spanish the section's header reaches the foot of the
            // iPad's Settings sheet before the row with Dismiss is made
            // (QA 3, 2026-12-12: "no Dismiss on the card" before the first
            // flick, and "Ocultar" in the picture two flicks later).
            var sawDismiss = false
            // A screenful at a time from where the section came into reach,
            // until Dismiss has gone by: a word cut by the screen's edge in
            // one picture is whole in the next.
            var read: [String] = []
            let window = app.windows.firstMatch.frame
            for step in 0..<12 {
                read += try WordsOnScreen.lines(in: app.screenshot().image)
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "sync-card-\(language)-\(step)"; shot.lifetime = .keepAlways; add(shot)
                if dismiss.exists {
                    sawDismiss = true
                    if dismiss.frame.maxY < window.midY { break }
                }
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
                    CGVector(dx: window.midX - 60, dy: window.minY + window.height * 0.7))
                start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -window.height * 0.3)),
                            withVelocity: 900, thenHoldForDuration: 0.3)
                usleep(600_000)
            }
            XCTAssertTrue(sawDismiss, "\(language): no Dismiss on the card")
            let missing = (words[language] ?? []).flatMap { WordsOnScreen.notWhole($0, in: read) }
            XCTAssertTrue(missing.isEmpty, "\(language): not whole on one line: \(missing). Read: \(read)")
            app.terminate()
        }
    }
}
