import XCTest

extension XCUIApplication {
    /// The element called `identifier` that lies on the page being read, if
    /// there is one.
    ///
    /// A document's pages lie one below the other (since 2026-12-11), and each
    /// page laid out carries its own bookmark ribbon and its own find
    /// highlights, as a notebook's pages always have. "The first one in the
    /// app" is then some page's, not the reader's: a test about the page
    /// being read asks for the one on it.
    @MainActor
    func onPageBeingRead(_ identifier: String) -> XCUIElement? {
        let page = images["document-page-image"].firstMatch
        guard page.exists else { return nil }
        let paper = page.frame.insetBy(dx: -8, dy: -8)
        return descendants(matching: .any).matching(identifier: identifier).allElementsBoundByIndex.first {
            $0.exists && paper.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
        }
    }

    /// Waits for the page being read to carry `identifier`, or to carry none.
    @MainActor
    func waitForPageBeingRead(toShow identifier: String, _ shown: Bool = true, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if (onPageBeingRead(identifier) != nil) == shown { return true }
            usleep(200_000)
        }
        return (onPageBeingRead(identifier) != nil) == shown
    }
}
