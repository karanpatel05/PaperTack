#if os(macOS)
import AppKit

/// PaperTack > About PaperTack: the system's own About window, showing the
/// version people know, "Version 1.0.0", without the build number in
/// brackets after it (owner, 2026-12-14: "i want remove (1) from verion
/// numbering"; QA 3 found "Version 1.0.0 (2)" there). The build number stays
/// in Info.plist for App Store Connect.
enum AboutPanel {
    /// An empty build version is how AppKit leaves the brackets out. The
    /// version itself is left to the system, which reads
    /// CFBundleShortVersionString.
    static var options: [NSApplication.AboutPanelOptionKey: Any] { [.version: ""] }

    @MainActor static func show() {
        NSApp.orderFrontStandardAboutPanel(options: options)
    }
}
#endif
