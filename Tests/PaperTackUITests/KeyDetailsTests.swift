import Foundation
import PaperTackCore
import Testing
@testable import PaperTackAI
@testable import PaperTackUI

/// Key details as a contact and an event, and the files the Mac hands to
/// Contacts and Calendar.
@Suite struct KeyDetailsTests {
    let page = PageCitation(pageID: .make(), number: 1)

    func details(_ kind: DetailKind, _ values: [DetailField: String]) -> KeyDetails {
        KeyDetails(kind: kind, values: values.mapValues { KeyDetails.Value(text: $0, citation: page, boxes: []) })
    }

    @Test func aBusinessCardIsAContact() throws {
        let card = details(.businessCard, [.name: "Maya  Okafor", .company: "Fieldstone Design",
                                           .phone: "+1 555 0100", .email: "maya@example.com",
                                           .website: "example.com", .address: "12 Harbour Road, Portsmouth"])
        let contact = try #require(KeyDetailActions.contact(from: card))
        #expect(contact.givenName == "Maya" && contact.familyName == "Okafor")
        #expect(contact.organization == "Fieldstone Design")
        #expect(contact.phones == ["+1 555 0100"] && contact.emails == ["maya@example.com"] && contact.websites == ["example.com"])
        #expect(contact.address == "12 Harbour Road, Portsmouth")
    }

    @Test func namesAreSplitAtTheLastWord() {
        #expect(KeyDetailActions.split("Ana María López") == ("Ana María", "López"))
        #expect(KeyDetailActions.split("Cher") == ("Cher", ""))
        #expect(KeyDetailActions.split("") == ("", ""))
    }

    @Test func onlyACardWithSomethingOnItIsAContact() {
        #expect(KeyDetailActions.contact(from: details(.invoice, [.email: "billing@example.com"])) == nil)
        #expect(KeyDetailActions.contact(from: details(.businessCard, [.currency: "EUR"])) == nil)
    }

    @Test func anInvoicesDueDateIsAnEvent() throws {
        let invoice = details(.invoice, [.supplier: "Northwind Joinery", .invoiceNumber: "2041",
                                         .date: "1 December 2026", .dueDate: "15 January 2027", .total: "120.00"])
        let event = try #require(KeyDetailActions.event(from: invoice, documentName: "scan_0012"))
        #expect(event.title == "Payment due: Northwind Joinery")
        let day = try #require(event.date)
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        #expect(parts.year == 2027 && parts.month == 1 && parts.day == 15, "the due date, not the invoice's date")
        #expect(event.notes == "Invoice: 2041\nTotal: 120.00\nFrom the document “scan_0012”.")
    }

    @Test func withoutADueDateTheInvoicesDateIsUsedAndWithoutEitherThereIsNoEvent() {
        let dated = details(.invoice, [.invoiceNumber: "77", .date: "3 March 2027"])
        #expect(KeyDetailActions.event(from: dated, documentName: "")?.title == "Payment due: 77")
        #expect(KeyDetailActions.event(from: details(.invoice, [.total: "9.00"]), documentName: "") == nil)
        #expect(KeyDetailActions.event(from: details(.receipt, [.date: "3 March 2027"]), documentName: "") == nil)
    }

    @Test func wordsThatAreNoDayGiveNoDate() {
        #expect(KeyDetailActions.date(from: "on receipt") == nil)
    }

    @Test func theVCardHasTheCardsDetailsEscaped() {
        let card = ContactDraft(givenName: "Maya", familyName: "Okafor", organization: "Smith, Jones; Partners",
                                phones: ["+1 555 0100"], emails: ["maya@example.com"], websites: [], address: "1 Main St")
        let text = KeyDetailActions.vCard(card)
        #expect(text.hasPrefix("BEGIN:VCARD\r\nVERSION:3.0\r\n") && text.hasSuffix("END:VCARD\r\n"))
        #expect(text.contains("\r\nN:Okafor;Maya;;;\r\n") && text.contains("\r\nFN:Maya Okafor\r\n"))
        #expect(text.contains("\r\nORG:Smith\\, Jones\\; Partners\r\n"))
        #expect(text.contains("\r\nTEL;TYPE=WORK:+1 555 0100\r\n") && text.contains("\r\nEMAIL;TYPE=WORK:maya@example.com\r\n"))
        #expect(text.contains("\r\nADR;TYPE=WORK:;;1 Main St;;;;\r\n"))
    }

    @Test func theCalendarFileIsOneAllDayEvent() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        let day = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 14)))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 22)))
        let text = KeyDetailActions.iCalendar(EventDraft(title: "Payment due: A, B", date: day, notes: "Total: 1\nMore"),
                                              uid: "u1", now: now, calendar: calendar)
        #expect(text.contains("\r\nDTSTART;VALUE=DATE:20270115\r\nDTEND;VALUE=DATE:20270116\r\n"))
        #expect(text.contains("\r\nDTSTAMP:20261205T040000Z\r\n"))
        #expect(text.contains("\r\nSUMMARY:Payment due: A\\, B\r\n") && text.contains("\r\nDESCRIPTION:Total: 1\\nMore\r\n"))
        #expect(text.hasPrefix("BEGIN:VCALENDAR\r\n") && text.hasSuffix("END:VCALENDAR\r\n"))
    }

    @Test func longLinesAreFoldedAt75BytesNeverInsideACharacter() {
        let line = "SUMMARY:" + String(repeating: "é", count: 60)
        let folded = KeyDetailActions.fold(line)
        let pieces = folded.components(separatedBy: "\r\n")
        #expect(pieces.count == 2)
        #expect(pieces.allSatisfy { $0.utf8.count <= 75 })
        #expect(pieces[0] + pieces[1].dropFirst() == line, "unfolding gives the line back")
        #expect(KeyDetailActions.fold("SHORT:1") == "SHORT:1")
    }

    /// The details line is listed on every device, because Extract Details
    /// is locked on every device (owner, 2026-12-11); its words follow the
    /// device (`ProFeatureListTests`). Summarise and Ask are advertised only
    /// where on-device AI can run (`DocumentAssistantTests`); everything else
    /// is always sold.
    @Test func theAIFeatureIsAdvertisedOnlyWhereOnDeviceAICanRun() {
        #expect(ProFeature.keyDetails.isOffered)
        let ai: Set<ProFeature> = [.summarize, .askDocument]
        let others = ProFeature.allCases.filter { !ai.contains($0) }.map(\.isOffered)
        #expect(!others.contains(false))
    }

    // MARK: - A paper that seems to be in another language (PM, 2026-12-10)

    /// The reader's flag never hides a row, and an answer with the flag and
    /// no rows is "nothing found" with the note, never an empty list.
    @Test func whatTheSheetShowsForEachAnswer() {
        typealias State = KeyDetailsModel.State
        let rows: [DetailField: String] = [.total: "8,20", .date: "16.04.2026"]

        #expect(State.showing(nil) == .none)
        #expect(!State.showing(nil).notesOtherLanguages)

        let plain = details(.receipt, rows)
        #expect(State.showing(plain) == .found(plain))
        #expect(!State.showing(plain).notesOtherLanguages, "an ordinary paper gets no note")

        var other = details(.receipt, rows)
        other.seemsToBeInAnotherLanguage = true
        #expect(State.showing(other) == .found(other), "the flag hid the rows")
        #expect(State.showing(other).notesOtherLanguages)

        var bare = details(.receipt, [:])
        bare.seemsToBeInAnotherLanguage = true
        #expect(State.showing(bare) == .noneInAnotherLanguage, "an empty list of details")
        #expect(State.showing(bare).notesOtherLanguages)

        // No rows and no flag is no answer at all.
        #expect(State.showing(details(.receipt, [:])) == .none)
    }

    @Test func onlyAnAnswerAboutThePaperNotesOtherLanguages() {
        typealias State = KeyDetailsModel.State
        for state in [State.idle, .reading, .none, .noText, .unsupportedLanguage, .refused, .failed] {
            #expect(!state.notesOtherLanguages, "\(state)")
        }
        #expect(State.noneInAnotherLanguage.notesOtherLanguages)
    }
}

/// The Mac's hand-off files: written to a folder of their own, and removed
/// only once they are an hour old, so Contacts or Calendar has read them.
@Suite struct KeyDetailHandOverTests {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDetailHandOverTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func theFileIsWrittenInAFolderOfItsOwn() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try KeyDetailHandOver.write("BEGIN:VCARD", named: "Contact.vcf", in: root)
        let second = try KeyDetailHandOver.write("BEGIN:VCALENDAR", named: "Event.ics", in: root)
        #expect(try String(contentsOf: first, encoding: .utf8) == "BEGIN:VCARD")
        #expect(first.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL)
        #expect(first.deletingLastPathComponent() != second.deletingLastPathComponent())
        #expect(first.deletingLastPathComponent().lastPathComponent.hasPrefix("KeyDetails-"))
    }

    @Test func aFolderIsKeptForAnHourThenRemoved() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try KeyDetailHandOver.write("BEGIN:VCARD", named: "Contact.vcf", in: root)
        KeyDetailHandOver.removeOld(in: root)
        #expect(exists(file), "just handed over: the receiving app may not have read it yet")
        KeyDetailHandOver.removeOld(in: root, now: Date().addingTimeInterval(50 * 60))
        #expect(exists(file), "under an hour old")
        KeyDetailHandOver.removeOld(in: root, now: Date().addingTimeInterval(61 * 60))
        #expect(!exists(file))
        #expect(!exists(file.deletingLastPathComponent()))
        #expect(exists(root))
    }

    @Test func onlyItsOwnFoldersAreRemoved() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = FileManager.default
        let other = root.appendingPathComponent("PaperTackAttachments")
        let notAUUID = root.appendingPathComponent("KeyDetails-notes")
        let aFile = root.appendingPathComponent("KeyDetails-\(UUID().uuidString)")
        let target = root.appendingPathComponent("Elsewhere")
        let link = root.appendingPathComponent("KeyDetails-\(UUID().uuidString)")
        for folder in [other, notAUUID, target] { try manager.createDirectory(at: folder, withIntermediateDirectories: true) }
        try Data("x".utf8).write(to: aFile)
        try Data("x".utf8).write(to: target.appendingPathComponent("kept.txt"))
        try manager.createSymbolicLink(at: link, withDestinationURL: target)
        let handedOver = try KeyDetailHandOver.write("BEGIN:VCALENDAR", named: "Event.ics", in: root)

        KeyDetailHandOver.removeOld(in: root, now: Date().addingTimeInterval(2 * 60 * 60))

        #expect(!exists(handedOver))
        for kept in [other, notAUUID, aFile, link, target.appendingPathComponent("kept.txt")] {
            #expect(exists(kept), "\(kept.lastPathComponent) isn't a hand-off folder")
        }
    }

    @Test func aMissingFolderIsNothingToRemove() {
        let missing = root.appendingPathComponent("missing")
        try? FileManager.default.removeItem(at: root)
        KeyDetailHandOver.removeOld(in: missing, now: Date().addingTimeInterval(2 * 60 * 60))
        #expect(!exists(missing))
    }
}
