import CoreGraphics
import Testing
@testable import PaperTackUI

/// How Document Tools start when a document opens (owner, 2026-12-09:
/// visible by default on iPad and Mac).
///
/// Until then an iPad opened the panel only in a window of 900 points or
/// more, where the system's inspector is a column: under that it overlays
/// the page and its tap-outside-to-close took the reader's first touch. Now
/// a narrower iPad window shows the panel as a column of the editor's own,
/// which takes no touch that is not its own.
@Suite struct DocumentToolsStartTests {
    private func start(_ width: CGFloat, _ height: CGFloat, pad: Bool = true, accessibility: Bool = false) -> DocumentView.ToolsStart {
        DocumentView.ToolsStart(isPad: pad, window: CGSize(width: width, height: height), isAccessibilitySize: accessibility)
    }

    /// A 13-inch has the editor's own column as well since 2026-12-10: the
    /// system's inspector overlaid the page there at the largest ordinary
    /// text size and took the first touch.
    @Test func a13InchIPadOpensTheEditorsOwnColumnBothWays() {
        for (width, height) in [(1032.0, 1376.0), (1376.0, 1032.0), (1024.0, 1366.0), (1366.0, 1024.0)] {
            let start = start(width, height)
            #expect(start.ownColumn, "\(width) × \(height)")
            #expect(start.isOpen, "\(width) × \(height)")
        }
    }

    /// The case that had to change: 834 points, where the system's inspector
    /// would overlay the page.
    @Test func an11InchIPadHeldUprightOpensTheEditorsOwnColumn() {
        for (width, height) in [(834.0, 1210.0), (834.0, 1194.0), (820.0, 1180.0)] {
            let start = start(width, height)
            #expect(start.ownColumn, "\(width) × \(height)")
            #expect(start.isOpen, "\(width) × \(height)")
        }
    }

    /// Turned on its side it keeps the column it would have upright, so
    /// turning the iPad with a document open never has to present the
    /// system's inspector late.
    @Test func an11InchIPadOnItsSideUsesTheSameColumn() {
        let start = start(1210, 834)
        #expect(start.ownColumn)
        #expect(start.isOpen)
    }

    /// Too narrow to leave the page room beside a 320-point column: an iPad
    /// mini held upright, and Split View's narrow windows.
    @Test func aWindowTooNarrowForThePageStartsClosed() {
        for (width, height) in [(744.0, 1133.0), (639.0, 1210.0), (417.0, 1210.0), (320.0, 1032.0)] {
            let start = start(width, height)
            #expect(start.ownColumn, "\(width) × \(height)")
            #expect(!start.isOpen, "\(width) × \(height)")
        }
        // The mini on its side has the room.
        #expect(start(1133, 744).isOpen)
    }

    @Test func theLeastWidthLeavesThePageAbout460Points() {
        let page = DocumentView.ownToolsColumnMinimumWindowWidth - DocumentView.ownToolsColumnWidth - 1
        #expect(page >= 450 && page <= 472)
        #expect(start(DocumentView.ownToolsColumnMinimumWindowWidth, 1200).isOpen)
        #expect(!start(DocumentView.ownToolsColumnMinimumWindowWidth - 1, 1200).isOpen)
    }

    /// One rule for every iPad (PM, 2026-12-10): while the panel is open the
    /// app's sidebar folds whenever the page would otherwise be narrower than
    /// its tool bar, 489 points.
    @Test func theSidebarFoldsWhereThePageWouldBeNarrowerThanItsToolBar() {
        func folds(_ window: CGFloat, sidebar: CGFloat = 240) -> Bool {
            DocumentView.appSidebarFolds(windowWidth: window, sidebarWidth: sidebar)
        }
        // Held upright: an 11-inch (834, 820) and a 13-inch (1032, 1024).
        for window in [820.0, 834.0, 1024.0, 1032.0] { #expect(folds(window), "\(window)") }
        // On their sides, and a mini on its side: all three have room.
        for window in [1133.0, 1180.0, 1194.0, 1210.0, 1366.0, 1376.0] { #expect(!folds(window), "\(window)") }
        // The page's room is what is left of the window: 489 or more keeps the sidebar.
        #expect(!folds(240 + 321 + 489))
        #expect(folds(240 + 321 + 488))
        // The sidebar grows with the text (284 at XXXL, 460 at the accessibility sizes).
        #expect(!folds(1210, sidebar: 284))
        #expect(folds(1210, sidebar: 460))
        #expect(!folds(1376, sidebar: 460))
    }

    /// Home's greeting by the hour; a DEBUG launch option pins the hour for
    /// the App Store screenshots.
    @MainActor @Test func theGreetingGoesByTheHour() {
        #expect(HomeGreeting.text(hour: 5) == L10n.premiumMorning)
        #expect(HomeGreeting.text(hour: 9) == L10n.premiumMorning)
        #expect(HomeGreeting.text(hour: 11) == L10n.premiumMorning)
        #expect(HomeGreeting.text(hour: 12) == L10n.premiumAfternoon)
        #expect(HomeGreeting.text(hour: 17) == L10n.premiumAfternoon)
        #expect(HomeGreeting.text(hour: 18) == L10n.premiumEvening)
        #expect(HomeGreeting.text(hour: 4) == L10n.premiumEvening)
    }

    @Test func accessibilityTextSizesStartClosedEverywhere() {
        #expect(!start(1376, 1032, accessibility: true).isOpen)
        #expect(!start(834, 1210, accessibility: true).isOpen)
        // The kind of column is the same whatever the text size.
        #expect(start(834, 1210, accessibility: true).ownColumn)
        #expect(start(1376, 1032, accessibility: true).ownColumn)
    }

    @Test func aPhoneAndAnUnknownWindowStartClosed() {
        let phone = start(402, 874, pad: false)
        #expect(!phone.isOpen && !phone.ownColumn)
        #expect(!start(0, 0).isOpen)
    }
}
