/// A made-up residents' handbook, as lines of text, for the AI engines'
/// tests of long documents: what a summary covers, how long it takes, and
/// what it makes of a near-empty page.
///
/// One subject to a page (rent, rubbish, parking, fire safety and so on),
/// each with its own names, days and numbers. A title page, a page left
/// blank and a page of signatures stand among them, as in a real handbook,
/// and every page ends "Page N of M". `pages(11)` is the title, the first
/// eight subjects, the blank page and the signatures; `pages(20)` the same
/// with seventeen subjects. Every name, address and number is invented for
/// these tests.
public enum SyntheticHandbook {
    static let title = ["RESIDENTS' HANDBOOK", "Linden Row Apartments", "Harbourview Lettings Ltd", "Edition 2027"]

    static let subjects: [[String]] = [
        ["1. Welcome and contacts",
         "The site office at the entrance of Block A is open from 9 am to 5 pm, Monday to Friday.",
         "The building manager, Priya Nandakumar, answers on 0161 555 0142.",
         "Out of hours, call the emergency line on 0161 555 0199."],
        ["2. Paying the rent",
         "Rent is paid monthly, in advance, on the 1st of each month.",
         "Pay by standing order to account 40-12-77 31556621, quoting your flat number.",
         "A reminder is sent on the 5th; after the 10th a late charge of £35 is added."],
        ["3. Your deposit",
         "The deposit of six weeks' rent is protected with the Tenancy Deposit Scheme.",
         "Certificate number TDS-88231 is sent within 30 days of moving in.",
         "It is returned within 10 days of the final inspection, less any agreed deductions."],
        ["4. Gas, electricity and water",
         "Each flat has its own gas and electricity meters in the hall cupboard.",
         "Water is billed to the building and shared by floor area.",
         "Read your meters on the day you move in and send the readings to the office."],
        ["5. Rubbish and recycling",
         "General waste is collected on Tuesdays and recycling on Fridays.",
         "The bin store is behind Block C; the code for its door is 4471.",
         "Glass goes in the green bank by the gate, not in the recycling bins."],
        ["6. Parking",
         "Each flat may have one parking permit, renewed every January.",
         "Visitor bays 20 to 24 may be used for up to four hours.",
         "Cars without a permit are clamped after a warning notice."],
        ["7. Bicycles",
         "Bicycles are kept in the cycle store under Block B, on the racks only.",
         "Your fob opens the store; a lost fob costs £15 to replace.",
         "Abandoned bicycles are tagged and removed after 28 days."],
        ["8. Pets",
         "Cats and small caged animals are welcome with written permission.",
         "Dogs need the manager's consent and must be on a lead in the gardens.",
         "Owners clear up after their pets in all shared areas."],
        ["9. Noise and quiet hours",
         "Quiet hours are from 11 pm to 7 am every night.",
         "Building work in flats is allowed from 8 am to 6 pm on weekdays only.",
         "Report persistent noise to the office in writing."],
        ["10. Repairs and emergencies",
         "Report repairs through the residents' portal or at the site office.",
         "Urgent repairs, such as a leak or no heating, are attended within 24 hours.",
         "Routine repairs are booked within 10 working days."],
        ["11. Heating and hot water",
         "The communal boiler is serviced every September.",
         "Radiators can be bled with the key in your welcome pack.",
         "If the hot water fails, first check the isolating switch above the cylinder."],
        ["12. Fire safety",
         "Smoke alarms are tested by the manager every three months.",
         "A fire drill is held each spring; the assembly point is the car park by the gate.",
         "Never prop fire doors open or store anything on the stairs."],
        ["13. The laundry room",
         "The laundry room in Block A basement has four washers and three dryers.",
         "Machines take payment cards and run from 7 am to 10 pm.",
         "Remove your washing promptly so others can use the machines."],
        ["14. Guests",
         "Guests may stay for up to 14 nights in any three months.",
         "Subletting or renting the flat to holidaymakers is not allowed.",
         "Residents are responsible for their guests' behaviour."],
        ["15. Moving in and out",
         "Book the goods lift with the office at least 48 hours ahead.",
         "Moves take place between 9 am and 4 pm, Monday to Saturday.",
         "Protect the lift walls with the blankets provided."],
        ["16. Balconies",
         "Barbecues and open flames are not allowed on balconies.",
         "Window boxes must be fixed on the inside of the railings.",
         "Do not hang washing over the balcony edge."],
        ["17. Smoking",
         "Smoking and vaping are not allowed in shared areas or within 5 metres of an entrance.",
         "A smoking shelter stands beside the bin store.",
         "Smoke alarms must never be covered or disconnected."],
    ]

    static let blank = ["This page is intentionally left blank."]

    static let signatures = ["Acknowledgement",
                             "I have received and read this handbook.",
                             "Resident: Mara Quill, Flat 3B. Signed 12 January 2027.",
                             "For Harbourview Lettings Ltd: Owen Pryce. Signed 12 January 2027."]

    /// The handbook in `count` pages, `count` at least 4: the title, the
    /// first `count - 3` subjects, the blank page and the signatures, each
    /// page ending "Page N of `count`".
    public static func pages(_ count: Int) -> [[String]] {
        precondition(count >= 4 && count - 3 <= subjects.count)
        let body = [title] + subjects.prefix(count - 3) + [blank, signatures]
        return body.enumerated().map { $0.element + ["Page \($0.offset + 1) of \(count)"] }
    }

    /// The pages of `pages(count)` a summary should cover: the subjects, not
    /// the title, the blank page or the signatures (the PM, 2026-12-16: every
    /// page with substantial text, unless it holds only signatures, a title
    /// or boilerplate).
    public static func subjectPages(_ count: Int) -> [Int] {
        Array(2...(count - 2))
    }
}
