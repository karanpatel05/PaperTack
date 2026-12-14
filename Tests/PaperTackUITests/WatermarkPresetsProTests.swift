import Foundation
import PaperTackCore
import PaperTackExport
import Testing
@testable import PaperTackUI

/// Which watermarks a free user may export with (owner, 2026-12-14: "only
/// paid user should have none or custom option for watermark"). None and
/// Custom are Pro; PaperTack, Confidential, Draft and Approved stay free, and
/// a free user starts at PaperTack (PM). Pro keeps every choice and starts
/// at None.
@Suite struct WatermarkPresetsProTests {
    private static let free: [WatermarkPreset?] = [.paperTack, .confidential, .draft, .approved]

    @Test func aFreeUsersTapOnNoneOrCustomOpensThePaywallNamingIt() {
        #expect(WatermarkTileTap.of(nil, allowsNone: false, allowsCustom: false) == .refuse(.removeWatermark))
        #expect(WatermarkTileTap.of(.custom, allowsNone: false, allowsCustom: false) == .refuse(.customWatermark))
        for preset in Self.free {
            #expect(WatermarkTileTap.of(preset, allowsNone: false, allowsCustom: false) == .choose(preset),
                    "\(String(describing: preset))")
        }
    }

    @Test func proChoosesAnything() {
        for preset in Self.free + [nil, .custom] {
            #expect(WatermarkTileTap.of(preset, allowsNone: true, allowsCustom: true) == .choose(preset))
        }
    }

    @Test func aFreeUserStartsAtPaperTackAndProAtNone() {
        #expect(WatermarkDraft().settled(allowsNone: false, allowsCustom: false).preset == .paperTack)
        #expect(WatermarkDraft().settled(allowsNone: true, allowsCustom: true).preset == nil)
    }

    /// A subscription that lapsed with the sheet open: None or Custom fall
    /// back to PaperTack; a free preset already chosen is kept as it is.
    @Test func aLapsedProsNoneOrCustomFallsBackToPaperTack() {
        var custom = WatermarkDraft()
        custom.choose(.custom)
        custom.text = "Mine"
        #expect(custom.settled(allowsNone: false, allowsCustom: false).preset == .paperTack)
        #expect(WatermarkDraft().settled(allowsNone: false, allowsCustom: false) == WatermarkDraft.freeStart)
        var draft = WatermarkDraft()
        draft.choose(.draft)
        draft.placement = .tiled
        #expect(draft.settled(allowsNone: false, allowsCustom: false) == draft)
    }

    /// Pro confirmed after the sheet opened as free (StoreKit answers after
    /// launch): the free start, untouched, goes back to Pro's None; a choice
    /// the reader made stays.
    @Test func confirmedProGoesBackToNoneOnlyFromTheUntouchedFreeStart() {
        #expect(WatermarkDraft.freeStart.settled(allowsNone: true, allowsCustom: true, proJustConfirmed: true).preset == nil)
        var confidential = WatermarkDraft()
        confidential.choose(.confidential)
        #expect(confidential.settled(allowsNone: true, allowsCustom: true, proJustConfirmed: true) == confidential)
        // Opening the sheet as Pro is not a confirmation: PaperTack chosen stays.
        #expect(WatermarkDraft.freeStart.settled(allowsNone: true, allowsCustom: true) == WatermarkDraft.freeStart)
    }

    /// Checked again as the export starts, in any format that carries a
    /// watermark; text formats carry none and are Pro for their own reason.
    @Test func anExportWithNoneOrCustomNeedsPro() {
        var custom = WatermarkDraft()
        custom.choose(.custom)
        #expect(ExportSheet.proFeature(forWatermark: WatermarkDraft(), carried: true) == .removeWatermark)
        #expect(ExportSheet.proFeature(forWatermark: custom, carried: true) == .customWatermark)
        #expect(ExportSheet.proFeature(forWatermark: WatermarkDraft(), carried: false) == nil)
        for preset in Self.free {
            var draft = WatermarkDraft()
            draft.choose(preset)
            #expect(ExportSheet.proFeature(forWatermark: draft, carried: true) == nil, "\(String(describing: preset))")
        }
    }

    /// The paywall lists both: exports with no watermark at all, and a
    /// watermark in the reader's own words.
    @Test func thePaywallListsNoWatermarkAndCustom() {
        #expect(ProFeature.listed.contains(.removeWatermark))
        #expect(ProFeature.listed.contains(.customWatermark))
        #expect(!ProFeature.customWatermark.title.isEmpty)
        // No watermark at all, not only the corner mark's absence.
        #expect(!ProFeature.removeWatermark.title.contains(Brand.displayName))
    }
}
