#if os(macOS)
import AppKit
import Foundation
import PaperTackCore
import SwiftUI
import Testing
@testable import PaperTackUI

/// The Mac Settings window in tabs (owner, 2026-12-12: "on mac papertack
/// setting window is too big"). As one column it was 1,579 points tall, on a
/// screen with 941 points to show it. The PM approved five tabs, each as tall
/// as its own sections up to `SettingsTab.maxHeight`, scrolling past it.
@MainActor @Suite(.serialized) struct SettingsTabsMacTests {
    final class Device: AppLockAuthenticating, @unchecked Sendable {
        func availability() -> AppLockAvailability { .available(.touchID) }
        func authenticate(reason: String) async -> AppLockOutcome { .success }
    }

    @Test func theFiveApprovedTabsWithTheSystemsSymbols() {
        #expect(SettingsTab.allCases == [.general, .backups, .sync, .privacy, .about])
        let titles = SettingsTab.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
        #expect(titles.allSatisfy { !$0.isEmpty })
        for tab in SettingsTab.allCases {
            #expect(NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil) != nil, "no symbol \(tab.symbol)")
        }
    }

    /// The sync card's way in (`RootView.showSyncSettings`) lands on iCloud
    /// Sync, whichever tab the window was last left on.
    @Test func theSyncCardsWayInSelectsTheSyncTab() throws {
        let defaults = try #require(UserDefaults(suiteName: "SettingsTabsMacTests-\(UUID().uuidString)"))
        defaults.set(SettingsTab.about.rawValue, forKey: SettingsTab.storageKey)
        SettingsTab.select(.sync, in: defaults)
        #expect(defaults.string(forKey: SettingsTab.storageKey).flatMap(SettingsTab.init(rawValue:)) == .sync)
    }

    @Test func aTabIsAsTallAsItsSectionsUpToTheCap() {
        #expect(SettingsTab.height(forContent: 320) == 320)
        #expect(SettingsTab.height(forContent: 1579) == SettingsTab.maxHeight)
        // With the title bar and the row of tabs, still inside the 941
        // points a 1080-point screen shows between menu bar and Dock.
        #expect(SettingsTab.maxHeight + 100 <= 941)
    }

    /// A page as the window hosts it: short sections at their own height,
    /// long ones held at the cap (they scroll inside it).
    @Test func aPageMeasuresItsSectionsAndHoldsLongOnesAtTheCap() async throws {
        let short = try await fittingHeight(SettingsTabPage {
            Section { ForEach(0..<3, id: \.self) { Text(verbatim: "Row \($0)") } }
        })
        let long = try await fittingHeight(SettingsTabPage {
            Section { ForEach(0..<80, id: \.self) { Text(verbatim: "Row \($0)") } }
        })
        #expect(short > 40 && short < 300, "a three-row page is \(short) points")
        #expect(long == SettingsTab.maxHeight, "an eighty-row page is \(long) points")
    }

    /// The real window, one tab at a time, on a fresh library in this test
    /// build. Its iCloud Sync tab shows the build's "made without iCloud"
    /// line, not the sections a build with iCloud shows: that tab's own
    /// height with them is held by the same page and cap, not measured here.
    @Test func everyTabOfTheRealWindowIsWithinTheCap() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SettingsTabsMacTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = LibrarySession(libraryURL: root.appendingPathComponent("Library", isDirectory: true))
        await session.bootstrap()
        let lockDefaults = try #require(UserDefaults(suiteName: "SettingsTabsMacTests-lock-\(UUID().uuidString)"))
        let lock = AppLock(defaults: lockDefaults, authenticator: Device())
        let kept = UserDefaults.standard.string(forKey: SettingsTab.storageKey)
        defer { UserDefaults.standard.set(kept, forKey: SettingsTab.storageKey) }
        for tab in SettingsTab.allCases {
            SettingsTab.select(tab)
            let height = try await fittingHeight(SettingsView(session: session).environment(lock))
            // The row of tabs is drawn inside the view here (a window's
            // toolbar holds it in the app), so it is allowed for.
            #expect(height > 60 && height <= SettingsTab.maxHeight + 60, "\(tab) is \(height) points")
        }
    }

    private func fittingHeight(_ view: some View) async throws -> CGFloat {
        let host = NSHostingView(rootView: view.modifier(AppTypography()))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: SettingsTab.width, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        let height = host.fittingSize.height
        window.contentView = nil
        return height
    }
}
#endif
