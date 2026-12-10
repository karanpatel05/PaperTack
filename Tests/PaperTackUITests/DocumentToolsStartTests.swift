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

    @Test func theLeastWidthLeavesThePageWhatA13InchGivesIt() {
        // A 13-inch iPad held upright: 1032 less the app's sidebar (240) and
        // the system's inspector (320) is 472 for the page, which is in use.
        // Narrower windows fold the sidebar while the column is open.
        #expect(DocumentView.appSidebarFoldsUnderWidth > DocumentView.ownToolsColumnMinimumWindowWidth)
        let page = DocumentView.ownToolsColumnMinimumWindowWidth - DocumentView.ownToolsColumnWidth - 1
        #expect(page >= 450 && page <= 472)
        #expect(start(DocumentView.ownToolsColumnMinimumWindowWidth, 1200).isOpen)
        #expect(!start(DocumentView.ownToolsColumnMinimumWindowWidth - 1, 1200).isOpen)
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
