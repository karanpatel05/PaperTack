import Foundation
import os
import PaperTackCore

/// What the four engines share: the checks every request goes through.
enum EngineSupport {
    /// Why a request did not finish, for diagnosis: sizes, kinds of error and
    /// times only. No document text is ever logged.
    static let log = Logger(subsystem: "PaperTack", category: "ai")

    /// Refused before anything is asked when the model cannot answer in
    /// `language`.
    static func checkLanguage(_ language: Locale, for model: any DocumentLanguageModel) throws {
        guard model.supports(language) else { throw AIError.unsupportedLanguage }
    }

    /// The pages `labels` cite, keeping only labels that were given (a page
    /// the model was not shown is no citation), each page once, in page
    /// order.
    static func citations(_ labels: [Int], given: Set<Int>, in document: DocumentText) -> [PageCitation] {
        let valid = Set(labels).intersection(given)
        return document.pages.filter { valid.contains($0.number) }.map(\.citation)
    }

    /// Runs `request` on `passages`; when the model says they were too long
    /// after all (its own count can exceed ours), on halves of them, each
    /// half's results in order. A single passage is cut in two at its lines or
    /// spaces. Too long even at one line, it is refused.
    static func splitting<T>(_ passages: [Passage], planner: PassagePlanner,
                             _ request: ([Passage]) async throws -> [T]) async throws -> [T] {
        do {
            return try await request(passages)
        } catch AIError.contextExceeded {
            try Task.checkCancellation()
            if passages.count > 1 {
                let middle = passages.count / 2
                return try await splitting(Array(passages[..<middle]), planner: planner, request)
                    + splitting(Array(passages[middle...]), planner: planner, request)
            }
            guard let only = passages.first else { throw AIError.contextExceeded }
            let half = max(PassagePlanner.smallestUsefulBudget / 2, await planner.cost(of: only) / 2)
            let pieces = await planner.pieces(of: only, budget: half)
            guard pieces.count > 1 else { throw AIError.contextExceeded }
            var results: [T] = []
            for piece in pieces { results += try await splitting([piece], planner: planner, request) }
            return results
        }
    }

    /// `work`, given up with `AIError.failed` once `limit` has passed. It is
    /// cancelled then but not waited for, so a model that does not stop when
    /// cancelled still cannot keep the caller waiting. Cancelling the caller
    /// cancels it too, and throws `CancellationError` at once.
    static func withDeadline<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        let race = DeadlineRace<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                race.start(continuation, limit: limit, work: work)
            }
        } onCancel: {
            race.finish(.failure(CancellationError()))
        }
    }

    /// Text with no more than one space between words and none at the ends.
    static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Words as the engines compare them: accents and case folded, letters
    /// and digits only.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }
}

/// The work and its deadline, whichever ends first resuming the caller once.
private final class DeadlineRace<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, any Error>?
    private var tasks: [Task<Void, Never>] = []
    /// Set when the caller was cancelled before the race began.
    private var outcome: Result<T, any Error>?

    func start(_ continuation: CheckedContinuation<T, any Error>, limit: Duration,
               work: @escaping @Sendable () async throws -> T) {
        lock.lock()
        if let outcome {
            lock.unlock()
            continuation.resume(with: outcome)
            return
        }
        self.continuation = continuation
        tasks = [
            Task { [self] in
                do { finish(.success(try await work())) } catch { finish(.failure(error)) }
            },
            Task { [self] in
                guard (try? await Task.sleep(for: limit)) != nil else { return }
                EngineSupport.log.error("A request had no answer within \(limit, privacy: .public) and was given up")
                finish(.failure(AIError.failed("no answer within \(limit)")))
            },
        ]
        lock.unlock()
    }

    func finish(_ result: Result<T, any Error>) {
        lock.lock()
        guard let continuation else {
            if outcome == nil, tasks.isEmpty { outcome = result }
            lock.unlock()
            return
        }
        self.continuation = nil
        let running = tasks
        tasks = []
        lock.unlock()
        running.forEach { $0.cancel() }
        continuation.resume(with: result)
    }
}
