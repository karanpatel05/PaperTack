import CoreGraphics
import Foundation
import ImageIO
import PaperTackCore
import PaperTackRender
import PaperTackStore
import UniformTypeIdentifiers

/// A copy of a file kept as it came, carrying the PaperTack mark a free
/// user's exports carry (owner, 2026-12-14: "a free users should not have
/// option to export any document without watermark of papertack", backups
/// excepted). A file item and a PDF's attachment are handed out as
/// themselves, so without this a free user could take a PDF or a picture
/// out unmarked.
///
/// - A PDF: every page drawn again into a new PDF, as vectors, with the
///   marks its annotations keep for paper, and the mark over it.
/// - A picture: read upright, the mark drawn on, written back in its own
///   format, or as PNG where the system cannot write that format.
/// - Anything else (sound, video, an archive, an Office file, data) has no
///   page to draw a mark on and goes as it is (PM, 2026-12-14).
public enum MarkedFileCopy {
    public enum Outcome: Equatable, Sendable {
        /// Not a PDF or a picture: nothing to draw a mark on.
        case cannotCarryMark
        /// A PDF or a picture this copy cannot draw again as it is: a PDF
        /// that needs a password, or whose author limited copying or
        /// printing (a copy drawn again would drop the limits), or a picture
        /// the system cannot read.
        case unmarkable
        /// The marked copy, in the directory given.
        case marked(URL)
    }

    /// Whether a file of this type gets the mark: a PDF or a picture.
    public static func carriesMark(uti: String) -> Bool {
        guard let type = UTType(uti) else { return false }
        return type.conforms(to: .pdf) || type.conforms(to: .image)
    }

    /// Writes the marked copy of `source` into `directory`. `filename` is
    /// the name it goes out under; its extension follows the format written.
    public static func make(from source: URL, uti: String, filename: String, mark: Watermark,
                            in directory: URL) throws -> Outcome {
        guard carriesMark(uti: uti), let type = UTType(uti) else { return .cannotCarryMark }
        try DebugFullDisk.refuseWriteIfAsked()
        let base = ExportNaming.baseName((filename as NSString).deletingPathExtension)
        return type.conforms(to: .pdf)
            ? try markPDF(source, base: base, mark: mark, in: directory)
            : try markImage(source, type: type, base: base, mark: mark, in: directory)
    }

    private static func markPDF(_ source: URL, base: String, mark: Watermark, in directory: URL) throws -> Outcome {
        guard let data = try? Data(contentsOf: source, options: .mappedIfSafe),
              let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider), document.numberOfPages > 0 else { return .unmarkable }
        // Locked, or under its author's limits: a copy drawn again would open
        // for anyone, or without the limits.
        if document.isEncrypted {
            if !document.isUnlocked { _ = document.unlockWithPassword("") }
            guard document.isUnlocked, document.allowsCopying, document.allowsPrinting else { return .unmarkable }
        }
        let url = directory.appendingPathComponent("\(base).pdf")
        guard let context = CGContext(url as CFURL, mediaBox: nil, nil) else { throw ExportError.writeFailed }
        for number in 1...document.numberOfPages {
            guard let page = document.page(at: number) else { continue }
            let box = page.getBoxRect(.cropBox)
            let size = PageGeometry.uprightPDFSize(box: box, rotationDegrees: Int(page.rotationAngle))
            var media = CGRect(origin: .zero, size: size)
            context.beginPage(mediaBox: &media)
            context.saveGState()
            // Page space: points, top-left origin, y down, as the renderer
            // and the watermark draw.
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            let annotations = PageAnnotations.load(from: data, document: document, pageNumber: number, use: .paper)
            PageRenderer.drawPDFContent(document, pageNumber: number, sourceSize: size, annotations: annotations, in: context)
            WatermarkDrawing.draw(mark, pageSize: size, in: context)
            context.restoreGState()
            context.endPage()
        }
        context.closePDF()
        return .marked(url)
    }

    private static func markImage(_ source: URL, type: UTType, base: String, mark: Watermark,
                                  in directory: URL) throws -> Outcome {
        guard let input = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(input) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
              let storedWidth = properties[kCGImagePropertyPixelWidth] as? Int,
              let storedHeight = properties[kCGImagePropertyPixelHeight] as? Int,
              storedWidth > 0, storedHeight > 0,
              // Upright, as the picture is seen: its orientation applied, so
              // the mark lands in the corner a viewer sees as bottom left.
              let upright = CGImageSourceCreateThumbnailAtIndex(input, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: max(storedWidth, storedHeight),
              ] as CFDictionary)
        else { return .unmarkable }
        let width = upright.width, height = upright.height
        // Transparency kept: a picture on a clear background stays clear.
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw ExportError.writeFailed }
        context.draw(upright, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        WatermarkDrawing.draw(mark, pageSize: CGSize(width: width, height: height), in: context)
        guard let marked = context.makeImage() else { throw ExportError.writeFailed }

        let writable = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        let written = writable.contains(type.identifier) ? type : UTType.png
        let url = directory.appendingPathComponent("\(base).\(written.preferredFilenameExtension ?? "png")")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, written.identifier as CFString, 1, nil)
        else { throw ExportError.writeFailed }
        // The picture's resolution, when it gave one; not its orientation,
        // which is in the pixels now.
        var options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92]
        if let dpi = properties[kCGImagePropertyDPIWidth] { options[kCGImagePropertyDPIWidth] = dpi }
        if let dpi = properties[kCGImagePropertyDPIHeight] { options[kCGImagePropertyDPIHeight] = dpi }
        CGImageDestinationAddImage(destination, marked, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ExportError.writeFailed }
        return .marked(url)
    }
}
