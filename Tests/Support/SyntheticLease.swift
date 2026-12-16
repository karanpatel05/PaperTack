/// A made-up three-page residential lease, as lines of text, for the AI
/// engines' tests: what a summary or an answer says must cite the page its
/// words are on.
///
/// The terms, rent and deposit are all on page 1. Pages 2 and 3 have their
/// own subjects (utilities, pets, alterations and repairs; subletting,
/// notice and signatures), and each page ends with "Page N of 3", as many
/// real leases do. Every name, address and amount is invented; it is
/// written for these tests, not copied from any real or marketing document.
public enum SyntheticLease {
    public static let pages: [[String]] = [
        [
            "RESIDENTIAL LEASE AGREEMENT",
            "This lease is made between Harbourview Lettings Ltd (the Landlord) and Mara Quill (the Tenant).",
            "1. Premises. The Landlord lets to the Tenant the flat at 14 Linden Row, Apartment 3B, Fairhaven.",
            "2. Term. The lease begins on 1 February 2027 and ends on 31 January 2028.",
            "3. Rent. The rent is $1,450 a month, due on the first day of each month.",
            "Rent paid more than five days late carries a late fee of $50.",
            "4. Deposit. The Tenant pays a security deposit of $2,900 before moving in.",
            "The deposit is returned within 30 days after the Tenant moves out, less the cost of any damage.",
            "Page 1 of 3",
        ],
        [
            "5. Utilities. The Tenant pays for electricity, gas and internet. The Landlord pays for water and rubbish collection.",
            "6. Pets. No pets may be kept in the flat without the Landlord's written consent.",
            "One cat is allowed with a pet deposit of $300.",
            "7. Alterations. The Tenant may not paint, drill or change the locks without written permission.",
            "8. Repairs. The Tenant reports any leak or broken appliance within 48 hours.",
            "The Landlord makes repairs within 14 days.",
            "9. Quiet hours. Quiet hours are from 10 pm to 7 am every day.",
            "Page 2 of 3",
        ],
        [
            "10. Subletting. The Tenant may not sublet the flat or assign this lease without the Landlord's written consent.",
            "11. Notice. Either party gives 60 days' written notice before the end of the term to end the lease.",
            "12. Entry. The Landlord may enter the flat for inspections after 24 hours' notice.",
            "Signed for the Landlord: Owen Pryce, Harbourview Lettings Ltd, 12 January 2027",
            "Signed by the Tenant: Mara Quill, 12 January 2027",
            "Page 3 of 3",
        ],
    ]
}
