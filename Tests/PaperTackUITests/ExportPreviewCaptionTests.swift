import Testing
@testable import PaperTackUI

/// The words under the export sheet's preview.
@Suite struct ExportPreviewCaptionTests {
    @Test func aDocumentOfSeveralPagesNamesItsCount() {
        #expect(ExportPreview.caption(page: 1, of: 3) == L10n.exportPreviewCaptionOfMany(1, 3))
        #expect(ExportPreview.caption(page: 2, of: 2) == L10n.exportPreviewCaptionOfMany(2, 2))
    }

    @Test func aOnePageDocumentKeepsItsCaption() {
        #expect(ExportPreview.caption(page: 1, of: 1) == L10n.exportPreviewCaption(1))
    }

    @Test func theTwoCaptionsDiffer() {
        #expect(L10n.exportPreviewCaptionOfMany(1, 3) != L10n.exportPreviewCaption(1))
    }
}
