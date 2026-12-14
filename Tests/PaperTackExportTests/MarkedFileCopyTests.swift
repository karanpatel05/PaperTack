import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
import PaperTackCore
import PaperTackTestSupport
@testable import PaperTackExport

/// A file kept as it came, handed out by a free user: a PDF or a picture
/// carries the PaperTack mark, anything else goes as it is (owner,
/// 2026-12-14: no free export without the mark, backups excepted).
@Suite struct MarkedFileCopyTests {
    private let mark = Watermark.attribution(name: "PaperTack", logo: syntheticLogo())

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MarkedFileCopyTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func write(_ data: Data, _ name: String, in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    /// The bottom-left corner, where the mark sits: how much of it is not white.
    private func corner(of image: CGImage) -> Int {
        let bitmap = WatermarkBitmap(image)
        let w = CGFloat(bitmap.width), h = CGFloat(bitmap.height)
        return bitmap.marked(in: CGRect(x: 0, y: h * 0.9, width: w * 0.3, height: h * 0.1)).count
    }

    private func marked(_ outcome: MarkedFileCopy.Outcome) throws -> URL {
        guard case .marked(let url) = outcome else { throw CancellationError() }
        return url
    }

    @Test func aPDFComesBackWithTheMarkOnEveryPage() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = try write(SyntheticDocuments.textPDF(pages: ["First page", "Second page"]), "Report.pdf", in: dir)
        let out = try folder()
        defer { try? FileManager.default.removeItem(at: out) }
        let url = try marked(MarkedFileCopy.make(from: source, uti: UTType.pdf.identifier, filename: "Report.pdf",
                                                 mark: mark, in: out))
        #expect(url.lastPathComponent == "Report.pdf")
        let data = try Data(contentsOf: url)
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount == 2)
        for index in 0..<2 {
            let image = try #require(PixelProbe.renderPDFPage(data, index: index, scale: 1))
            #expect(corner(of: image) > 100, "page \(index + 1) has no mark")
        }
        // The words are still the page's own, and the mark is not among them.
        #expect(document.page(at: 0)?.string?.contains("First page") == true)
        #expect(document.page(at: 0)?.string?.contains("PaperTack") != true)
        // Before: the same corner of the file as it came was white.
        let before = try #require(PixelProbe.renderPDFPage(try Data(contentsOf: source), index: 0, scale: 1))
        #expect(corner(of: before) == 0)
    }

    /// A page turned with `/Rotate` gets the mark in the corner a reader sees
    /// as bottom left, on a copy that is upright.
    @Test func aTurnedPageIsMarkedAsItIsSeen() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = try write(SyntheticDocuments.rotatedPDF(degrees: 90), "Turned.pdf", in: dir)
        let url = try marked(MarkedFileCopy.make(from: source, uti: UTType.pdf.identifier, filename: "Turned.pdf",
                                                 mark: mark, in: dir.appendingPathComponent("out", isDirectory: true)
                                                    .creatingDirectory()))
        let data = try Data(contentsOf: url)
        let seen = try #require(PixelProbe.renderPDFPage(try Data(contentsOf: source), index: 0, scale: 1))
        let image = try #require(PixelProbe.renderPDFPage(data, index: 0, scale: 1))
        #expect(image.width == seen.width && image.height == seen.height)
        #expect(corner(of: image) > 100)
    }

    @Test func aPictureComesBackMarkedInItsOwnFormat() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        for (type, name) in [(UTType.png, "Photo.png"), (UTType.jpeg, "Photo.jpg")] {
            let source = try write(SyntheticDocuments.image(width: 1200, height: 900, type: type), name, in: dir)
            let out = try dir.appendingPathComponent(type.identifier, isDirectory: true).creatingDirectory()
            let url = try marked(MarkedFileCopy.make(from: source, uti: type.identifier, filename: name, mark: mark, in: out))
            #expect(UTType(filenameExtension: url.pathExtension) == type, "\(url.lastPathComponent)")
            let image = try #require(PixelProbe.decode(try Data(contentsOf: url)))
            #expect(image.width == 1200 && image.height == 900)
            #expect(corner(of: image) > 100, "\(name) has no mark")
            let before = try #require(PixelProbe.decode(try Data(contentsOf: source)))
            #expect(corner(of: before) < 20, "\(name)'s corner was not white to begin with")
        }
    }

    /// A phone photo stored on its side reads upright, with the mark in the
    /// corner seen as bottom left.
    @Test func aPhotoStoredOnItsSideIsMarkedUpright() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = try write(SyntheticDocuments.image(width: 900, height: 1200, type: .jpeg, exifOrientation: 6),
                               "Upright.jpg", in: dir)
        let out = try dir.appendingPathComponent("out", isDirectory: true).creatingDirectory()
        let url = try marked(MarkedFileCopy.make(from: source, uti: UTType.jpeg.identifier, filename: "Upright.jpg",
                                                 mark: mark, in: out))
        let image = try #require(PixelProbe.decode(try Data(contentsOf: url)))
        #expect(image.width == 900 && image.height == 1200)
        #expect(corner(of: image) > 100)
    }

    /// Locked, or under its author's limits: a copy drawn again would drop
    /// the lock or the limits, so it is not made.
    @Test func aLockedOrLimitedPDFIsNotDrawnAgain() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let locked = try write(SyntheticDocuments.encryptedPDF(text: "Secret", password: "pw"), "Locked.pdf", in: dir)
        let limited = try write(SyntheticDocuments.restrictedPDF(pages: ["Form"], allowsCopying: false), "Limited.pdf", in: dir)
        for source in [locked, limited] {
            #expect(try MarkedFileCopy.make(from: source, uti: UTType.pdf.identifier, filename: source.lastPathComponent,
                                            mark: mark, in: dir) == .unmarkable, "\(source.lastPathComponent)")
        }
    }

    /// Sound, video, archives and other files have no page to carry a mark.
    @Test func filesWithoutPagesGoAsTheyAre() throws {
        #expect(MarkedFileCopy.carriesMark(uti: UTType.pdf.identifier))
        for type in [UTType.png, .jpeg, .heic, .tiff, .gif] {
            #expect(MarkedFileCopy.carriesMark(uti: type.identifier), "\(type.identifier)")
        }
        for type in [UTType.mpeg4Movie, .mp3, .wav, .zip, .plainText, .data] {
            #expect(!MarkedFileCopy.carriesMark(uti: type.identifier), "\(type.identifier)")
        }
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let zip = try write(Data("PK".utf8), "Bundle.zip", in: dir)
        #expect(try MarkedFileCopy.make(from: zip, uti: UTType.zip.identifier, filename: "Bundle.zip",
                                        mark: mark, in: dir) == .cannotCarryMark)
    }

    /// Bytes that only claim to be a picture are not handed out unmarked as one.
    @Test func aPictureThatCannotBeReadIsUnmarkable() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let broken = try write(Data("not a picture".utf8), "Broken.png", in: dir)
        #expect(try MarkedFileCopy.make(from: broken, uti: UTType.png.identifier, filename: "Broken.png",
                                        mark: mark, in: dir) == .unmarkable)
    }
}

private extension URL {
    func creatingDirectory() throws -> URL {
        try FileManager.default.createDirectory(at: self, withIntermediateDirectories: true)
        return self
    }
}
