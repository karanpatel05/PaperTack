import CoreGraphics
import Testing
@testable import PaperTackCore

/// The designed pages of the ready-made documents: everything stays on the
/// page, on A4 and on US Letter; no label sits on another; and the papers
/// that were there before draw exactly as they did.
@Suite struct DocumentPageLayoutTests {
    static let a4 = CGSize(width: 595.28, height: 841.89)
    static let letter = CGSize(width: 612, height: 792)
    static let documentPages = PageTemplate.allCases.filter(\.isDocumentPage)
    static let papers = PageTemplate.allCases.filter { !$0.isDocumentPage }

    /// Every document page on both sizes a notebook page could have.
    static let cases: [(PageTemplate, CGSize)] = documentPages.flatMap { page in [a4, letter].map { (page, $0) } }

    @Test(arguments: cases)
    func everythingStaysOnThePageWithAMargin(_ template: PageTemplate, _ size: CGSize) {
        let layout = PageTemplateLayout.layout(for: template, size: size)
        // A printer's unprintable edge is about a quarter inch; these keep half.
        let safe = CGRect(origin: .zero, size: size).insetBy(dx: 35.99, dy: 35.99)
        #expect(!layout.shapes.isEmpty && !layout.headings.isEmpty, "\(template) draws nothing")
        for shape in layout.shapes {
            #expect(safe.contains(shape.rect), "\(template): a shape leaves the page, \(shape.rect)")
            #expect(shape.rect.width > 0 && shape.rect.height > 0, "\(template): an empty shape, \(shape.rect)")
        }
        for segment in layout.segments {
            #expect(safe.contains(segment.from) && safe.contains(segment.to), "\(template): \(segment)")
            // A rule runs along, a table's divider runs down; neither is slanted.
            let along = segment.from.y == segment.to.y && segment.to.x > segment.from.x
            let down = segment.from.x == segment.to.x && segment.to.y > segment.from.y
            #expect(along || down, "\(template): \(segment)")
        }
        #expect(layout.dots.allSatisfy { safe.contains($0) }, "\(template): a dot leaves the page")
        #expect(layout.boxes.allSatisfy { safe.contains($0) }, "\(template): a box leaves the page")
        for heading in layout.headings {
            #expect(safe.contains(heading.frame), "\(template): \(heading.role) leaves the page, \(heading.frame)")
        }
    }

    /// A text box clips what does not fit and overlapping boxes are hard to
    /// pick apart, so no label's frame touches another's.
    @Test(arguments: cases)
    func noLabelSitsOnAnother(_ template: PageTemplate, _ size: CGSize) {
        let headings = PageTemplateLayout.layout(for: template, size: size).headings
        for (index, a) in headings.enumerated() {
            for b in headings[(index + 1)...] {
                #expect(!a.frame.intersects(b.frame), "\(template): \(a.role) overlaps \(b.role)")
            }
        }
    }

    /// Cards are set side by side or one inside another, never half across.
    @Test(arguments: cases)
    func cardsNeverHalfOverlap(_ template: PageTemplate, _ size: CGSize) {
        let cards = PageTemplateLayout.layout(for: template, size: size).shapes.map(\.rect)
        for (index, a) in cards.enumerated() {
            for b in cards[(index + 1)...] where a.intersects(b) {
                #expect(a.contains(b) || b.contains(a), "\(template): \(a) and \(b) half overlap")
            }
        }
    }

    /// Every rule and tick box is inside a card or on open paper, not across
    /// a card's edge.
    @Test(arguments: cases)
    func rulesDoNotCrossACardsEdge(_ template: PageTemplate, _ size: CGSize) {
        let layout = PageTemplateLayout.layout(for: template, size: size)
        let cards = layout.shapes.filter { $0.stroke != nil && $0.rect.width > 40 }.map(\.rect)
        for segment in layout.segments {
            for card in cards where card.contains(segment.from) != card.contains(segment.to) {
                Issue.record("\(template): \(segment) crosses the edge of \(card)")
            }
        }
    }

    /// One gradient a page, as the design asks: a header band or a short bar.
    @Test(arguments: documentPages)
    func aPageHasOneGradient(_ template: PageTemplate) {
        let gradients = PageTemplateLayout.layout(for: template, size: Self.a4).shapes.filter {
            if case .gradient = $0.fill { true } else { false }
        }
        #expect(gradients.count == 1, "\(template) has \(gradients.count) gradients")
    }

    /// Light and print-safe: every fill is opaque and pale, and what is read
    /// (titles, labels) is dark enough on white in greyscale.
    @Test(arguments: documentPages)
    func fillsArePaleAndWordsAreDark(_ template: PageTemplate) {
        func luminance(_ color: RGBAColor) -> Double { 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue }
        let layout = PageTemplateLayout.layout(for: template, size: Self.a4)
        for shape in layout.shapes {
            // A small mark (a bar, a ring, a bullet) may be a colour; a surface may not.
            let small = shape.rect.width * shape.rect.height < 400
            switch shape.fill {
            case .solid(let color):
                #expect(color.alpha == 1)
                #expect(small || luminance(color) > 0.85, "\(template): a dark surface, \(shape.rect)")
            case .gradient(let from, let to):
                #expect(from.alpha == 1 && to.alpha == 1)
                #expect(small || (luminance(from) > 0.8 && luminance(to) > 0.8), "\(template): a dark gradient")
            case nil: break
            }
        }
        for heading in layout.headings {
            if let color = heading.color {
                #expect(luminance(color) < 0.45, "\(template): \(heading.role) is too pale to read")
            } else {
                Issue.record("\(template): \(heading.role) has no colour of its own")
            }
        }
        #expect(layout.ruleColor != nil)
    }

    @Test(arguments: documentPages)
    func aPageTooSmallToLayOutGetsNothing(_ template: PageTemplate) {
        #expect(PageTemplateLayout.layout(for: template, size: CGSize(width: 300, height: 400)).isEmpty)
        #expect(PageTemplateLayout.layout(for: template, size: CGSize(width: 60, height: 60)).isEmpty)
    }

    // MARK: - What the pages are made of

    @Test func aMeetingHasItsFactsAgendaNotesAndFiveActionItems() {
        let layout = PageTemplateLayout.layout(for: .docMeetingNotes, size: Self.a4)
        #expect(layout.headings.map(\.role) == [.date, .label(.meetingNotes), .label(.topic), .label(.time),
                                                .label(.location), .attendees, .label(.agenda), .label(.decisions),
                                                .notes, .actionItems, .owner, .due])
        #expect(layout.boxes.count == 5, "a box to tick for each action item")
        #expect(!layout.dots.isEmpty, "the notes are a field of dots")
    }

    /// The sums are three boxes to write in. Nothing on the page is a number.
    @Test func anInvoicesTotalsAreBoxesToFillIn() throws {
        let layout = PageTemplateLayout.layout(for: .docInvoice, size: Self.a4)
        let palette = try #require(PageTemplateLayout.palette(for: .docInvoice))
        let roles = layout.headings.map(\.role)
        for label in [PageTemplateLayout.Label.subtotal, .tax, .total] {
            let heading = try #require(layout.headings.first { $0.role == .label(label) })
            let box = try #require(layout.shapes.first { $0.rect.contains(heading.frame) && $0.rect.height < 40 },
                                   "\(label) has no box")
            #expect(box.rect.maxX - heading.frame.maxX > 60, "\(label): no room to write the amount")
            if label == .total { #expect(box.fill == .solid(palette.band), "the total's box is the tinted one") }
        }
        #expect(roles.contains(.label(.invoiceNumber)) && roles.contains(.label(.billTo)) && roles.contains(.label(.amount)))
    }

    @Test func aChecklistHasThreePrioritiesAndTwoColumnsToTick() {
        let layout = PageTemplateLayout.layout(for: .docChecklist, size: Self.a4)
        let large = layout.boxes.filter { $0.width == 13 }, small = layout.boxes.filter { $0.width == 11 }
        #expect(large.count == 3)
        #expect(Set(small.map(\.minX)).count == 2 && small.count >= 20, "\(small.count) boxes")
    }

    @Test func aReportsCoverLeadsWithItsTitle() throws {
        let headings = PageTemplateLayout.layout(for: .docReportCover, size: Self.a4).headings
        let title = try #require(headings.first { $0.role == .label(.reportTitle) })
        #expect(headings.allSatisfy { $0.fontSize <= title.fontSize })
        #expect(title.isBold && title.fontSize >= 28)
    }

    // MARK: - The templates

    @Test func everyDocumentPageBelongsToExactlyOneTemplate() {
        let used = DocumentTemplate.allCases.flatMap(\.pages)
        #expect(Set(used) == Set(Self.documentPages))
        #expect(used.count == Set(used).count, "a page is in two templates")
        #expect(DocumentTemplate.allCases.allSatisfy { !$0.pages.isEmpty })
    }

    @Test func theGalleryOffersOnlyCategoriesThatHaveATemplate() {
        #expect(DocumentTemplate.templates(in: nil) == DocumentTemplate.allCases)
        for category in DocumentTemplate.categories {
            #expect(!DocumentTemplate.templates(in: category).isEmpty)
        }
        #expect(DocumentTemplate.templates(in: .business) == [.meetingNotes, .projectPlan, .invoice, .report])
        #expect(DocumentTemplate.templates(in: .personal) == [.checklist, .letter, .weeklyPlanner, .monthlyBudget])
        #expect(DocumentTemplate.templates(in: .academic) == [.classNotes, .studyPlanner, .assignmentTracker])
        #expect(DocumentTemplate.templates(in: .legal) == [.agreement])
        #expect(DocumentTemplate.categories == DocumentTemplate.Category.allCases, "every category has a template now")
        #expect(DocumentTemplate.allCases.count == 12)
        #expect(DocumentTemplate.report.pages == [.docReportCover, .docReportBody])
    }

    /// The days of a week are written from the reader's calendar, in order.
    @Test func aWeeklyPlannerAndAStudyPlannerHaveTheSevenDaysInOrder() {
        for page in [PageTemplate.docWeeklyPlanner, .docStudyPlanner] {
            let layout = PageTemplateLayout.layout(for: page, size: Self.a4)
            let days = layout.headings.compactMap { heading -> Int? in
                if case .day(let position) = heading.role { position } else { nil }
            }
            #expect(days == Array(0..<7), "\(page): \(days)")
            let frames = layout.headings.filter { if case .day = $0.role { true } else { false } }.map(\.frame)
            #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.maxY < $1.minY }, "\(page): the days run down the page")
        }
        // A study day has a box to tick on its row.
        let study = PageTemplateLayout.layout(for: .docStudyPlanner, size: Self.a4)
        #expect(study.boxes.count == 7)
    }

    /// The sums of a budget are boxes to write in, like an invoice's: the
    /// page has two tables and three boxes, and nothing on it is a number.
    @Test func aBudgetsSumsAreBoxesToFillIn() throws {
        let layout = PageTemplateLayout.layout(for: .docMonthlyBudget, size: Self.a4)
        let palette = try #require(PageTemplateLayout.palette(for: .docMonthlyBudget))
        for label in [PageTemplateLayout.Label.totalIncome, .totalExpenses, .balance] {
            let heading = try #require(layout.headings.first { $0.role == .label(label) })
            let box = try #require(layout.shapes.first { $0.rect.contains(heading.frame) && $0.rect.height < 70 },
                                   "\(label) has no box")
            #expect(box.rect.maxY - heading.frame.maxY > 24, "\(label): no room to write the sum")
            if label == .balance { #expect(box.fill == .solid(palette.band), "the balance's box is the tinted one") }
        }
        let headers = layout.headings.map(\.role)
        #expect(headers.filter { $0 == .label(.planned) }.count == 2 && headers.filter { $0 == .label(.actual) }.count == 2)
    }

    /// An agreement is a frame: headings for the parties, the terms and the
    /// signatures, and nothing else. No label of it is wording.
    @Test func anAgreementHasItsHeadingsAndNothingElse() {
        let roles = PageTemplateLayout.layout(for: .docAgreement, size: Self.a4).headings.map(\.role)
        #expect(roles == [.label(.agreement), .date, .label(.parties), .label(.firstParty), .label(.secondParty),
                          .label(.terms), .label(.signatures),
                          .label(.signature), .label(.printedName), .date,
                          .label(.signature), .label(.printedName), .date])
    }

    /// The paper pickers show papers. The document pages are a group of
    /// their own, which only the Add Page sheet lists.
    @Test func documentPagesAreAGroupOfTheirOwn() {
        #expect(PageTemplate.pickerOrder == PageTemplate.Group.papers.flatMap(PageTemplate.papers(in:)))
        #expect(PageTemplate.pickerOrder.allSatisfy { !$0.isDocumentPage })
        #expect(PageTemplate.papers(in: .document) == Self.documentPages)
        #expect(PageTemplate.Group.allCases == PageTemplate.Group.papers + [.document])
    }

    // MARK: - The papers are as they were

    /// Each paper's geometry on A4, as a number: every coordinate to a
    /// hundredth of a point, in order. Taken on 2026-12-08, when the
    /// document pages were added beside the papers: no paper's case in
    /// `layout(for:size:)` differs from `4ff9039`. A paper whose number
    /// changes draws differently in every notebook that has it, and in
    /// their exports and redactions.
    static let paperGeometry: [PageTemplate: UInt64] = [
        .blank: 5_289_294_098_571_515_515, .lined: 11_724_397_797_463_679_091, .grid: 10_310_818_092_292_094_878,
        .dotted: 5_556_624_351_307_960_083, .cornell: 276_238_298_065_689_691, .checklist: 11_233_406_794_760_529_267,
        .meeting: 12_842_189_225_008_646_756, .planner: 6_036_170_797_841_190_971, .form: 15_296_564_915_704_162_779,
        .margin: 2_850_953_897_199_141_892, .dashedGrid: 11_616_408_672_283_052_710, .engineering: 15_377_066_896_442_466_158,
        .isometric: 11_309_358_417_779_351_163, .music: 7_850_664_321_508_718_227, .daily: 6_725_275_772_732_844_183,
        .monthly: 12_600_321_873_867_785_254, .projectPlan: 12_803_029_816_887_314_351, .storyboard: 18_064_566_269_073_320_823,
    ]

    static func geometry(of layout: PageTemplateLayout) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        func mix(_ value: CGFloat) {
            hash = (hash ^ UInt64(bitPattern: Int64((Double(value) * 100).rounded()))) &* 1_099_511_628_211
        }
        func mix(_ rect: CGRect) { mix(rect.minX); mix(rect.minY); mix(rect.width); mix(rect.height) }
        func mix(_ segment: PageTemplateLayout.Segment) { mix(segment.from.x); mix(segment.from.y); mix(segment.to.x); mix(segment.to.y) }
        layout.segments.forEach(mix)
        mix(-1)
        for dot in layout.dots { mix(dot.x); mix(dot.y) }
        mix(-2)
        layout.boxes.forEach(mix)
        mix(-3)
        layout.accentSegments.forEach(mix)
        mix(-4)
        layout.fills.forEach(mix)
        mix(-5)
        for heading in layout.headings { mix(heading.frame); mix(heading.fontSize); mix(heading.isBold ? 1 : 0) }
        mix(-6)
        mix(layout.cornerRadius)
        for dash in layout.dash ?? [] { mix(dash) }
        return hash
    }

    @Test(arguments: papers)
    func aPaperDrawsExactlyAsItDid(_ paper: PageTemplate) throws {
        let layout = PageTemplateLayout.layout(for: paper, size: Self.a4)
        let expected = try #require(Self.paperGeometry[paper], "\(paper) has no recorded geometry")
        #expect(Self.geometry(of: layout) == expected, "\(paper): \(Self.geometry(of: layout))")
        // None of what the document pages brought.
        #expect(layout.shapes.isEmpty && layout.ruleColor == nil)
        #expect(layout.headings.allSatisfy { $0.color == nil && $0.alignment == .leading })
    }
}
