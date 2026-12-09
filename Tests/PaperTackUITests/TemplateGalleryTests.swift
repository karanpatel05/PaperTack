import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import PaperTackCore
import PaperTackRender
import PaperTackStore
@testable import PaperTackUI

/// The Templates gallery: a template makes an ordinary notebook of its
/// pages, each with its headings in the reader's language; every heading
/// fits its box in en, fr and es on A4 and on US Letter; and the gallery's
/// pictures are the pages themselves.
@MainActor @Suite struct TemplateGalleryTests {
    nonisolated static let a4 = CGSize(width: 595.28, height: 841.89)
    nonisolated static let letter = CGSize(width: 612, height: 792)
    nonisolated static let documentPages = PageTemplate.allCases.filter(\.isDocumentPage)

    private func calendar(_ language: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: language == "en" ? "en_US" : (language == "fr" ? "fr_FR" : "es_ES"))
        return calendar
    }

    /// The page's text boxes in `language`, from that language's table.
    private func boxes(_ page: PageTemplate, _ language: String, size: CGSize = a4) throws -> [TextBox] {
        let table = try LocalizationTests.table(language)
        return TemplateHeadings.textBoxes(for: page, size: size, calendar: calendar(language)) { role in
            TemplateHeadings.key(for: role).flatMap { table[$0] }
        }
    }

    private func library() async throws -> (LibrarySession, LibraryModel, LibraryStore, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let session = LibrarySession(libraryURL: root)
        await session.bootstrap()
        let store = try #require(session.environment?.store)
        return (session, LibraryModel(session: session, startsAtHome: true), store, root)
    }

    // MARK: - Words

    /// Every label has its words in every language, and `L10n.templateLabel`
    /// reads the key `TemplateHeadings` writes with.
    @Test(arguments: LocalizationTests.languages)
    func everyLabelHasWords(_ language: String) throws {
        let table = try LocalizationTests.table(language)
        for label in PageTemplateLayout.Label.allCases {
            let words = table[TemplateHeadings.labelKey(label)]
            #expect(words?.isEmpty == false, "\(language): \(label) has no words")
        }
        let english = try LocalizationTests.table("en")
        for label in PageTemplateLayout.Label.allCases where language == "en" {
            #expect(english[TemplateHeadings.labelKey(label)] == L10n.templateLabel(label), "\(label)")
        }
    }

    /// On US Letter too, which is narrower in the columns that matter and
    /// shorter: every heading on one line inside its box, measured the way
    /// the renderer lays text boxes out. (`TemplateHeadingsTests` does A4,
    /// for every paper.)
    @Test(arguments: LocalizationTests.languages)
    func everyHeadingFitsItsBoxOnLetterToo(_ language: String) throws {
        for page in Self.documentPages {
            let boxes = try boxes(page, language, size: Self.letter)
            #expect(boxes.count == PageTemplateLayout.layout(for: page, size: Self.letter).headings.count,
                    "\(language) \(page): a heading has no words")
            for box in boxes {
                let font = CTFontCreateWithName(box.postScriptFontName as CFString, CGFloat(box.fontSize), nil)
                let text = NSAttributedString(string: box.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
                let width = CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text), nil, nil, nil)
                #expect(width <= box.frame.width, "\(language) \(page): “\(box.text)” is \(width) wide in \(box.frame.width)")
                let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(text), CFRange(location: 0, length: 0),
                                                     CGPath(rect: CGRect(origin: .zero, size: box.frame.size), transform: nil), nil)
                #expect(CTFrameGetVisibleStringRange(frame).length == (box.text as NSString).length,
                        "\(language) \(page): “\(box.text)” is clipped by its box")
            }
        }
    }

    /// A title in ink, labels in slate, an amount's label where it belongs:
    /// the heading's colour and alignment reach the text box.
    @Test func aDocumentPagesWordsHaveItsColours() throws {
        let invoice = try boxes(.docInvoice, "en")
        let title = try #require(invoice.first { $0.text == "Invoice" })
        #expect(title.isBold && title.fontSize == 28 && title.color == PageTemplateLayout.Palette.ink)
        let label = try #require(invoice.first { $0.text == "Bill To" })
        #expect(label.color == PageTemplateLayout.Palette.label && label.fontSize < 10)
        let date = try #require(try boxes(.docLetter, "en").first { $0.text == "Date" })
        #expect(date.alignment == .trailing)
        let chip = try #require(try boxes(.docReportCover, "en").first { $0.text == "Report" })
        #expect(chip.alignment == .center)
        // A paper's headings are the grey they always were.
        #expect(TemplateHeadings.textBoxes(for: .meeting).allSatisfy { $0.color.red == PageTemplateLayout.headingGray })
    }

    @Test func everyTemplateAndCategoryHasANameAndEveryPageATitle() {
        for template in DocumentTemplate.allCases {
            #expect(!template.title.isEmpty && !template.title.contains("gallery."), "\(template)")
            #expect(!template.detail.isEmpty && !template.detail.contains("gallery."), "\(template)")
        }
        for category in DocumentTemplate.Category.allCases { #expect(!category.title.contains("gallery.")) }
        for page in Self.documentPages { #expect(!page.notebookTitle.isEmpty && !page.notebookTitle.contains(".")) }
        #expect(PageTemplate.Group.document.title == L10n.paperGroupDocument)
    }

    /// The gallery says what the invoice and the budget do not do.
    @Test(arguments: LocalizationTests.languages)
    func theInvoiceAndTheBudgetSayNothingIsCalculated(_ language: String) throws {
        let said = ["en": "nothing is calculated", "fr": "Rien n’est calculé", "es": "no se calcula nada"]
        for template in ["invoice", "monthlyBudget"] {
            let detail = try #require(try LocalizationTests.table(language)["gallery.template.\(template).detail"])
            #expect(detail.contains(try #require(said[language])), "\(detail)")
        }
    }

    /// The agreement says it has no legal wording, and it has none: every
    /// word on its page is a heading of three words at most.
    @Test(arguments: LocalizationTests.languages)
    func theAgreementHasNoLegalWordingAndSaysSo(_ language: String) throws {
        let detail = try #require(try LocalizationTests.table(language)["gallery.template.agreement.detail"])
        let said = ["en": "no legal wording", "fr": "aucun texte juridique", "es": "no contiene texto legal"]
        #expect(detail.contains(try #require(said[language])), "\(detail)")
        for box in try boxes(.docAgreement, language) {
            #expect(box.text.split(separator: " ").count <= 3, "\(language): “\(box.text)” reads as wording")
        }
    }

    // MARK: - Making the notebook

    @Test(arguments: DocumentTemplate.allCases)
    func aTemplateMakesANotebookOfItsPagesWithTheirHeadings(_ template: DocumentTemplate) async throws {
        let (_, model, store, root) = try await library()
        defer { try? FileManager.default.removeItem(at: root) }

        let id = try await model.createNotebook(from: template)

        let reopened = try LibraryStore(directory: root)
        let item = try #require(try await reopened.item(id))
        #expect(item.kind == .notebook && item.name == template.title)
        let pages = try await reopened.pages(of: id)
        #expect(pages.map(\.content) == template.pages.map { .template($0) })
        #expect(pages.allSatisfy { $0.sourceSize == LibraryStore.notebookPageSize })
        for (page, paper) in zip(pages, template.pages) {
            let texts = try await reopened.objects(on: page.id).compactMap { object -> TextBox? in
                if case .text(let box) = object.payload { box } else { nil }
            }
            #expect(texts == TemplateHeadings.textBoxes(for: paper), "\(paper): the headings, in order")
            #expect(!texts.isEmpty)
        }
        // Typed text like any other: found by the library's search.
        let word = try #require(TemplateHeadings.textBoxes(for: template.pages[0]).first?.text)
        #expect(try await store.search(word).contains(id), "“\(word)” is not found")
        #expect(try await reopened.integrityCheck().isEmpty)
    }

    /// Two from one template are two notebooks, the second named apart.
    @Test func usingATemplateTwiceMakesTwoNotebooks() async throws {
        let (_, model, store, root) = try await library()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try await model.createNotebook(from: .invoice)
        let second = try await model.createNotebook(from: .invoice)
        #expect(first != second)
        let names = try await store.items(in: .all).map(\.item.name).sorted()
        #expect(names.count == 2 && names[0] == DocumentTemplate.invoice.title && names[1] != names[0], "\(names)")
    }

    /// Free, and an ordinary notebook: it goes into the folder being shown.
    @Test func aTemplatesNotebookGoesIntoTheFolderBeingShown() async throws {
        let (_, model, store, root) = try await library()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try await store.createFolder(named: "Clients")
        model.sidebarSelection = .folder(folder.id)
        let id = try await model.createNotebook(from: .letter)
        #expect(try await store.item(id)?.folderID == folder.id)
    }

    /// Scrolling past the end of a document page appends another with its
    /// labels; a paper still appends bare. Undo takes page and labels away.
    @Test func anAppendedDocumentPageHasItsLabelsAndAnAppendedPaperHasNone() async throws {
        let (session, model, store, root) = try await library()
        defer { try? FileManager.default.removeItem(at: root) }
        let report = try await model.createNotebook(from: .report)
        let document = DocumentModel(itemID: report, session: session)
        await document.load()
        let last = try #require(document.pages.last)
        document.selectedPageID = last.id
        let undo = UndoManager()
        undo.groupsByEvent = false

        undo.beginUndoGrouping()
        try await document.appendNotebookPage(after: last.id, undoManager: undo)
        undo.endUndoGrouping()

        #expect(document.pages.count == 3)
        let added = try #require(document.pages.last)
        #expect(added.content == .template(.docReportBody))
        let labels = try await store.objects(on: added.id).count
        #expect(labels == TemplateHeadings.textBoxes(for: .docReportBody).count && labels > 0)

        let planner = try await model.createNotebook(named: "Week", template: .planner)
        let plain = DocumentModel(itemID: planner, session: session)
        await plain.load()
        let only = try #require(plain.pages.last)
        plain.selectedPageID = only.id
        try await plain.appendNotebookPage(after: only.id, undoManager: nil)
        let bare = try #require(plain.pages.last)
        #expect(plain.pages.count == 2 && bare.id != only.id)
        #expect(try await store.objects(on: bare.id).isEmpty, "a paper appends bare, as before")
    }

    /// Add Page with a document page chosen writes its headings, like the
    /// meeting and planner papers.
    @Test func aDocumentPageAddedToAnyNotebookHasItsHeadings() async throws {
        let (session, model, store, root) = try await library()
        defer { try? FileManager.default.removeItem(at: root) }
        let notebook = try await model.createNotebook(named: "Clients", template: .lined)
        let document = DocumentModel(itemID: notebook, session: session)
        await document.load()
        try await document.addNotebookPage(.docInvoice, after: document.selectedPageID, undoManager: nil)
        let added = try #require(document.pages.last)
        #expect(added.content == .template(.docInvoice))
        #expect(try await store.objects(on: added.id).count == TemplateHeadings.textBoxes(for: .docInvoice).count)
    }

    // MARK: - Pictures

    /// Red, green, blue at (`x`, `y`) in the page's own points from the top left.
    private func color(_ image: CGImage, x: CGFloat, y: CGFloat, size: CGSize) throws -> (r: Int, g: Int, b: Int) {
        var pixel = [UInt8](repeating: 0, count: 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let drawn: Bool = pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            let sx = CGFloat(image.width) / size.width, sy = CGFloat(image.height) / size.height
            // The picture's row 0 is the page's top; this context's y runs up.
            context.draw(image, in: CGRect(x: -x * sx, y: -(CGFloat(image.height) - y * sy - 1), width: CGFloat(image.width),
                                           height: CGFloat(image.height)))
            return true
        }
        #expect(drawn)
        return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
    }

    /// The gallery's picture is the page: its gradient is at the top, where
    /// the layout puts it, in the page's colours, and the foot is paper.
    @Test(arguments: documentPages)
    func aPicturesBandsAreWhereTheLayoutPutsThem(_ page: PageTemplate) throws {
        let size = Self.a4
        let image = try PageRenderer.templatePreview(page, size: size, textBoxes: try boxes(page, "en"), pixelsPerPoint: 2)
        #expect(image.width == Int((size.width * 2).rounded()) && image.height == Int((size.height * 2).rounded()))
        let layout = PageTemplateLayout.layout(for: page, size: size)
        let band = try #require(layout.shapes.first { if case .gradient = $0.fill { true } else { false } })
        guard case .gradient(let from, let to) = band.fill else { return }
        #expect(band.rect.midY < size.height / 2, "the gradient leads the page")
        // Near its two ends, on its middle line, clear of its rounded corners.
        let inset = min(band.rect.width * 0.08, 12)
        let leading = try color(image, x: band.rect.minX + inset, y: band.rect.midY, size: size)
        let trailing = try color(image, x: band.rect.maxX - inset, y: band.rect.midY, size: size)
        func near(_ pixel: (r: Int, g: Int, b: Int), _ color: RGBAColor, _ other: RGBAColor) -> Bool {
            func distance(_ c: RGBAColor) -> Double {
                abs(Double(pixel.r) - c.red * 255) + abs(Double(pixel.g) - c.green * 255) + abs(Double(pixel.b) - c.blue * 255)
            }
            return distance(color) < distance(other)
        }
        // Words or a pill may cover an end of a header band; a bar has neither.
        if band.rect.height <= 8 {
            #expect(near(leading, from, to), "\(page): the bar starts \(leading)")
            #expect(near(trailing, to, from), "\(page): the bar ends \(trailing)")
        } else {
            #expect(leading != (255, 255, 255), "\(page): no band at its leading end")
        }
        // The same spot mirrored top to bottom is not the band: the page is the right way up.
        let mirrored = try color(image, x: band.rect.minX + inset, y: size.height - band.rect.midY, size: size)
        #expect(mirrored != leading, "\(page): the picture is upside down or the same top and bottom")
        let corner = try color(image, x: 8, y: size.height - 8, size: size)
        #expect(corner == (255, 255, 255), "the margin is paper")
    }

    /// Words are drawn on the picture: a title's box has ink in it.
    @Test func aPictureHasItsWords() throws {
        let size = Self.a4
        let words = try boxes(.docInvoice, "en")
        let with = try PageRenderer.templatePreview(.docInvoice, size: size, textBoxes: words, pixelsPerPoint: 2)
        let without = try PageRenderer.templatePreview(.docInvoice, size: size, textBoxes: [], pixelsPerPoint: 2)
        let title = try #require(words.first { $0.text == "Invoice" })
        var differs = false
        for x in stride(from: title.frame.minX + 1, to: title.frame.minX + 90, by: 1.5) {
            let a = try color(with, x: x, y: title.frame.minY + 16, size: size)
            let b = try color(without, x: x, y: title.frame.minY + 16, size: size)
            if a != b { differs = true; break }
        }
        #expect(differs, "the title is not drawn")
    }

    /// `PAPERTACK_TEMPLATE_SHOTS=<folder> ./scripts/test.sh --filter writesThePagesAsPictures`
    /// writes every document page in en, fr and es as a PNG, for looking at.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PAPERTACK_TEMPLATE_SHOTS"] != nil))
    func writesThePagesAsPictures() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["PAPERTACK_TEMPLATE_SHOTS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for language in LocalizationTests.languages {
            for (size, name) in [(Self.a4, "a4"), (Self.letter, "letter")] {
                for page in Self.documentPages {
                    let image = try PageRenderer.templatePreview(page, size: size, textBoxes: try boxes(page, language, size: size),
                                                                 pixelsPerPoint: 2)
                    let url = folder.appendingPathComponent("\(page.rawValue)-\(language)-\(name).png")
                    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
                    CGImageDestinationAddImage(destination, image, nil)
                    #expect(CGImageDestinationFinalize(destination))
                }
            }
        }
    }
}
