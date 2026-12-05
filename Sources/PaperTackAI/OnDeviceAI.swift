import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Whether on-device AI can run here now.
///
/// It changes while the app runs: Apple Intelligence can be switched on or
/// off in Settings, and the model can still be downloading. So it is asked
/// for again each time a screen that offers AI appears, never kept.
public enum AIAvailability: Equatable, Sendable {
    case available
    case unavailable(AIUnavailableReason)

    public var isAvailable: Bool { self == .available }
}

/// Why on-device AI cannot run. Where it cannot, the features do not appear
/// at all: no disabled tiles.
public enum AIUnavailableReason: Equatable, Sendable {
    /// Older than iOS 26 or macOS 26: Apple's Foundation Models are not
    /// there at all.
    case systemTooOld
    /// The device cannot run Apple Intelligence.
    case deviceNotEligible
    /// It could, but Apple Intelligence is off in Settings.
    case appleIntelligenceNotEnabled
    /// On, but the model is still downloading or getting ready.
    case modelNotReady
}

/// The way in: whether AI can run, and the model to hand the engines.
public enum OnDeviceAI {
    /// Whether on-device AI can run here now. In a debug build,
    /// `-PaperTackDebugAI` decides instead (`DebugAI`).
    public static func availability() -> AIAvailability {
        #if DEBUG
        if let choice = DebugAI.choice() { return choice.availability }
        #endif
        return systemAvailability()
    }

    /// The model, or nil when it cannot run. Ask each time: a model handed
    /// out earlier may have stopped being available since.
    public static func model() -> (any DocumentLanguageModel)? {
        #if DEBUG
        if let choice = DebugAI.choice() { return choice.model() }
        #endif
        guard systemAvailability().isAvailable else { return nil }
        return systemModel()
    }

    /// Apple's model, where the system has it.
    static func systemModel() -> (any DocumentLanguageModel)? {
        #if canImport(FoundationModels)
        if #available(iOS 26, macOS 26, *) { return FoundationLanguageModel() }
        #endif
        return nil
    }

    /// What the system says, the debug option aside.
    static func systemAvailability() -> AIAvailability {
        #if canImport(FoundationModels)
        if #available(iOS 26, macOS 26, *) {
            return availability(of: SystemLanguageModel.default.availability)
        }
        #endif
        return .unavailable(.systemTooOld)
    }

    #if canImport(FoundationModels)
    @available(iOS 26, macOS 26, *)
    static func availability(of system: SystemLanguageModel.Availability) -> AIAvailability {
        switch system {
        case .available:
            return .available
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .unavailable(.deviceNotEligible)
            case .appleIntelligenceNotEnabled: return .unavailable(.appleIntelligenceNotEnabled)
            case .modelNotReady: return .unavailable(.modelNotReady)
            @unknown default: return .unavailable(.deviceNotEligible)
            }
        }
    }
    #endif
}
