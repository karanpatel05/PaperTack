import CoreGraphics
import Foundation
import PaperTackCore

extension PageRenderer {
    /// A paper with text boxes on it, as a picture on white: what a new page
    /// of `template` looks like with `textBoxes` written on it.
    ///
    /// For the Templates gallery, whose cards and preview show the page
    /// itself and not artwork of it. Needs no library: nothing is read or
    /// written, and the page does not exist yet. Drawn by the same code as a
    /// page on screen and in an export (`drawTemplate`, `drawTextBox`).
    public static func templatePreview(_ template: PageTemplate, size: CGSize, textBoxes: [TextBox],
                                       pixelsPerPoint: CGFloat) throws -> CGImage {
        guard pixelsPerPoint.isFinite, pixelsPerPoint > 0, size.width > 0, size.height > 0 else {
            throw RenderError.outputTooLarge
        }
        let width = max(1, Int((size.width * pixelsPerPoint).rounded()))
        let height = max(1, Int((size.height * pixelsPerPoint).rounded()))
        guard width * height <= maxPixelCount else { throw RenderError.outputTooLarge }
        return try bitmap(width: width, height: height) { ctx in
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // Source space (y down) into the bitmap (y up).
            ctx.concatenate(CGAffineTransform(a: CGFloat(width) / size.width, b: 0, c: 0,
                                              d: -CGFloat(height) / size.height, tx: 0, ty: CGFloat(height)))
            drawTemplate(template, size: size, in: ctx)
            for box in textBoxes { drawTextBox(box, in: ctx) }
        }
    }
}
