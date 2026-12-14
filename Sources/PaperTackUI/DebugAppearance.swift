#if os(macOS)
import AppKit

/// DEBUG only: `-PaperTackDebugAppearance dark|light` sets the Mac app's
/// appearance at launch, so QA can picture it by day and at night without
/// changing the Mac's own setting (QA 3, 2026-12-14: `-AppleInterfaceStyle
/// Dark` as a launch argument did not force it). Release builds read nothing.
public enum DebugAppearance {
    /// The appearance a value names: `dark` or `light`; nil for anything else.
    static func name(for value: String?) -> NSAppearance.Name? {
        switch value?.lowercased() {
        case "dark": .darkAqua
        case "light": .aqua
        default: nil
        }
    }

    /// Sets `NSApp.appearance` from the launch argument; does nothing without
    /// one, and nothing at all in a Release build.
    @MainActor public static func applyFromLaunchArguments() {
        #if DEBUG
        guard let name = name(for: UserDefaults.standard.string(forKey: "PaperTackDebugAppearance")) else { return }
        NSApp.appearance = NSAppearance(named: name)
        #endif
    }
}
#endif
