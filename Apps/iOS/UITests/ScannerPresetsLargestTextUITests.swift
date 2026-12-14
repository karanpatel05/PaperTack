import UIKit
import XCTest

/// The scanner review's "Page presets" chips at the largest text size: each
/// name whole, read from the picture (`WordsOnScreen`). In a fixed 64-point
/// box a name kept a letter or two ("O", "A", "E", "G", "Bl", "H", "C…";
/// QA 3, 13-inch, 2026-12-13). The strip scrolls sideways, so each chip is
/// brought into sight before it is read.
@MainActor final class ScannerPresetsLargestTextUITests: XCTestCase {
    private static let presets = ["original", "auto", "enhanced", "grayscale", "blackAndWhite", "highContrast", "cleanup"]
    private static let names: [String: [String]] = [
        "en": ["Original", "Auto", "Enhanced", "Grayscale", "Black & White", "High Contrast", "Cleanup"],
        "fr": ["Original", "Auto", "Amélioré", "Niveaux de gris", "Noir et blanc", "Contraste élevé", "Nettoyage"],
        "es": ["Original", "Auto", "Mejorado", "Escala de grises", "Blanco y negro", "Alto contraste", "Limpiar"],
    ]

    func testEveryPresetKeepsItsNameWholeAtTheLargestTextSize() throws {
        let fixture = URL(fileURLWithPath: "/tmp/papertack-scanner-presets-\(UUID().uuidString).png")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 320), format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 240, height: 320))
            UIColor.darkGray.setFill(); context.fill(CGRect(x: 24, y: 36, width: 160, height: 12))
        }
        try XCTUnwrap(image.pngData()).write(to: fixture)
        defer { try? FileManager.default.removeItem(at: fixture) }
        var broken: [String] = []
        for language in ["en", "fr", "es"] {
            let app = XCUIApplication()
            app.launchArguments = ["-PaperTackLibraryPath", "/tmp/papertack-scanner-presets-\(UUID().uuidString)",
                                   "-PaperTackDebugSkipWelcome", "YES", "-AppleLanguages", "(\(language))",
                                   "-AppleLocale", language == "en" ? "en_US" : language,
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                                   "-PaperTackDebugScannerImages", fixture.path,
                                   "-scanner.defaultMode", "document", "-scanner.defaultPreset", "original",
                                   "-scanner.autoOnEntry", "NO"]
            app.launch()
            XCTAssertTrue(app.buttons["scanner.finish"].waitForExistence(timeout: 25), "\(language): no review screen")
            for (id, name) in zip(Self.presets, Self.names[language, default: []]) {
                let tile = app.buttons["scanner.preset.\(id)"]
                guard tile.waitForExistence(timeout: 5) else { broken.append("\(language) \(id): not found"); continue }
                // Into sight within the strip, which clips its chips a little
                // inside the screen's edges (named since the fix; before it,
                // the screen stands in): held flicks along it, left or right.
                let strip = app.scrollViews["scanner.presets"].firstMatch
                for _ in 0..<12 {
                    let frame = tile.frame, room = strip.exists ? strip.frame : app.frame
                    if frame.minX >= room.minX - 1 && frame.maxX <= room.maxX + 1 { break }
                    let start = app.coordinate(withNormalizedOffset: .zero)
                        .withOffset(CGVector(dx: room.midX, dy: frame.midY))
                    // By what sticks out, and a little more: a whole chip's
                    // width swung a long chip past the other edge, to and fro.
                    let dx: CGFloat = frame.maxX > room.maxX + 1
                        ? -(frame.maxX - room.maxX + 16) : (room.minX - frame.minX + 16)
                    start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)),
                                withVelocity: 400, thenHoldForDuration: 0.3)
                }
                let shot = XCTAttachment(screenshot: tile.screenshot())
                shot.name = "\(language)-\(id)"; shot.lifetime = .keepAlways; add(shot)
                let (missing, read) = try tile.wordsNotWhole(of: [name])
                if !missing.isEmpty { broken.append("\(language) \(id): \(missing) (read: \(read))") }
            }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "\(language)-scanner-presets"; shot.lifetime = .keepAlways; add(shot)
            app.terminate()
        }
        XCTAssertTrue(broken.isEmpty, "Not whole at the largest text size:\n" + broken.joined(separator: "\n"))
    }
}
