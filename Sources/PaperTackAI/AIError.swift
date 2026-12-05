import Foundation

/// Why an AI request did not give a result. Cancelling throws
/// `CancellationError` instead. None of these is a sentence to show: the
/// screens say what each means, through `L10n`.
public enum AIError: Error, Equatable, Sendable {
    /// On-device AI cannot run here now.
    case unavailable(AIUnavailableReason)
    /// The model does not work in the language asked for.
    case unsupportedLanguage
    /// Apple's guardrails declined the text or the answer.
    case refused
    /// Too long for the model even split as small as it goes.
    case contextExceeded
    /// The document has no words to work from: a scan nobody has recognised,
    /// say.
    case noText
    /// Anything else, with what went wrong for the logs and tests only.
    case failed(String)
}
