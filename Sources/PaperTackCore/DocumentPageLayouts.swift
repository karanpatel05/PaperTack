import CoreGraphics
import Foundation

/// The designed pages of the ready-made documents (`DocumentTemplate`): an
/// invoice, a report's cover, a letter. Each is a paper like any other, so
/// what is printed on it (cards, bands, rules, boxes to tick) is drawn by
/// the renderer from this layout and cannot be erased or dragged away, and
/// each of its words is an ordinary text box written in the reader's
/// language when the page is made (`Heading`).
///
/// The look: rounded cards set out like a bento box, soft tinted bands, one
/// gradient in the header, dots where there is room to think. Light and
/// opaque throughout, because a page is printed and photocopied: nothing
/// here depends on colour to be read.
///
/// Every position comes from the page's size, so a page lays out on A4 and
/// on US Letter. Nothing is calculated for the reader: an invoice's totals
/// are boxes to write in.
extension PageTemplateLayout {
    /// The titles, labels and placeholders of the document pages, beyond the
    /// headings the papers already have (`HeadingRole.date`, `.notes`, …).
    /// The raw value ends the localization key, `template.label.<rawValue>`.
    public enum Label: String, CaseIterable, Sendable {
        // Meeting notes.
        case meetingNotes, topic, time, location, agenda, decisions
        // Project plan.
        case projectPlan, start, end, goal, milestones, risks
        // Invoice.
        case invoice, invoiceNumber, dueDate, from, billTo, itemDescription, quantity, rate, amount
        case subtotal, tax, total
        // Report.
        case report, reportTitle, subtitle, preparedBy, preparedFor, summary, sectionTitle, keyPoints
        // Checklist.
        case checklist, toDo
        // Letter.
        case yourName, address, contact, recipientName, recipientAddress, subject, greeting, closing
        // Weekly planner.
        case weeklyPlanner
        // Monthly budget.
        case monthlyBudget, totalIncome, totalExpenses, balance, income, expenses, planned, actual, savingsGoal
        // Class notes.
        case classNotes, course, keyTerms, questions
        // Study planner.
        case studyPlanner, weeklyGoals, dayHeading, studySubject, exams
        // Assignment tracker.
        case assignmentTracker, term, assignment, grade
        // Agreement: its headings only. The page carries no legal wording.
        case agreement, parties, firstParty, secondParty, terms, signatures, signature, printedName
    }

    /// A document page's colours. One hue a page; the ink, the labels and
    /// the lines are the same on all of them.
    public struct Palette: Equatable, Sendable {
        /// Deep enough to read as small text and to draw a ring with.
        public var accent: RGBAColor
        /// A tinted card.
        public var tint: RGBAColor
        /// A table's header, the total's box: a step stronger than `tint`.
        public var band: RGBAColor
        /// The header's gradient, leading to trailing.
        public var gradientStart: RGBAColor
        public var gradientEnd: RGBAColor
        /// A short bar's gradient, where a page has no header band: stronger,
        /// because the bar is six points tall.
        public var barStart: RGBAColor
        public var barEnd: RGBAColor

        /// Titles and the words a reader replaces with their own.
        public static let ink = hex(0x1B2233)
        /// Labels: slate, about 6:1 on white.
        public static let label = hex(0x5B6475)
        /// A card's edge.
        public static let hairline = hex(0xD9DDE6)
        /// Rules to write on, dots and tick boxes.
        public static let rule = hex(0xC2C8D6)
        static let white = RGBAColor(red: 1, green: 1, blue: 1)

        static func hex(_ value: UInt32) -> RGBAColor {
            RGBAColor(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
                      blue: Double(value & 255) / 255)
        }

        static let indigo = Palette(accent: hex(0x4F46C8), tint: hex(0xF6F5FF), band: hex(0xE7E5FF),
                                    gradientStart: hex(0xE2E0FF), gradientEnd: hex(0xF2E6FF),
                                    barStart: hex(0x8B83F0), barEnd: hex(0xC58BF0))
        static let teal = Palette(accent: hex(0x0F766E), tint: hex(0xF1FAF8), band: hex(0xD8F1EC),
                                  gradientStart: hex(0xD3F2EA), gradientEnd: hex(0xDCEBFB),
                                  barStart: hex(0x4CC2B1), barEnd: hex(0x74A9E8))
        static let blue = Palette(accent: hex(0x1D4ED8), tint: hex(0xF3F7FF), band: hex(0xDFE9FF),
                                  gradientStart: hex(0xDAE6FF), gradientEnd: hex(0xE8E3FF),
                                  barStart: hex(0x6E9BF5), barEnd: hex(0x9D8DF2))
        static let violet = Palette(accent: hex(0x6D3FD1), tint: hex(0xF8F5FF), band: hex(0xECE5FF),
                                    gradientStart: hex(0xE4DCFF), gradientEnd: hex(0xFFE2EC),
                                    barStart: hex(0x9B7BF4), barEnd: hex(0xF08BB4))
        static let green = Palette(accent: hex(0x15803D), tint: hex(0xF2FAF4), band: hex(0xDBF2E1),
                                   gradientStart: hex(0xD6F3DE), gradientEnd: hex(0xEAF5D3),
                                   barStart: hex(0x5CC98A), barEnd: hex(0xB5D667))
        static let amber = Palette(accent: hex(0xB45309), tint: hex(0xFFF8EE), band: hex(0xFDEBCF),
                                   gradientStart: hex(0xFDE6C4), gradientEnd: hex(0xFBDDE0),
                                   barStart: hex(0xF2A94B), barEnd: hex(0xEE8694))
        static let rose = Palette(accent: hex(0xBE185D), tint: hex(0xFFF5F8), band: hex(0xFCE1EA),
                                  gradientStart: hex(0xFDDCE8), gradientEnd: hex(0xEDE1FF),
                                  barStart: hex(0xF07AA5), barEnd: hex(0xB493F2))
        static let sky = Palette(accent: hex(0x0369A1), tint: hex(0xF1F9FE), band: hex(0xDCEFFB),
                                 gradientStart: hex(0xD5ECFB), gradientEnd: hex(0xDDE3FF),
                                 barStart: hex(0x5BB4E8), barEnd: hex(0x8C9CF0))
        static let coral = Palette(accent: hex(0xC2410C), tint: hex(0xFFF6F1), band: hex(0xFDE3D6),
                                   gradientStart: hex(0xFDDCCB), gradientEnd: hex(0xFBDDE6),
                                   barStart: hex(0xF28B5B), barEnd: hex(0xEE86A6))
        /// An agreement is sober: slate, with hardly a tint.
        static let slate = Palette(accent: hex(0x334155), tint: hex(0xF6F7F9), band: hex(0xE6E9EF),
                                   gradientStart: hex(0xE3E7EE), gradientEnd: hex(0xECE8F5),
                                   barStart: hex(0x64748B), barEnd: hex(0x9AA5B8))
    }

    /// The colours of a document page; nil for a paper, which has none.
    public static func palette(for template: PageTemplate) -> Palette? {
        switch template {
        case .docMeetingNotes: .indigo
        case .docProjectPlan: .teal
        case .docInvoice: .blue
        case .docReportCover, .docReportBody: .violet
        case .docChecklist: .green
        case .docLetter: .amber
        case .docWeeklyPlanner: .rose
        case .docMonthlyBudget: .amber
        case .docClassNotes: .sky
        case .docStudyPlanner: .coral
        case .docAssignmentTracker: .indigo
        case .docAgreement: .slate
        default: nil
        }
    }

    /// The smallest page a document page is laid out on. A smaller one gets
    /// nothing rather than cards on top of each other.
    static let smallestDocumentPage = CGSize(width: 400, height: 560)

    static func documentPage(_ template: PageTemplate, size: CGSize) -> PageTemplateLayout {
        guard let colors = palette(for: template),
              size.width >= smallestDocumentPage.width, size.height >= smallestDocumentPage.height else {
            return PageTemplateLayout()
        }
        var sheet = Sheet(size: size, colors: colors)
        switch template {
        case .docMeetingNotes: sheet.meetingNotes()
        case .docProjectPlan: sheet.projectPlan()
        case .docInvoice: sheet.invoice()
        case .docReportCover: sheet.reportCover()
        case .docReportBody: sheet.reportBody()
        case .docChecklist: sheet.checklist()
        case .docLetter: sheet.letter()
        case .docWeeklyPlanner: sheet.weeklyPlanner()
        case .docMonthlyBudget: sheet.monthlyBudget()
        case .docClassNotes: sheet.classNotes()
        case .docStudyPlanner: sheet.studyPlanner()
        case .docAssignmentTracker: sheet.assignmentTracker()
        case .docAgreement: sheet.agreement()
        default: break
        }
        return sheet.layout
    }
}

/// A document page being laid out: the page's edges, its colours, and the
/// few pieces every page is built from.
private struct Sheet {
    typealias Palette = PageTemplateLayout.Palette
    typealias Role = PageTemplateLayout.HeadingRole

    var layout = PageTemplateLayout()
    let w: CGFloat
    let h: CGFloat
    let colors: Palette
    let left = PageTemplateLayout.margin
    /// Between two cards.
    let gap: CGFloat = 10
    /// The page's top and bottom margin.
    let edge: CGFloat = 36

    var right: CGFloat { w - left }
    var width: CGFloat { w - 2 * left }
    var bottom: CGFloat { h - edge }

    init(size: CGSize, colors: Palette) {
        w = size.width
        h = size.height
        self.colors = colors
        layout.ruleColor = Palette.rule
        // Tick boxes with a soft corner.
        layout.cornerRadius = 3
    }

    // MARK: Pieces

    mutating func shape(_ rect: CGRect, radius: CGFloat, fill: PageTemplateLayout.Fill?, stroke: RGBAColor? = nil,
                        lineWidth: CGFloat = 0.75) {
        layout.shapes.append(.init(rect, cornerRadius: radius, fill: fill, stroke: stroke, lineWidth: lineWidth))
    }

    /// A card: white or tinted, with a hairline so it still reads where a
    /// printer drops the tint.
    mutating func card(_ rect: CGRect, tinted: Bool = false, radius: CGFloat = 12) {
        shape(rect, radius: radius, fill: .solid(tinted ? colors.tint : Palette.white), stroke: Palette.hairline)
    }

    /// The page's one gradient.
    mutating func gradient(_ rect: CGRect, radius: CGFloat, bar: Bool = false) {
        shape(rect, radius: radius, fill: bar ? .gradient(colors.barStart, colors.barEnd)
                                              : .gradient(colors.gradientStart, colors.gradientEnd))
    }

    /// One line of words. The frame is a line tall, as a text box clips
    /// what does not fit.
    mutating func text(_ role: Role, x: CGFloat, y: CGFloat, width: CGFloat, size: Double = 8.5, bold: Bool = true,
                       color: RGBAColor = Palette.label, alignment: TextBox.Alignment = .leading) {
        let height = CGFloat((size * 1.45).rounded(.up) + 1)
        layout.headings.append(.init(role: role, frame: CGRect(x: x, y: y, width: width, height: height),
                                     fontSize: size, isBold: bold, color: color, alignment: alignment))
    }

    /// A card with its label at the top left. Returns the room under the
    /// label, inside the card's padding.
    @discardableResult
    mutating func labelled(_ role: Role, _ rect: CGRect, tinted: Bool = false) -> CGRect {
        card(rect, tinted: tinted)
        text(role, x: rect.minX + 12, y: rect.minY + 10, width: rect.width - 24)
        return CGRect(x: rect.minX + 12, y: rect.minY + 28, width: rect.width - 24, height: rect.height - 38)
    }

    mutating func rule(_ y: CGFloat, _ x0: CGFloat, _ x1: CGFloat) {
        layout.segments.append(.init(CGPoint(x: x0, y: y), CGPoint(x: x1, y: y)))
    }

    /// Rules to write on, `spacing` apart, the first one a line down.
    mutating func rules(in area: CGRect, every spacing: CGFloat) {
        var y = area.minY + spacing
        while y <= area.maxY + 0.01 {
            rule(y, area.minX, area.maxX)
            y += spacing
        }
    }

    /// A field of dots, centred in `area`.
    mutating func dots(in area: CGRect, every spacing: CGFloat = 12) {
        guard area.width >= spacing, area.height >= spacing else { return }
        let columns = Int(area.width / spacing), rows = Int(area.height / spacing)
        let x0 = area.minX + (area.width - CGFloat(columns) * spacing) / 2 + spacing / 2
        let y0 = area.minY + (area.height - CGFloat(rows) * spacing) / 2 + spacing / 2
        for row in 0..<rows {
            for column in 0..<columns {
                layout.dots.append(CGPoint(x: x0 + CGFloat(column) * spacing, y: y0 + CGFloat(row) * spacing))
            }
        }
    }

    /// Rows of a box to tick and a rule to write on.
    mutating func checkRows(in area: CGRect, every spacing: CGFloat, box side: CGFloat = 11) {
        var y = area.minY + spacing
        while y <= area.maxY + 0.01 {
            layout.boxes.append(CGRect(x: area.minX, y: y - side - 2, width: side, height: side))
            rule(y, area.minX + side + 9, area.maxX)
            y += spacing
        }
    }

    /// Rows of a small ring in the page's colour and a rule: points in an
    /// order, without numbering them for the reader.
    mutating func ringRows(in area: CGRect, every spacing: CGFloat, filled: Bool = false) {
        var y = area.minY + spacing
        while y <= area.maxY + 0.01 {
            let ring = CGRect(x: area.minX, y: y - 11, width: 8, height: 8)
            shape(ring, radius: 4, fill: filled ? .solid(colors.accent) : nil, stroke: filled ? nil : colors.accent,
                  lineWidth: 1)
            rule(y, area.minX + 16, area.maxX)
            y += spacing
        }
    }

    /// `rect` cut into columns in the ratio of `parts`, a gap between each.
    func columns(_ rect: CGRect, _ parts: [CGFloat], gap spacing: CGFloat? = nil) -> [CGRect] {
        let spacing = spacing ?? gap
        let room = rect.width - spacing * CGFloat(parts.count - 1), whole = parts.reduce(0, +)
        var x = rect.minX
        return parts.enumerated().map { index, part in
            // The last column ends on the edge, whatever the rounding left.
            let width = index == parts.count - 1 ? rect.maxX - x : (room * part / whole).rounded()
            defer { x += width + spacing }
            return CGRect(x: x, y: rect.minY, width: width, height: rect.height)
        }
    }

    /// The header: a band of the page's gradient with the document's title
    /// in it, and white pills at its trailing end for a date or two. `pills`
    /// run from the trailing edge inwards.
    mutating func header(_ title: PageTemplateLayout.Label, pills: [Role] = []) -> CGRect {
        let band = CGRect(x: left, y: edge, width: width, height: 76)
        gradient(band, radius: 16)
        let pillWidth: CGFloat = 104
        for (index, role) in pills.enumerated() {
            let pill = CGRect(x: band.maxX - 14 - pillWidth - CGFloat(index) * (pillWidth + 8), y: band.minY + 14,
                              width: pillWidth, height: band.height - 28)
            shape(pill, radius: 10, fill: .solid(Palette.white))
            text(role, x: pill.minX + 10, y: pill.minY + 7, width: pill.width - 20, size: 8)
        }
        let taken = pills.isEmpty ? 0 : 14 + CGFloat(pills.count) * (pillWidth + 8)
        text(.label(title), x: band.minX + 20, y: band.midY - 16, width: band.width - 32 - taken, size: 22,
             color: Palette.ink)
        return band
    }

    /// A column of a table: its heading, and its width (nil takes what the
    /// others leave).
    struct Column {
        var role: Role
        var width: CGFloat?
        var alignment: TextBox.Alignment = .leading
        /// A box to tick in every row, under the heading.
        var ticks = false
    }

    /// A table in a card: a tinted strip of headings, then rules to its foot.
    /// Returns where each row's rule is, top to bottom, and where the first
    /// column's words start.
    @discardableResult
    mutating func table(_ rect: CGRect, _ columns: [Column], rowHeight: CGFloat) -> (rows: [CGFloat], leading: CGFloat) {
        card(rect)
        let strip = CGRect(x: rect.minX + 6, y: rect.minY + 6, width: rect.width - 12, height: 24)
        shape(strip, radius: 7, fill: .solid(colors.band))
        let inner = strip.insetBy(dx: 8, dy: 0)
        let fixed = columns.compactMap(\.width).reduce(0, +)
        let flexible = max(0, inner.width - fixed) / CGFloat(max(1, columns.filter { $0.width == nil }.count))
        var x = inner.minX
        var ticks: [CGFloat] = [], dividers: [CGFloat] = []
        for (index, column) in columns.enumerated() {
            let width = column.width ?? flexible
            text(column.role, x: x, y: strip.minY + 6, width: width - 8, size: 8, alignment: column.alignment)
            if column.ticks { ticks.append(x) }
            if index > 0 { dividers.append(x - 8) }
            x += width
        }
        var y = strip.maxY + rowHeight, last = strip.maxY
        var rows: [CGFloat] = []
        while y <= rect.maxY - 8 {
            rule(y, inner.minX, inner.maxX)
            for tick in ticks { layout.boxes.append(CGRect(x: tick, y: y - rowHeight / 2 - 5.5, width: 11, height: 11)) }
            rows.append(y)
            last = y
            y += rowHeight
        }
        // A line down between the columns, so an amount is written under "Amount".
        for divider in dividers where last > strip.maxY {
            layout.segments.append(.init(CGPoint(x: divider, y: strip.maxY + 6), CGPoint(x: divider, y: last)))
        }
        return (rows, inner.minX)
    }

    // MARK: Pages

    /// A meeting: when and where, who, what was to be covered and what was
    /// decided, room for notes, and who does what by when.
    mutating func meetingNotes() {
        let band = header(.meetingNotes, pills: [.date])
        var y = band.maxY + gap
        let facts = columns(CGRect(x: left, y: y, width: width, height: 56), [2, 1, 1])
        labelled(.label(.topic), facts[0])
        labelled(.label(.time), facts[1])
        labelled(.label(.location), facts[2])
        y += 56 + gap
        labelled(.attendees, CGRect(x: left, y: y, width: width, height: 56), tinted: true)
        y += 56 + gap

        // The action items keep their five rows at the foot; the agenda,
        // the decisions and the notes share what is left.
        let actionsHeight: CGFloat = 32 + 5 * 24 + 6
        let actions = CGRect(x: left, y: bottom - actionsHeight, width: width, height: actionsHeight)
        let upper = ((actions.minY - 2 * gap - y) * 0.44).rounded()
        let pair = columns(CGRect(x: left, y: y, width: width, height: upper), [3, 2])
        ringRows(in: labelled(.label(.agenda), pair[0]), every: 24)
        rules(in: labelled(.label(.decisions), pair[1]), every: 24)
        y += upper + gap
        dots(in: labelled(.notes, CGRect(x: left, y: y, width: width, height: actions.minY - gap - y)))

        card(actions, tinted: true)
        let due = actions.maxX - 12 - 72, owner = due - 12 - 100
        text(.actionItems, x: actions.minX + 12, y: actions.minY + 10, width: owner - actions.minX - 24)
        text(.owner, x: owner, y: actions.minY + 10, width: 100, size: 8)
        text(.due, x: due, y: actions.minY + 10, width: 72, size: 8)
        for row in 1...5 {
            let line = actions.minY + 32 + CGFloat(row) * 24 - 6
            layout.boxes.append(CGRect(x: actions.minX + 12, y: line - 13, width: 11, height: 11))
            rule(line, actions.minX + 32, owner - 12)
            rule(line, owner, due - 12)
            rule(line, due, actions.maxX - 12)
        }
    }

    /// A project on a page: what it is for, who owns it, four milestones,
    /// the tasks, and what could go wrong.
    mutating func projectPlan() {
        let band = header(.projectPlan, pills: [.label(.end), .label(.start)])
        var y = band.maxY + gap
        let top = columns(CGRect(x: left, y: y, width: width, height: 70), [5, 3])
        labelled(.label(.goal), top[0], tinted: true)
        labelled(.owner, top[1])
        y += 70 + gap + 6
        text(.label(.milestones), x: left + 2, y: y, width: width - 4, size: 10, color: Palette.ink)
        y += 22
        for stone in columns(CGRect(x: left, y: y, width: width, height: 64), [1, 1, 1, 1]) {
            card(stone)
            shape(CGRect(x: stone.minX + 12, y: stone.minY + 12, width: 8, height: 8), radius: 4, fill: nil,
                  stroke: colors.accent, lineWidth: 1)
            rule(stone.maxY - 14, stone.minX + 12, stone.maxX - 12)
        }
        y += 64 + gap

        let foot = columns(CGRect(x: left, y: bottom - 104, width: width, height: 104), [1, 1])
        table(CGRect(x: left, y: y, width: width, height: foot[0].minY - gap - y), [
            Column(role: .task), Column(role: .owner, width: 104), Column(role: .due, width: 80),
            Column(role: .done, width: 52, ticks: true),
        ], rowHeight: 26)
        rules(in: labelled(.label(.risks), foot[0]), every: 22)
        dots(in: labelled(.notes, foot[1], tinted: true))
    }

    /// An invoice to fill in: its number and dates, who it is from and to,
    /// the lines, and three boxes for the sums, which the reader works out.
    mutating func invoice() {
        let band = CGRect(x: left, y: edge, width: width, height: 104)
        gradient(band, radius: 16)
        let facts = CGRect(x: band.maxX - 12 - 208, y: band.minY + 12, width: 208, height: band.height - 24)
        shape(facts, radius: 10, fill: .solid(Palette.white))
        for (index, role) in [Role.label(.invoiceNumber), .date, .label(.dueDate)].enumerated() {
            let top = facts.minY + 10 + CGFloat(index) * 22
            text(role, x: facts.minX + 12, y: top, width: 92, size: 8)
            rule(top + 13, facts.minX + 108, facts.maxX - 12)
        }
        text(.label(.invoice), x: band.minX + 20, y: band.midY - 21, width: facts.minX - band.minX - 32, size: 28,
             color: Palette.ink)
        var y = band.maxY + gap
        let parties = columns(CGRect(x: left, y: y, width: width, height: 104), [1, 1])
        rules(in: labelled(.label(.from), parties[0]), every: 22)
        rules(in: labelled(.label(.billTo), parties[1]), every: 22)
        y += 104 + gap

        let foot = columns(CGRect(x: left, y: bottom - 112, width: width, height: 112), [3, 2])
        table(CGRect(x: left, y: y, width: width, height: foot[0].minY - gap - y), [
            Column(role: .label(.itemDescription)), Column(role: .label(.quantity), width: 64),
            Column(role: .label(.rate), width: 88), Column(role: .label(.amount), width: 96),
        ], rowHeight: 26)
        labelled(.notes, foot[0])
        for (index, label) in [PageTemplateLayout.Label.subtotal, .tax, .total].enumerated() {
            let row = CGRect(x: foot[1].minX, y: foot[1].minY + CGFloat(index) * 40, width: foot[1].width, height: 32)
            let isTotal = label == .total
            shape(row, radius: 10, fill: .solid(isTotal ? colors.band : Palette.white), stroke: Palette.hairline)
            text(.label(label), x: row.minX + 12, y: row.minY + (isTotal ? 8 : 9), width: row.width * 0.55,
                 size: isTotal ? 10 : 9, color: isTotal ? Palette.ink : Palette.label)
        }
    }

    /// A report's cover: the title on a panel of the page's gradient, who it
    /// is by and for, and a summary.
    mutating func reportCover() {
        let panel = CGRect(x: left, y: edge + 4, width: width, height: (h * 0.44).rounded())
        gradient(panel, radius: 20)
        let chip = CGRect(x: panel.minX + 24, y: panel.minY + 24, width: 96, height: 24)
        shape(chip, radius: 12, fill: .solid(Palette.white))
        text(.label(.report), x: chip.minX + 8, y: chip.minY + 5, width: chip.width - 16, size: 9, color: colors.accent,
             alignment: .center)
        dots(in: CGRect(x: panel.maxX - 24 - 168, y: panel.minY + 24, width: 168, height: 96))
        text(.label(.reportTitle), x: panel.minX + 24, y: panel.maxY - 112, width: panel.width - 48, size: 30,
             color: Palette.ink)
        text(.label(.subtitle), x: panel.minX + 24, y: panel.maxY - 58, width: panel.width - 48, size: 13, bold: false)
        var y = panel.maxY + gap
        let facts = columns(CGRect(x: left, y: y, width: width, height: 72), [1, 1, 1])
        labelled(.label(.preparedBy), facts[0])
        labelled(.label(.preparedFor), facts[1])
        labelled(.date, facts[2])
        y += 72 + gap
        rules(in: labelled(.label(.summary), CGRect(x: left, y: y, width: width, height: bottom - y), tinted: true),
              every: 26)
    }

    /// A page of a report: a section's title, ruled room to write, and a
    /// side column for the points to remember.
    mutating func reportBody() {
        gradient(CGRect(x: left, y: edge + 8, width: 48, height: 6), radius: 3, bar: true)
        text(.label(.sectionTitle), x: left, y: edge + 24, width: width, size: 18, color: Palette.ink)
        rule(edge + 64, left, right)
        let top = edge + 80
        let parts = columns(CGRect(x: left, y: top, width: width, height: bottom - top), [9, 4], gap: 16)
        rules(in: parts[0], every: 26)
        let key = CGRect(x: parts[1].minX, y: top, width: parts[1].width, height: (parts[1].height * 0.4).rounded())
        ringRows(in: labelled(.label(.keyPoints), key, tinted: true), every: 26, filled: true)
        dots(in: labelled(.notes, CGRect(x: key.minX, y: key.maxY + gap, width: key.width,
                                         height: bottom - key.maxY - gap)))
    }

    /// A list to tick off: three things that matter most, then the rest in
    /// two columns.
    mutating func checklist() {
        let band = header(.checklist, pills: [.date])
        var y = band.maxY + gap
        checkRows(in: labelled(.priorities, CGRect(x: left, y: y, width: width, height: 124), tinted: true),
                  every: 28, box: 13)
        y += 124 + gap
        let notes = CGRect(x: left, y: bottom - 104, width: width, height: 104)
        let list = labelled(.label(.toDo), CGRect(x: left, y: y, width: width, height: notes.minY - gap - y))
        for half in columns(list, [1, 1], gap: 24) { checkRows(in: half, every: 28) }
        dots(in: labelled(.notes, notes))
    }

    /// A letter: who it is from, the date, who it is to, a greeting, lines
    /// for the body and a place to sign. Plain, as a letter is.
    mutating func letter() {
        gradient(CGRect(x: left, y: edge + 12, width: 56, height: 6), radius: 3, bar: true)
        let block = (width * 0.6).rounded()
        text(.label(.yourName), x: left, y: edge + 28, width: block, size: 16, color: Palette.ink)
        text(.label(.address), x: left, y: edge + 56, width: block, size: 10, bold: false)
        text(.label(.contact), x: left, y: edge + 72, width: block, size: 10, bold: false)
        text(.date, x: right - 160, y: edge + 32, width: 160, size: 10, bold: false, alignment: .trailing)
        rule(edge + 104, left, right)
        text(.label(.recipientName), x: left, y: edge + 128, width: block, size: 11, color: Palette.ink)
        text(.label(.recipientAddress), x: left, y: edge + 146, width: block, size: 10, bold: false)
        text(.label(.subject), x: left, y: edge + 190, width: width, size: 10)
        text(.label(.greeting), x: left, y: edge + 226, width: width, size: 12, bold: false, color: Palette.ink)
        let closing = bottom - 140
        rules(in: CGRect(x: left, y: edge + 250, width: width, height: closing - 24 - (edge + 250)), every: 26)
        text(.label(.closing), x: left, y: closing, width: block, size: 12, bold: false, color: Palette.ink)
        rule(closing + 66, left, left + 190)
        text(.label(.yourName), x: left, y: closing + 72, width: 190, size: 10, bold: false)
    }

    /// A week on a page: the seven days down one side, in the order of the
    /// reader's week; three priorities, a list and notes down the other.
    mutating func weeklyPlanner() {
        let band = header(.weeklyPlanner, pills: [.weekOf])
        let top = band.maxY + gap
        let sides = columns(CGRect(x: left, y: top, width: width, height: bottom - top), [8, 5])
        let dayGap: CGFloat = 8
        let dayHeight = ((sides[0].height - 6 * dayGap) / 7).rounded(.down)
        for day in 0..<7 {
            // The last day ends on the page's foot, whatever the rounding left.
            let y = top + CGFloat(day) * (dayHeight + dayGap)
            let rect = CGRect(x: sides[0].minX, y: y, width: sides[0].width, height: day == 6 ? bottom - y : dayHeight)
            rules(in: labelled(.day(day), rect), every: 24)
        }
        let side = sides[1]
        let priorities = CGRect(x: side.minX, y: top, width: side.width, height: 124)
        checkRows(in: labelled(.priorities, priorities, tinted: true), every: 28, box: 13)
        let notes = CGRect(x: side.minX, y: bottom - 170, width: side.width, height: 170)
        checkRows(in: labelled(.label(.toDo), CGRect(x: side.minX, y: priorities.maxY + gap, width: side.width,
                                                     height: notes.minY - gap - priorities.maxY - gap)), every: 26)
        dots(in: labelled(.notes, notes))
    }

    /// A month's money: what comes in and what goes out, planned and
    /// actual, and three boxes for the sums, which the reader works out.
    mutating func monthlyBudget() {
        let band = header(.monthlyBudget, pills: [.month])
        var y = band.maxY + gap
        let sums = columns(CGRect(x: left, y: y, width: width, height: 62), [1, 1, 1])
        labelled(.label(.totalIncome), sums[0])
        labelled(.label(.totalExpenses), sums[1])
        shape(sums[2], radius: 12, fill: .solid(colors.band), stroke: Palette.hairline)
        text(.label(.balance), x: sums[2].minX + 12, y: sums[2].minY + 10, width: sums[2].width - 24, color: Palette.ink)
        y += 62 + gap
        let money: [Column] = [Column(role: .label(.planned), width: 104), Column(role: .label(.actual), width: 104)]
        let incomeHeight: CGFloat = 30 + 4 * 26 + 12
        table(CGRect(x: left, y: y, width: width, height: incomeHeight), [Column(role: .label(.income))] + money, rowHeight: 26)
        y += incomeHeight + gap
        let foot = columns(CGRect(x: left, y: bottom - 88, width: width, height: 88), [2, 3])
        table(CGRect(x: left, y: y, width: width, height: foot[0].minY - gap - y), [Column(role: .label(.expenses))] + money,
              rowHeight: 26)
        labelled(.label(.savingsGoal), foot[0], tinted: true)
        dots(in: labelled(.notes, foot[1]))
    }

    /// Notes from a class: the course and the topic, a narrow column for
    /// the terms to remember and the questions to ask, ruled room for the
    /// notes, and a summary at the foot.
    mutating func classNotes() {
        let band = header(.classNotes, pills: [.date])
        var y = band.maxY + gap
        let facts = columns(CGRect(x: left, y: y, width: width, height: 56), [1, 1])
        labelled(.label(.course), facts[0])
        labelled(.label(.topic), facts[1])
        y += 56 + gap
        let summary = CGRect(x: left, y: bottom - 112, width: width, height: 112)
        let parts = columns(CGRect(x: left, y: y, width: width, height: summary.minY - gap - y), [3, 7])
        let terms = CGRect(x: parts[0].minX, y: y, width: parts[0].width, height: (parts[0].height * 0.58).rounded())
        ringRows(in: labelled(.label(.keyTerms), terms, tinted: true), every: 26, filled: true)
        rules(in: labelled(.label(.questions), CGRect(x: terms.minX, y: terms.maxY + gap, width: terms.width,
                                                      height: parts[0].maxY - terms.maxY - gap)), every: 26)
        rules(in: labelled(.notes, parts[1]), every: 24)
        rules(in: labelled(.label(.summary), summary, tinted: true), every: 24)
    }

    /// A week of study: what the week is for, a row for each day in the
    /// order of the reader's week, and the exams and deadlines ahead.
    mutating func studyPlanner() {
        let band = header(.studyPlanner, pills: [.weekOf])
        var y = band.maxY + gap
        ringRows(in: labelled(.label(.weeklyGoals), CGRect(x: left, y: y, width: width, height: 90), tinted: true), every: 24)
        y += 90 + gap
        let rowHeight: CGFloat = 44
        let week = CGRect(x: left, y: y, width: width, height: 30 + 7 * rowHeight + 10)
        let drawn = table(week, [
            Column(role: .label(.dayHeading), width: 92), Column(role: .label(.studySubject)), Column(role: .task),
            Column(role: .label(.time), width: 64), Column(role: .done, width: 48, ticks: true),
        ], rowHeight: rowHeight)
        for (day, row) in drawn.rows.prefix(7).enumerated() {
            text(.day(day), x: drawn.leading, y: row - rowHeight + 15, width: 80, color: Palette.ink)
        }
        y = week.maxY + gap
        let foot = columns(CGRect(x: left, y: y, width: width, height: bottom - y), [1, 1])
        rules(in: labelled(.label(.exams), foot[0]), every: 24)
        dots(in: labelled(.notes, foot[1]))
    }

    /// Every assignment of a term in one table: what it is, for which
    /// course, when it is due, what it got, and a box to tick.
    mutating func assignmentTracker() {
        let band = header(.assignmentTracker, pills: [.label(.term)])
        let top = band.maxY + gap
        let notes = CGRect(x: left, y: bottom - 96, width: width, height: 96)
        table(CGRect(x: left, y: top, width: width, height: notes.minY - gap - top), [
            Column(role: .label(.assignment)), Column(role: .label(.course), width: 112), Column(role: .due, width: 76),
            Column(role: .label(.grade), width: 60), Column(role: .done, width: 48, ticks: true),
        ], rowHeight: 28)
        dots(in: labelled(.notes, notes, tinted: true))
    }

    /// An agreement's frame and nothing more: who the parties are, room for
    /// the terms, and where each party signs. No word of it is legal
    /// wording: the terms are the reader's to write.
    mutating func agreement() {
        gradient(CGRect(x: left, y: edge + 12, width: 56, height: 6), radius: 3, bar: true)
        text(.label(.agreement), x: left, y: edge + 28, width: width - 180, size: 24, color: Palette.ink)
        text(.date, x: right - 160, y: edge + 40, width: 160, size: 10, bold: false, alignment: .trailing)
        rule(edge + 76, left, right)
        var y = edge + 92
        text(.label(.parties), x: left + 2, y: y, width: width - 4, size: 10, color: Palette.ink)
        y += 22
        let parties = columns(CGRect(x: left, y: y, width: width, height: 100), [1, 1])
        rules(in: labelled(.label(.firstParty), parties[0]), every: 22)
        rules(in: labelled(.label(.secondParty), parties[1]), every: 22)
        y += 100 + gap + 6

        let signing = columns(CGRect(x: left, y: bottom - 128, width: width, height: 128), [1, 1])
        let signaturesTitle = signing[0].minY - 22
        text(.label(.terms), x: left + 2, y: y, width: width - 4, size: 10, color: Palette.ink)
        y += 22
        let clauses = CGRect(x: left, y: y, width: width, height: signaturesTitle - gap - 6 - y)
        card(clauses)
        ringRows(in: clauses.insetBy(dx: 12, dy: 10), every: 26)

        text(.label(.signatures), x: left + 2, y: signaturesTitle, width: width - 4, size: 10, color: Palette.ink)
        for box in signing {
            card(box, tinted: true)
            // A line to sign on, then the name and the date under it.
            rule(box.minY + 50, box.minX + 12, box.maxX - 12)
            text(.label(.signature), x: box.minX + 12, y: box.minY + 55, width: box.width - 24, size: 8)
            let half = (box.width - 36) / 2
            rule(box.maxY - 26, box.minX + 12, box.minX + 12 + half)
            text(.label(.printedName), x: box.minX + 12, y: box.maxY - 21, width: half, size: 8)
            rule(box.maxY - 26, box.maxX - 12 - half, box.maxX - 12)
            text(.date, x: box.maxX - 12 - half, y: box.maxY - 21, width: half, size: 8)
        }
    }
}
