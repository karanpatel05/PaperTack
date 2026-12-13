import Foundation
import Testing
@testable import PaperTackUI

/// Where the Free/Pro boundary's products come from (PM, 2026-12-11; the
/// owner's two subscriptions in App Store Connect, 2026-12-12). A Release
/// build reads `Subscriptions.plist`; a Debug build sells nothing unless asked.
@Suite struct SubscriptionConfigurationTests {
    private static func plist(_ values: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
    }

    /// The file this app ships with: the two plans and the three pages.
    @Test func theShippedPlistSellsTheTwoPlansWithTheirLegalPages() throws {
        let url = try #require(ResourceBundle.ui.url(forResource: "Subscriptions", withExtension: "plist"))
        let read = try SubscriptionConfiguration.read(plist: Data(contentsOf: url))
        #expect(read.productIDs == ["papertack.pro.monthly", "papertack.pro.yearly"])
        #expect(read.privacyURL?.absoluteString == "https://karanpatel05.github.io/PaperTack/privacy.html")
        #expect(read.termsURL?.absoluteString == "https://karanpatel05.github.io/PaperTack/terms.html")
        #expect(read.supportURL?.absoluteString == "https://karanpatel05.github.io/PaperTack/support.html")
        #expect(read.canPurchase && !read.isLocalTestStore)
    }

    /// Product IDs never come without both legal pages, each https and real.
    @Test func productIDsWithoutBothLegalPagesAreRefused() throws {
        let ids = ["papertack.pro.monthly", "papertack.pro.yearly"]
        let privacy = "https://karanpatel05.github.io/PaperTack/privacy.html", terms = "https://karanpatel05.github.io/PaperTack/terms.html"
        for values: [String: Any] in [
            ["ProductIDs": ids],
            ["ProductIDs": ids, "PrivacyURL": privacy],
            ["ProductIDs": ids, "TermsURL": terms],
            ["ProductIDs": ids, "PrivacyURL": privacy, "TermsURL": "http://karanpatel05.github.io/PaperTack/terms.html"],
            ["ProductIDs": ids, "PrivacyURL": "https://example.com/privacy", "TermsURL": terms],
        ] {
            #expect(throws: SubscriptionConfiguration.ReadError.missingLegalPages, "\(values)") {
                try SubscriptionConfiguration.read(plist: Self.plist(values))
            }
        }
        // No products, no pages: a build with no boundary, which is allowed.
        #expect(try SubscriptionConfiguration.read(plist: Self.plist(["ProductIDs": [String]()])).productIDs.isEmpty)
    }

    #if DEBUG
    /// A Debug build sells nothing unless asked: every UI test keeps the
    /// boundary off. The local test products and the real plist are each one
    /// argument away.
    @Test func aDebugBuildSellsNothingUnlessAsked() throws {
        let suite = "SubscriptionConfigurationTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(SubscriptionConfiguration.bundled(defaults).productIDs.isEmpty)

        defaults.set(true, forKey: "PaperTackDebugRealProducts")
        let real = SubscriptionConfiguration.bundled(defaults)
        #expect(real.productIDs == ["papertack.pro.monthly", "papertack.pro.yearly"] && real.canPurchase && !real.isLocalTestStore)

        defaults.set("test.papertack.pro.monthly,test.papertack.pro.yearly", forKey: "PaperTackDebugProProducts")
        let local = SubscriptionConfiguration.bundled(defaults)
        #expect(local.productIDs == ["test.papertack.pro.monthly", "test.papertack.pro.yearly"] && local.isLocalTestStore)
    }
    #endif
}
