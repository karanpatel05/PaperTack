import Foundation

/// A document's pages one below the other, to scroll through, as a notebook
/// shows its own (owner, 2026-12-11: "pages does not show one below other so
/// user can scroll down to other page"). On unless turned off under Display,
/// where the reader gets one page at a time and a swipe to turn it.
///
/// A preference, like Two Pages and night mode: nothing about the document
/// changes.
enum PageScrolling {
    static let storageKey = "reader.continuousScrolling"

    /// Whether the editor lays every page in one scrolling column.
    ///
    /// - A notebook always does.
    /// - A document does when the reader wants it (`wanted`, on by default)
    ///   and it has a second page to scroll to.
    /// - Two Pages keeps its spreads: side by side, one spread at a time.
    static func isContinuous(isNotebook: Bool, pageCount: Int, wanted: Bool, twoPages: Bool) -> Bool {
        isNotebook || (wanted && !twoPages && pageCount >= 2)
    }

    /// Every UI test and development run starts with a throwaway library and
    /// the reader's defaults, so a run does not inherit the last one's choice.
    @MainActor static func resetForThrowawayLibrary(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
