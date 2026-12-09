import CoreGraphics
import XCTest
import PaperTackCore
import PaperTackStore

/// The Add Page sheet lists the ready-made documents' pages as a group of
/// their own, "Document Pages", and a page added from it has its labels.
/// QA's batch check could not scroll that far (2026-12-08), so this does.
///
/// No `async` `tearDown`: clean-up goes through `addTeardownBlock`.
@MainActor final class TemplateAddPageUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Drags the sheet's list, in the margin beside its rows and never on a
    /// row: a press that begins on a row can be taken as a tap, which would
    /// choose that paper (QA saw the same in the gallery, 2026-12-09).
    private func drag(_ app: XCUIApplication, fromHeight: CGFloat, toHeight: CGFloat) {
        let window = app.windows.firstMatch.frame
        // The sheet's leading edge is a little before its Cancel button.
        let x = max(app.buttons["add-page-cancel"].frame.minX - 10, 4)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        // A flick held at its end: moving from the first instant, so it is
        // a scroll and never a tap, and it stops where the drag ended.
        origin.withOffset(CGVector(dx: x, dy: window.height * fromHeight))
            .press(forDuration: 0, thenDragTo: origin.withOffset(CGVector(dx: x, dy: window.height * toHeight)),
                   withVelocity: XCUIGestureVelocity(rawValue: 900), thenHoldForDuration: 0.3)
    }

    /// A row of the sheet, scrolled to until it can be tapped.
    private func reveal(_ row: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let create = app.buttons["add-page-create"]
        for _ in 0..<40 {
            if row.exists, row.isHittable, row.frame.minY > create.frame.maxY { return }
            drag(app, fromHeight: 0.72, toHeight: 0.42)
        }
        XCTAssertTrue(row.exists && row.isHittable, "\(row) cannot be reached in the Add Page sheet", file: file, line: line)
    }

    func testTheDocumentPagesAreInTheAddPageSheetAndOneIsAddedWithItsLabels() async throws {
        let directory = URL(fileURLWithPath: "/tmp/papertack-add-doc-page-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = try LibraryStore(directory: directory)
        let item = try await store.createItem(kind: .notebook, name: "Planning", pages: [
            .init(sourceSize: LibraryStore.notebookPageSize, content: .template(.lined)),
        ], assets: [])
        let app = XCUIApplication()
        app.launchArguments = ["-PaperTackLibraryPath", directory.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-PaperTackDebugOpenItem", "Planning", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["studio-tool-lasso"].waitForExistence(timeout: 30), "the notebook did not open")

        // Document Tools ▸ Add Page ▸ Notebook Page.
        app.revealInDocumentTools(app.buttons["strip-add-pages"])
        app.buttons["strip-add-pages"].tap()
        let notebookPage = app.buttons["editor-add-notebook-page"]
        XCTAssertTrue(notebookPage.waitForExistence(timeout: 5), "no Notebook Page in the Add Page menu")
        notebookPage.tap()
        XCTAssertTrue(app.buttons["add-page-create"].waitForExistence(timeout: 10), "the Add Page sheet did not open")
        XCTAssertEqual(app.buttons["add-page-paper-lined"].value as? String, "Selected", "the page's own paper is not the one chosen")

        // Every document page has a row, named as the gallery names it.
        let names: [(PageTemplate, String)] = [
            (.docMeetingNotes, "Meeting Notes"), (.docProjectPlan, "Project Plan"), (.docInvoice, "Invoice"),
            (.docReportCover, "Report Cover"), (.docReportBody, "Report Page"), (.docChecklist, "Checklist"),
            (.docLetter, "Letter"), (.docWeeklyPlanner, "Weekly Planner"), (.docMonthlyBudget, "Monthly Budget"),
            (.docClassNotes, "Class Notes"), (.docStudyPlanner, "Study Planner"),
            (.docAssignmentTracker, "Assignment Tracker"), (.docAgreement, "Agreement"),
        ]
        XCTAssertEqual(Set(names.map(\.0)), Set(PageTemplate.allCases.filter(\.isDocumentPage)), "the test's list is out of date")
        // The group's heading is over its first row. Revealing the row can
        // leave the heading just under the bar, so it is brought down a little.
        reveal(app.buttons["add-page-paper-docMeetingNotes"], in: app)
        let heading = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Document Pages")).firstMatch
        if !heading.exists { drag(app, fromHeight: 0.45, toHeight: 0.68) }
        XCTAssertTrue(heading.waitForExistence(timeout: 3), "the group has no heading")
        var shot = false
        for (page, name) in names {
            let row = app.buttons["add-page-paper-\(page.rawValue)"]
            reveal(row, in: app)
            XCTAssertTrue(row.label.contains(name), "\(page): the row says “\(row.label)”")
            XCTAssertEqual(row.value as? String, "Not selected")
            if page == .docWeeklyPlanner, !shot {
                shot = true
                let attachment = XCTAttachment(screenshot: app.screenshot())
                attachment.name = "\(isPad ? "ipad" : "iphone")-add-page-document-pages"
                attachment.lifetime = .keepAlways
                add(attachment)
                let folder = URL(fileURLWithPath: "/tmp/pn-template-pages-shots")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(attachment.name ?? "add-page").png"))
            }
        }

        // Choose the Study Planner and add it.
        let planner = app.buttons["add-page-paper-docStudyPlanner"]
        reveal(planner, in: app)
        planner.tap()
        XCTAssertEqual(planner.value as? String, "Selected")
        app.buttons["add-page-create"].tap()
        XCTAssertTrue(app.buttons["add-page-create"].waitForNonExistence(timeout: 15), "the sheet stayed open")

        var pages = try await store.pages(of: item.id)
        for _ in 0..<40 where pages.count < 2 {
            try await Task.sleep(for: .milliseconds(250))
            pages = try await LibraryStore(directory: directory).pages(of: item.id)
        }
        XCTAssertEqual(pages.map(\.content), [.template(.lined), .template(.docStudyPlanner)])
        let added = try XCTUnwrap(pages.last)
        let words = try await LibraryStore(directory: directory).objects(on: added.id).compactMap { object -> String? in
            if case .text(let box) = object.payload { box.text } else { nil }
        }
        XCTAssertEqual(words.count, PageTemplateLayout.layout(for: .docStudyPlanner, size: LibraryStore.notebookPageSize).headings.count)
        XCTAssertTrue(words.contains("Study Planner") && words.contains("Exams and Deadlines"), "\(words)")
        XCTAssertTrue(words.contains("Monday") && words.contains("Sunday"), "the days of the week are not written: \(words)")
    }
}
