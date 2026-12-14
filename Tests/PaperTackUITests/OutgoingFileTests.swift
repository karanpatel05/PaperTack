import Foundation
import PaperTackCore
import PaperTackExport
import PaperTackTestSupport
import Testing
import UniformTypeIdentifiers
@testable import PaperTackUI

/// A kept file on its way out (a file item's Share or Save, a PDF's
/// attachment, bulk export, Wi-Fi Transfer): for a free user a PDF or a
/// picture carries the PaperTack mark; Pro's goes as it is; a file with no
/// page goes as it is for everyone (owner and PM, 2026-12-14).
@MainActor @Suite struct OutgoingFileTests {
    private let freeMark = Watermark.freeExportMark(allowsRemoval: false)

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("OutgoingFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aFreeUsersPDFOrPictureGoesMarkedAndProsAsItIs() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pdf = dir.appendingPathComponent("Letter.pdf")
        try SyntheticDocuments.textPDF(pages: ["Alpha"]).write(to: pdf)
        let png = dir.appendingPathComponent("Photo.png")
        try SyntheticDocuments.image(width: 800, height: 600, type: .png).write(to: png)
        for (url, type) in [(pdf, UTType.pdf), (png, UTType.png)] {
            let free = try await OutgoingFile.prepare(url, uti: type.identifier, filename: url.lastPathComponent, freeMark: freeMark)
            #expect(free.kind == .marked, "\(url.lastPathComponent)")
            let sent = try #require(free.url)
            #expect(sent != url && sent.lastPathComponent == url.lastPathComponent)
            #expect(try Data(contentsOf: sent) != Data(contentsOf: url), "\(url.lastPathComponent) went out as it came")

            let pro = try await OutgoingFile.prepare(url, uti: type.identifier, filename: url.lastPathComponent, freeMark: nil)
            #expect(pro.kind == .asItIs && pro.url == url)
        }
    }

    @Test func aFileWithNoPageGoesAsItIsForEveryone() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let zip = dir.appendingPathComponent("Bundle.zip")
        try Data("PK".utf8).write(to: zip)
        let free = try await OutgoingFile.prepare(zip, uti: UTType.zip.identifier, filename: "Bundle.zip", freeMark: freeMark)
        #expect(free.kind == .asItIs && free.url == zip)
    }

    /// A PDF locked with a password cannot be drawn again: a free user's is
    /// refused with the paywall rather than going out unmarked; Pro's goes.
    @Test func aPDFThatCannotBeMarkedWaitsForPro() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let locked = dir.appendingPathComponent("Locked.pdf")
        try SyntheticDocuments.encryptedPDF(text: "Secret", password: "pw").write(to: locked)
        let free = try await OutgoingFile.prepare(locked, uti: UTType.pdf.identifier, filename: "Locked.pdf", freeMark: freeMark)
        #expect(free.kind == .needsPro && free.url == nil)
        let pro = try await OutgoingFile.prepare(locked, uti: UTType.pdf.identifier, filename: "Locked.pdf", freeMark: nil)
        #expect(pro.kind == .asItIs && pro.url == locked)
        // Said in one line, naming Pro.
        #expect(!L10n.exportUnmarkable.isEmpty && !L10n.exportUnmarkable.contains("\n"))
        #expect(L10n.exportUnmarkable.contains("Pro"))
    }

    /// The marked copy is the outgoing file's: gone once that is.
    @Test func theMarkedCopyGoesWithIt() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pdf = dir.appendingPathComponent("Letter.pdf")
        try SyntheticDocuments.textPDF(pages: ["Alpha"]).write(to: pdf)
        var free: OutgoingFile? = try await OutgoingFile.prepare(pdf, uti: UTType.pdf.identifier, filename: "Letter.pdf",
                                                                 freeMark: freeMark)
        let sent = try #require(free?.url)
        #expect(FileManager.default.fileExists(atPath: sent.path))
        free = nil
        #expect(!FileManager.default.fileExists(atPath: sent.path))
    }
}
