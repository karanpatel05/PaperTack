import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import PaperTackCore
import PaperTackRender
import PaperTackStore
import PaperTackTestSupport
@testable import PaperTackExport

/// A document page (an invoice, a report) as an exported PDF draws it: its
/// gradient, its cards and its tinted boxes are where the layout puts them,
/// in the page's colours, and its headings are text that can be selected.
/// Read back by drawing the exported page into pixels.
@Suite struct DocumentPageExportTests {
    private let scale: CGFloat = 2
    private let size = LibraryStore.notebookPageSize

    private struct Picture {
        var bytes: [UInt8]
        var width: Int
        var scale: CGFloat

        /// Red, green, blue at a point of the page, in points from its top left.
        func color(x: CGFloat, y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let offset = (Int(y * scale) * width + Int(x * scale)) * 4
            return (Int(bytes[offset]), Int(bytes[offset + 1]), Int(bytes[offset + 2]))
        }

        /// How far the page is from white at a point: 0 is paper. The darkest
        /// of the pixels around it, so a hairline between two still counts.
        func ink(x: CGFloat, y: CGFloat) -> Int {
            var darkest = 0
            for dx in [-0.5, 0, 0.5] as [CGFloat] {
                for dy in [-0.5, 0, 0.5] as [CGFloat] {
                    let c = color(x: x + dx, y: y + dy)
                    darkest = max(darkest, 255 - min(c.r, c.g, c.b))
                }
            }
            return darkest
        }
    }

    /// A notebook of `papers`, each with its headings written as their roles
    /// say them, exported as a PDF at the page's own size.
    private func export(_ papers: [PageTemplate]) async throws -> (data: Data, pages: Int, text: [String]) {
        let fixture = try ExportFixture()
        let designed = papers.map { paper in
            LibraryStore.DesignedPage(template: paper, headings: PageTemplateLayout.layout(for: paper, size: size).headings.map {
                TextBox(frame: $0.frame, text: Self.words($0.role), fontSize: $0.fontSize,
                        color: $0.color ?? .black, alignment: $0.alignment, isBold: $0.isBold)
            })
        }
        let item = try await fixture.store.createNotebook(named: "Template", folderID: nil, pages: designed)
        let pages = try await fixture.store.pages(of: item.id)
        let output = try await fixture.exporter.export(itemName: "Template", pages: pages,
                                                       options: ExportOptions(format: .pdf, paperSize: .original))
        defer { output.removeTemporaryFiles() }
        let data = try Data(contentsOf: output.files[0])
        let document = try #require(PDFDocument(data: data))
        return (data, document.pageCount, (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" })
    }

    private static func words(_ role: PageTemplateLayout.HeadingRole) -> String {
        // Closed with a stop, so that no label's words begin another's.
        if case .label(let label) = role { return "L-\(label.rawValue)." }
        return "H-\(role)"
    }

    private func picture(of data: Data, page number: Int = 1) throws -> Picture {
        let page = try #require(CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init)?.page(at: number))
        let box = page.getBoxRect(.mediaBox)
        #expect(abs(box.width - size.width) < 0.5 && abs(box.height - size.height) < 0.5, "the page is not its own size")
        let width = Int(box.width * scale), height = Int(box.height * scale)
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: scale, y: scale)
            context.drawPDFPage(page)
            return true
        }
        #expect(drawn)
        return Picture(bytes: bytes, width: width, scale: scale)
    }

    private func isNear(_ pixel: (r: Int, g: Int, b: Int), _ color: RGBAColor, within tolerance: Double = 6) -> Bool {
        abs(Double(pixel.r) - color.red * 255) <= tolerance && abs(Double(pixel.g) - color.green * 255) <= tolerance
            && abs(Double(pixel.b) - color.blue * 255) <= tolerance
    }

    @Test func anInvoiceIsExportedAsDesigned() async throws {
        let exported = try await export([.docInvoice])
        #expect(exported.pages == 1)
        let picture = try picture(of: exported.data)
        let layout = PageTemplateLayout.layout(for: .docInvoice, size: size)
        let palette = try #require(PageTemplateLayout.palette(for: .docInvoice))

        // The header's gradient: the page's two tints at its two ends, in
        // the strip clear of the title and of the white box of facts.
        let band = try #require(layout.shapes.first { if case .gradient = $0.fill { true } else { false } }).rect
        let leading = picture.color(x: band.minX + 6, y: band.midY), trailing = picture.color(x: band.maxX - 5, y: band.midY)
        #expect(isNear(leading, palette.gradientStart), "the band starts \(leading)")
        #expect(isNear(trailing, palette.gradientEnd), "the band ends \(trailing)")
        #expect(leading != trailing, "no gradient: both ends are \(leading)")

        // The box of facts in the band is white, and so is the margin.
        let facts = try #require(layout.shapes.first { band.contains($0.rect) && $0.rect != band }).rect
        #expect(picture.ink(x: facts.minX + 6, y: facts.minY + 6) == 0, "the facts' box is not white")
        #expect(picture.ink(x: 12, y: 12) == 0 && picture.ink(x: size.width - 12, y: size.height - 12) == 0)

        // Total is the tinted box; Subtotal above it is white with a hairline.
        func box(_ label: PageTemplateLayout.Label) throws -> CGRect {
            let heading = try #require(layout.headings.first { $0.role == .label(label) })
            return try #require(layout.shapes.first { $0.rect.contains(heading.frame) && $0.rect.height < 40 }).rect
        }
        let total = try box(.total), subtotal = try box(.subtotal)
        #expect(isNear(picture.color(x: total.maxX - 40, y: total.midY), palette.band), "the total's box is not tinted")
        #expect(picture.ink(x: subtotal.maxX - 40, y: subtotal.midY) == 0, "the subtotal's box is not white")
        #expect(picture.ink(x: subtotal.minX, y: subtotal.midY) > 12, "the subtotal's box has no edge")

        // The table: a tinted strip of headings, rules across and lines down.
        let strip = try #require(layout.shapes.first { $0.fill == .solid(palette.band) && $0.rect.width > 300 }).rect
        #expect(isNear(picture.color(x: strip.maxX - 4, y: strip.midY), palette.band))
        let divider = try #require(layout.segments.first { $0.from.x == $0.to.x })
        #expect(picture.ink(x: divider.from.x, y: divider.from.y + 8) > 12, "no line between the columns")
        let row = try #require(layout.segments.first { $0.from.y == $0.to.y && $0.from.y > strip.maxY })
        #expect(picture.ink(x: row.from.x + 20, y: row.from.y) > 12, "no rule in the table")

        // Its words are text, each one once.
        let text = try #require(exported.text.first)
        for label in [PageTemplateLayout.Label.invoice, .invoiceNumber, .billTo, .amount, .subtotal, .tax, .total] {
            #expect(text.components(separatedBy: "L-\(label.rawValue).").count == 2, "“\(label)” is not text in the export: \(text)")
        }
    }

    /// Two pages, in order: the cover's panel is its gradient, the body's is
    /// a short bar, and each page has its own words.
    @Test func aReportIsACoverAndAPage() async throws {
        let exported = try await export([.docReportCover, .docReportBody])
        #expect(exported.pages == 2)
        #expect(exported.text[0].contains("L-reportTitle.") && !exported.text[0].contains("L-sectionTitle."))
        #expect(exported.text[1].contains("L-sectionTitle.") && exported.text[1].contains("L-keyPoints."))
        let palette = try #require(PageTemplateLayout.palette(for: .docReportCover))

        let cover = try picture(of: exported.data, page: 1)
        let panel = try #require(PageTemplateLayout.layout(for: .docReportCover, size: size).shapes.first).rect
        #expect(panel.height > size.height * 0.4)
        #expect(isNear(cover.color(x: panel.minX + 6, y: panel.minY + 40), palette.gradientStart, within: 8))
        #expect(isNear(cover.color(x: panel.maxX - 6, y: panel.maxY - 40), palette.gradientEnd, within: 8))
        // A rounded corner: the panel's very corner is paper.
        #expect(cover.ink(x: panel.minX + 1.5, y: panel.minY + 1.5) == 0, "the panel's corner is not round")

        let body = try picture(of: exported.data, page: 2)
        let bar = try #require(PageTemplateLayout.layout(for: .docReportBody, size: size).shapes.first).rect
        #expect(isNear(body.color(x: bar.minX + 4, y: bar.midY), palette.barStart, within: 16))
        #expect(isNear(body.color(x: bar.maxX - 4, y: bar.midY), palette.barEnd, within: 16))
    }

    /// Every document page exports, and prints light: most of it is paper.
    @Test(arguments: PageTemplate.allCases.filter(\.isDocumentPage))
    func everyDocumentPageExportsMostlyAsPaper(_ paper: PageTemplate) async throws {
        let exported = try await export([paper])
        let picture = try picture(of: exported.data)
        var dark = 0, samples = 0
        for y in stride(from: CGFloat(4), to: size.height - 4, by: 6) {
            for x in stride(from: CGFloat(4), to: size.width - 4, by: 6) {
                let c = picture.color(x: x, y: y)
                samples += 1
                // Darker than a light tint: ink, a rule, a word.
                if min(c.r, c.g, c.b) < 190 { dark += 1 }
            }
        }
        #expect(Double(dark) / Double(samples) < 0.04, "\(paper): \(dark) of \(samples) samples are dark")
        #expect(!exported.text[0].isEmpty)
    }
}

/// Redaction flattens the page's paper into a picture. The paper must come
/// out the right way up: a document page's header is at its head. Until
/// 2026-12-08 it came out upside down for every paper (`uprightSourceRaster`
/// drew it with no flip), which nobody saw on blank or lined paper.
@Suite struct DocumentPageRedactionTests {
    @Test(arguments: [PageTemplate.docInvoice, .docChecklist, .meeting, .lined])
    func aRedactedPagesPaperIsTheRightWayUp(_ paper: PageTemplate) async throws {
        let fixture = try ExportFixture()
        let size = LibraryStore.notebookPageSize
        let item = try await fixture.store.createItem(kind: .notebook, name: "Paper", pages: [
            .init(sourceSize: size, content: .template(paper)),
        ], assets: [])
        let page = try #require(try await fixture.store.pages(of: item.id).first)
        // One small rectangle at the foot of the page, out of the way.
        let png = try await PageRedaction.redactedPNG(for: page, rectangles: [NormalizedRect(x: 0.4, y: 0.97, width: 0.2, height: 0.02)],
                                                      renderer: PageRenderer(store: fixture.store), dpi: 72)
        let image = try #require(CGImageSourceCreateWithData(png as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        // Row 0 of a decoded picture is its top.
        var bytes = [UInt8](repeating: 255, count: image.width * image.height)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                          bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        #expect(drawn)
        func ink(x: CGFloat, y: CGFloat) -> Int {
            var darkest = 0
            for dy in [-1, 0, 1] {
                let row = min(max(Int(y * CGFloat(image.height) / size.height) + dy, 0), image.height - 1)
                let column = Int(x * CGFloat(image.width) / size.width)
                darkest = max(darkest, 255 - Int(bytes[row * image.width + column]))
            }
            return darkest
        }
        let layout = PageTemplateLayout.layout(for: paper, size: size)
        // The first rule of the paper, where the layout puts it, and the
        // same distance up from the foot, where it must not be.
        let rule = try #require(layout.segments.filter { $0.from.y == $0.to.y }.min { $0.from.y < $1.from.y })
        let x = (rule.from.x + rule.to.x) / 2
        #expect(ink(x: x, y: rule.from.y) > 10, "\(paper): its first rule is not where the page has it")
        if let band = layout.shapes.first(where: { if case .gradient = $0.fill { true } else { false } }) {
            #expect(ink(x: band.rect.minX + 6, y: band.rect.midY) > 6, "\(paper): the header band is not at the head")
            #expect(ink(x: band.rect.minX + 6, y: size.height - band.rect.midY) < 4, "\(paper): the header band is at the foot")
        }
    }
}
