import Foundation
import PaperTackAI
import PaperTackCore
import SwiftUI
#if os(iOS)
import Contacts
import ContactsUI
import EventKit
import EventKitUI
import UIKit
#else
import AppKit
#endif

/// A new contact from a business card's details.
struct ContactDraft: Hashable, Sendable {
    var givenName = ""
    var familyName = ""
    var organization = ""
    var phones: [String] = []
    var emails: [String] = []
    var websites: [String] = []
    var address: String?
}

/// A new all-day event from an invoice's due date.
struct EventDraft: Hashable, Sendable {
    var title: String
    /// The day, or nil when the words could not be read as one: the editor
    /// then starts on today, for the person to set.
    var date: Date?
    var notes: String
}

/// What the sheet hands to the system: a contact or an event.
enum KeyDetailAction: Identifiable, Hashable, Sendable {
    case contact(ContactDraft)
    case event(EventDraft)

    var id: Self { self }
}

/// Key details as a contact or an event. No permission is asked for, and
/// none is needed (release engineer, 2026-12-04): on iPhone and iPad the
/// system's own editors save them (on iOS 17 and later the event editor runs
/// outside the app); on the Mac a vCard or an iCalendar file is handed to
/// Contacts or Calendar, which ask the person.
enum KeyDetailActions {
    /// A business card's contact, or nil when the card gave nothing for one.
    static func contact(from details: KeyDetails) -> ContactDraft? {
        guard details.kind == .businessCard else { return nil }
        func text(_ field: DetailField) -> String? {
            details.values[field]?.text.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        }
        var draft = ContactDraft()
        (draft.givenName, draft.familyName) = split(text(.name) ?? "")
        draft.organization = text(.company) ?? ""
        draft.phones = text(.phone).map { [$0] } ?? []
        draft.emails = text(.email).map { [$0] } ?? []
        draft.websites = text(.website).map { [$0] } ?? []
        draft.address = text(.address)
        return draft == ContactDraft() ? nil : draft
    }

    /// A person's name as given and family names: the last word is the
    /// family name, and one word is a given name.
    static func split(_ name: String) -> (String, String) {
        let words = name.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count > 1 else { return (words.first ?? "", "") }
        return (words.dropLast().joined(separator: " "), words[words.count - 1])
    }

    /// An invoice's payment day, or nil for anything else or an invoice with
    /// no date.
    static func event(from details: KeyDetails, documentName: String) -> EventDraft? {
        guard details.kind == .invoice, let day = details.values[.dueDate] ?? details.values[.date] else { return nil }
        let who = details.values[.supplier]?.text ?? details.values[.invoiceNumber]?.text ?? documentName
        var notes: [String] = []
        if let number = details.values[.invoiceNumber]?.text { notes.append(L10n.keyDetailsEventInvoice(number)) }
        if let total = details.values[.total]?.text { notes.append(L10n.keyDetailsEventTotal(total)) }
        if !documentName.isEmpty { notes.append(L10n.keyDetailsEventFrom(documentName)) }
        return EventDraft(title: L10n.keyDetailsEventTitle(who), date: date(from: day.text),
                          notes: notes.joined(separator: "\n"))
    }

    /// The day the words name, as the system's date detector reads them.
    static func date(from text: String) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        return detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.date
    }

    // MARK: Files (the Mac)

    /// A vCard 3.0 for the contact.
    static func vCard(_ contact: ContactDraft) -> String {
        var lines = ["BEGIN:VCARD", "VERSION:3.0"]
        let full = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        lines.append("N:\(escape(contact.familyName));\(escape(contact.givenName));;;")
        lines.append("FN:\(escape(full.isEmpty ? contact.organization : full))")
        if !contact.organization.isEmpty { lines.append("ORG:\(escape(contact.organization))") }
        lines += contact.phones.map { "TEL;TYPE=WORK:\(escape($0))" }
        lines += contact.emails.map { "EMAIL;TYPE=WORK:\(escape($0))" }
        lines += contact.websites.map { "URL:\(escape($0))" }
        if let address = contact.address { lines.append("ADR;TYPE=WORK:;;\(escape(address));;;;") }
        lines.append("END:VCARD")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    /// An iCalendar file with the event, all day.
    static func iCalendar(_ event: EventDraft, uid: String = UUID().uuidString, now: Date = Date(),
                          calendar: Calendar = .current) -> String {
        let day = calendar.startOfDay(for: event.date ?? now)
        let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//PaperTack//Key Details//EN", "BEGIN:VEVENT",
                     "UID:\(uid)", "DTSTAMP:\(stamp(now))",
                     "DTSTART;VALUE=DATE:\(dayString(day, calendar))", "DTEND;VALUE=DATE:\(dayString(next, calendar))",
                     "SUMMARY:\(escape(event.title))", "DESCRIPTION:\(escape(event.notes))",
                     "END:VEVENT", "END:VCALENDAR"]
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    private static func dayString(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func stamp(_ date: Date) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let p = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%04d%02d%02dT%02d%02d%02dZ", p.year ?? 0, p.month ?? 0, p.day ?? 0,
                      p.hour ?? 0, p.minute ?? 0, p.second ?? 0)
    }

    /// Backslashes, commas, semicolons and line breaks, as both formats escape them.
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ";", with: "\\;").replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    /// A line folded at 75 bytes, as both formats require, never inside a character.
    static func fold(_ line: String) -> String {
        var out = "", count = 0
        for character in line {
            let size = String(character).utf8.count
            if count + size > 75 {
                out += "\r\n "
                count = 1
            }
            out.append(character)
            count += size
        }
        return out
    }

    #if os(macOS)
    /// Writes the file to the app's temporary folder and hands it to the
    /// app that opens it. False when it could not be written or opened.
    static func open(_ action: KeyDetailAction) -> Bool {
        let (text, name): (String, String)
        switch action {
        case .contact(let contact): (text, name) = (vCard(contact), "Contact.vcf")
        case .event(let event): (text, name) = (iCalendar(event), "Event.ics")
        }
        let root = FileManager.default.temporaryDirectory
        KeyDetailHandOver.removeOld(in: root)
        do {
            return NSWorkspace.shared.open(try KeyDetailHandOver.write(text, named: name, in: root))
        } catch {
            return false
        }
    }
    #endif
}

/// The files the Mac hands to Contacts and Calendar. Each is written to a
/// folder of its own in the app's temporary folder. `NSWorkspace.open`
/// returns before the receiving app has read the file, and nothing says when
/// it has (Calendar may wait on its own dialog), so a folder is removed only
/// once it is an hour old: at the next hand-off, or when the app next starts.
public enum KeyDetailHandOver {
    static let folderPrefix = "KeyDetails-"
    static let keptFor: TimeInterval = 60 * 60

    /// Removes the old hand-off folders from the app's temporary folder.
    /// The Mac app calls it at launch.
    public static func removeOldFiles() {
        removeOld(in: FileManager.default.temporaryDirectory)
    }

    /// Writes `text` as `name` in a new folder of its own under `root`.
    static func write(_ text: String, named name: String, in root: URL) throws -> URL {
        let folder = root.appendingPathComponent(folderPrefix + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try Data(text.utf8).write(to: url, options: .atomic)
        return url
    }

    /// Removes the folders under `root` that `write` made more than
    /// `keptFor` before `now`. Anything else there is left alone: other
    /// names, files, and links.
    static func removeOld(in root: URL, now: Date = Date()) {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: root.path) else { return }
        for name in names where name.hasPrefix(folderPrefix) {
            guard UUID(uuidString: String(name.dropFirst(folderPrefix.count))) != nil else { continue }
            // No trailing slash, which would follow a link to its target.
            let folder = root.appendingPathComponent(name, isDirectory: false)
            guard let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .creationDateKey]),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  let made = values.creationDate, now.timeIntervalSince(made) > keptFor else { continue }
            try? manager.removeItem(at: folder)
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// The system's editors for the sheet's actions (iPhone and iPad).
struct KeyDetailEditors: ViewModifier {
    let details: KeyDetailsModel

    func body(content: Content) -> some View {
        #if os(iOS)
        content.sheet(item: Binding(get: { details.action }, set: { details.action = $0 })) { action in
            switch action {
            case .contact(let contact): NewContactEditor(draft: contact) { details.action = nil }.ignoresSafeArea()
            case .event(let event): NewEventEditor(draft: event) { details.action = nil }.ignoresSafeArea()
            }
        }
        #else
        content
        #endif
    }
}

#if os(iOS)
/// The system's new-contact screen, filled in from the card.
struct NewContactEditor: UIViewControllerRepresentable {
    let draft: ContactDraft
    let done: @MainActor () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let contact = CNMutableContact()
        contact.givenName = draft.givenName
        contact.familyName = draft.familyName
        contact.organizationName = draft.organization
        contact.phoneNumbers = draft.phones.map { CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: $0)) }
        contact.emailAddresses = draft.emails.map { CNLabeledValue(label: CNLabelWork, value: $0 as NSString) }
        contact.urlAddresses = draft.websites.map { CNLabeledValue(label: CNLabelURLAddressHomePage, value: $0 as NSString) }
        if let address = draft.address {
            let postal = CNMutablePostalAddress()
            postal.street = address
            contact.postalAddresses = [CNLabeledValue(label: CNLabelWork, value: postal)]
        }
        let controller = CNContactViewController(forNewContact: contact)
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    @MainActor final class Coordinator: NSObject, @preconcurrency CNContactViewControllerDelegate {
        let done: @MainActor () -> Void
        init(done: @escaping @MainActor () -> Void) { self.done = done }
        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) { done() }
    }
}

/// The system's new-event screen, filled in from the invoice. On iOS 17 and
/// later it runs outside the app and needs no calendar access, so none is
/// asked for and the event store is never read.
struct NewEventEditor: UIViewControllerRepresentable {
    let draft: EventDraft
    let done: @MainActor () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        let day = Calendar.current.startOfDay(for: draft.date ?? Date())
        event.title = draft.title
        event.startDate = day
        event.endDate = day
        event.isAllDay = true
        event.notes = draft.notes
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, @preconcurrency EKEventEditViewDelegate {
        let done: @MainActor () -> Void
        init(done: @escaping @MainActor () -> Void) { self.done = done }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            done()
        }
    }
}
#endif
