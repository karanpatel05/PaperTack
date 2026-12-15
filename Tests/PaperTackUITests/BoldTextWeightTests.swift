import SwiftUI
import Testing
@testable import PaperTackUI

/// Bold Text: with the reader's setting on, each of the app's weights is one
/// step heavier, as iOS makes SF heavier (regular to semibold, semibold to
/// bold), up to the face's heaviest: Plus Jakarta Sans is a variable font
/// from 200 to 800, so nothing goes past `.heavy` (QA 3's finding; the PM's
/// approval, 2026-12-15).
@Suite struct BoldTextWeightTests {
    static let all: [Font.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]

    @Test func withBoldTextOffEveryWeightIsItsOwn() {
        for weight in Self.all {
            #expect(AppFont.weight(weight, bold: false) == weight)
        }
    }

    @Test func withBoldTextOnEachWeightIsOneStepHeavier() {
        #expect(AppFont.weight(.ultraLight, bold: true) == .thin)
        #expect(AppFont.weight(.thin, bold: true) == .light)
        #expect(AppFont.weight(.light, bold: true) == .regular)
        #expect(AppFont.weight(.regular, bold: true) == .semibold)
        #expect(AppFont.weight(.medium, bold: true) == .semibold)
        #expect(AppFont.weight(.semibold, bold: true) == .bold)
        #expect(AppFont.weight(.bold, bold: true) == .heavy)
    }

    @Test func nothingGoesPastTheFacesHeaviest() {
        #expect(AppFont.weight(.heavy, bold: true) == .heavy)
        #expect(AppFont.weight(.black, bold: true) == .heavy)
    }
}
