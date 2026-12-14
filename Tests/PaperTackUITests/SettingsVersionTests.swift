import Testing
@testable import PaperTackUI

/// Settings → About shows the version people know, "1.0.0", and not the
/// build number after it, "1.0.0 (1)" (owner, 2026-12-14, testing the first
/// TestFlight build: "i want remove (1) from verion numbering"). The build
/// number stays in each app's Info.plist, where App Store Connect reads it.
@Suite struct SettingsVersionTests {
    @Test func theRowShowsTheVersionWithoutTheBuildNumber() {
        let info: [String: Any] = ["CFBundleShortVersionString": "1.0.0", "CFBundleVersion": "1"]
        #expect(SettingsView.versionText(info: info) == "1.0.0")
    }

    @Test func aLaterBuildOfTheSameVersionReadsTheSame() {
        let info: [String: Any] = ["CFBundleShortVersionString": "1.0.0", "CFBundleVersion": "12"]
        #expect(SettingsView.versionText(info: info) == "1.0.0")
    }

    /// No version in the bundle (never in a built app) shows a dash, as before.
    @Test func noVersionShowsADash() {
        #expect(SettingsView.versionText(info: nil) == "—")
        #expect(SettingsView.versionText(info: ["CFBundleVersion": "1"]) == "—")
    }
}
