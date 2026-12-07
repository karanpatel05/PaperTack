import Foundation

/// Fits text into the requests a model can take: the on-device model holds
/// about 4,096 tokens a request, instructions and answer included, so a long
/// document goes in parts.
public struct PassagePlanner: Sendable {
    public let model: any DocumentLanguageModel

    /// What each passage costs besides its words: its number and the space
    /// around it in the request.
    static let tokensPerPassage = 8
    /// Below this much room for text, a request would hold too little to be
    /// worth making.
    static let smallestUsefulBudget = 128

    public init(model: any DocumentLanguageModel) {
        self.model = model
    }

    /// The tokens one request of `task` has for its passages.
    public func budget(for task: AITask) async throws -> Int {
        let context = await model.contextSize()
        let reserved = await model.reservedTokens(for: task)
        let room = context - reserved
        guard room >= Self.smallestUsefulBudget else {
            EngineSupport.log.error("No room for text: context \(context, privacy: .public), reserved \(reserved, privacy: .public) tokens")
            throw AIError.contextExceeded
        }
        return room
    }

    /// A passage per page that has words, numbered by page.
    public static func passages(_ text: DocumentText) -> [Passage] {
        text.pages.compactMap { page in
            let words = page.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return words.isEmpty ? nil : Passage(label: page.number, text: words)
        }
    }

    /// `passages` in order, in requests of at most `budget` tokens each. One
    /// too long on its own is cut at line breaks, or a line too long at
    /// spaces, into pieces that keep its number: a citation of any piece is a
    /// citation of its page.
    public func groups(_ passages: [Passage], budget: Int) async -> [[Passage]] {
        var groups: [[Passage]] = []
        var current: [Passage] = []
        var used = 0
        for passage in passages {
            for piece in await pieces(of: passage, budget: budget) {
                let cost = await cost(of: piece)
                if used + cost > budget, !current.isEmpty {
                    groups.append(current)
                    current = []
                    used = 0
                }
                current.append(piece)
                used += cost
            }
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }

    /// The tokens `passage` takes in a request.
    func cost(of passage: Passage) async -> Int {
        await model.tokenCount(passage.text) + Self.tokensPerPassage
    }

    /// `passage` whole if it fits, otherwise cut into pieces that do.
    func pieces(of passage: Passage, budget: Int) async -> [Passage] {
        if await cost(of: passage) <= budget { return [passage] }
        let lines = passage.text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let units = lines.count > 1 ? lines : passage.text.split(separator: " ").map(String.init)
        let joiner = lines.count > 1 ? "\n" : " "
        guard units.count > 1 else { return [passage] }
        var pieces: [Passage] = []
        var current: [String] = []
        for unit in units {
            let trial = Passage(label: passage.label, text: (current + [unit]).joined(separator: joiner))
            if await cost(of: trial) > budget, !current.isEmpty {
                pieces.append(Passage(label: passage.label, text: current.joined(separator: joiner)))
                current = [unit]
            } else {
                current.append(unit)
            }
        }
        if !current.isEmpty { pieces.append(Passage(label: passage.label, text: current.joined(separator: joiner))) }
        // A line still too long is cut again, at its spaces.
        var result: [Passage] = []
        for piece in pieces {
            if lines.count > 1, await cost(of: piece) > budget {
                result += await self.pieces(of: Passage(label: piece.label, text: piece.text.replacingOccurrences(of: "\n", with: " ")),
                                            budget: budget)
            } else {
                result.append(piece)
            }
        }
        return result
    }
}
