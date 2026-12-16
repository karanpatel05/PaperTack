import CoreGraphics
import Foundation
import Testing
import PaperTackCore
import PaperTackRender
import PaperTackStore
import PaperTackTestSupport
@testable import PaperTackAI
@testable import PaperTackUI

/// Ask and Summarize on a scan whose pages nothing has read yet. Video
/// Engine, 2026-12-16: a freshly imported scanned lease, asked about as soon
/// as it opened, said "There's no text to read in this document"; after a
/// relaunch, once the background pass had read its pages, it answered. The
/// assistant now reads a page the app has not read yet itself, as Recognize
/// Text does, before it asks the model.
@MainActor
@Suite(.serialized) struct AssistantReadsScansTests {
    let root: URL
    let libraryURL: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PaperTackAssistantScan-\(UUID().uuidString)", isDirectory: true)
        libraryURL = root.appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// A library whose opening pass is over, holding a two-page scan put
    /// straight into the store: no change is reported, so no background pass
    /// reads it, and only the assistant can.
    private func scanNobodyHasRead() async throws -> (LibrarySession, DocumentModel) {
        let session = LibrarySession(libraryURL: libraryURL)
        await session.bootstrap()
        let env = try #require(session.environment)
        while session.backgroundTextWork != nil { try await Task.sleep(for: .milliseconds(20)) }
        let assets = try [["Quarterly statement", "Total 1234"], ["Payment due 30 June", "Thank you"]].map {
            try env.store.assets.store(SyntheticDocuments.textImage(lines: $0), kind: .png, originalFilename: "scan.png")
        }
        let item = try await env.store.createItem(kind: .document, name: "Scan", pages: assets.map {
            .init(sourceSize: CGSize(width: 1000, height: 1400), content: .image($0.id))
        }, assets: assets)
        let document = DocumentModel(itemID: item.id, session: session)
        await document.load()
        for page in document.pages {
            #expect(try await env.store.recognition(for: page.id) == nil, "the page was read before the assistant asked")
        }
        return (session, document)
    }

    @Test func askingAboutAnUnreadScanReadsItsPagesAndAnswers() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (session, document) = try await scanNobodyHasRead()
        let assistant = document.assistant
        assistant.languageModel = { ScriptedLanguageModel() }
        assistant.present(.ask, for: document)
        assistant.question = "What is the total?"
        assistant.ask(document)
        await assistant.finish()
        guard case .answer(let words, let pages) = assistant.exchanges.first?.answer else {
            Issue.record("no answer: \(String(describing: assistant.exchanges.first?.answer))")
            return
        }
        #expect(words.contains("1234"))
        #expect(pages.map(\.number) == [1])
        let store = try #require(session.environment?.store)
        for page in document.pages {
            #expect(try await store.recognition(for: page.id)?.status == .completed, "a page read is kept, as Recognize Text keeps it")
        }
    }

    @Test func summarizingAnUnreadScanReadsItsPagesAndSummarizesEach() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (_, document) = try await scanNobodyHasRead()
        let assistant = document.assistant
        assistant.languageModel = { ScriptedLanguageModel() }
        assistant.present(.summary, for: document)
        await assistant.finish()
        guard case .done(let summary) = assistant.summary else { Issue.record("no summary: \(assistant.summary)"); return }
        #expect(summary.points.map { $0.citations.map(\.number) } == [[1], [2]])
        #expect(summary.points.first?.text.contains("Quarterly") == true)
    }
}
