import CoreGraphics
import Foundation
import Testing
import PaperTackCore
@testable import PaperTackExport

/// The free PaperTack mark reads on any page (PM, 2026-12-14). At 55% in the
/// brand's violet it measured 1.05:1 on a dark wooden desk in the owner's
/// photo, and 3.0:1 even on white: now it sits on a light plate with a thin
/// dark outline, its ink at full strength.
@Suite struct FreeMarkPlateTests {
    private let letter = CGSize(width: 612, height: 792)
    private let mark = Watermark.attribution(name: "PaperTack", logo: syntheticLogo())

    private func page(_ gray: CGFloat) -> CGImage {
        let ctx = CGContext(data: nil, width: Int(letter.width), height: Int(letter.height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
        ctx.fill(CGRect(origin: .zero, size: letter))
        return ctx.makeImage()!
    }

    private static func luminance(_ c: (r: Double, g: Double, b: Double)) -> Double {
        func lin(_ v: Double) -> Double { let s = v / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    private static func contrast(_ a: (r: Double, g: Double, b: Double), _ b: (r: Double, g: Double, b: Double)) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Inside the mark's box on `background`: the plate's colour (the lightest
    /// pixel) and the ink's (the darkest violet one).
    private func measure(on background: CGFloat) throws -> (plate: (r: Double, g: Double, b: Double),
                                                           ink: (r: Double, g: Double, b: Double)) {
        let image = try WatermarkDrawing.applying([mark], to: page(background), pageSize: letter)
        let bitmap = WatermarkBitmap(image)
        let box = try #require(WatermarkDrawing.marks(for: mark, pageSize: letter).first).boundingBox.integral
        var plate = (r: 0.0, g: 0.0, b: 0.0), ink = (r: 255.0, g: 255.0, b: 255.0)
        for y in Int(box.minY)..<Int(box.maxY) {
            for x in Int(box.minX)..<Int(box.maxX) {
                let i = (y * bitmap.width + x) * 4
                let c = (r: Double(bitmap.bytes[i]), g: Double(bitmap.bytes[i + 1]), b: Double(bitmap.bytes[i + 2]))
                if Self.luminance(c) > Self.luminance(plate) { plate = c }
                if c.b > c.g + 60, Self.luminance(c) < Self.luminance(ink) { ink = c }
            }
        }
        return (plate, ink)
    }

    @Test func theFreeMarkSitsOnAPlateAtFullStrength() {
        #expect(mark.onPlate)
        #expect(mark.opacity == 1)
        #expect(mark.color == RGBAColor(red: 0.333, green: 0.129, blue: 0.796))
    }

    /// On a black page and on a white one: the plate is light, and the
    /// violet ink on it reads at 4.5:1 or more.
    @Test func itReadsOnBlackAndOnWhite() throws {
        for background: CGFloat in [0, 1] {
            let (plate, ink) = try measure(on: background)
            #expect(Self.luminance(plate) > 0.75, "plate \(plate) on \(background)")
            #expect(Self.contrast(ink, plate) >= 4.5, "ink \(ink) on plate \(plate), page \(background)")
        }
    }

    /// Still a corner mark: inside the margin, a line of type high.
    @Test func itStaysSmallInItsCorner() throws {
        let box = try #require(WatermarkDrawing.marks(for: mark, pageSize: letter).first).boundingBox
        let margin = WatermarkDrawing.cornerMargin
        #expect(abs(box.minX - margin) < 0.5)
        #expect(abs(box.maxY - (letter.height - margin)) < 0.5)
        #expect(box.height < 24 && box.width < 140)
    }
}
