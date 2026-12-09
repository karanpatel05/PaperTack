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

    /// A row of the sheet, scrolled to until it can be tapped.
    private func reveal(_ row: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let create = app.buttons["add-page-create"]
        for _ in 0..<40 {
            if row.exists, row.isHittable, row.frame.minY > create.frame.maxY { return }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)),
                       withVelocity: .slow, thenHoldForDuration: 0.15)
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
        if !heading.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68)),
                       withVelocity: .slow, thenHoldForDuration: 0.15)
        }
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
