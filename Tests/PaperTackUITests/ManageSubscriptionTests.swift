import Foundation
import Testing
@testable import PaperTackUI

/// Manage Subscription (owner's TestFlight testing, 2026-12-14): on iPhone
/// and iPad it opens StoreKit's own sheet, on PaperTack's subscription group
/// when the plans have loaded; the App Store's account page does not list
/// TestFlight purchases. The Mac, which has no such sheet, keeps the link.
@Suite struct ManageSubscriptionTests {
    @Test func iPhoneAndIPadUseStoreKitsSheetOnTheGroup() {
        #expect(ManageSubscriptionButton.route(onIOS: true, groupIDs: ["21590000", "21590000"]) == .sheet(groupID: "21590000"))
        #expect(ManageSubscriptionButton.route(onIOS: true, groupIDs: []) == .sheet(groupID: nil))
    }

    @Test func theMacKeepsTheAppStoresPage() {
        #expect(ManageSubscriptionButton.route(onIOS: false, groupIDs: ["21590000"])
                == .link(URL(string: "https://apps.apple.com/account/subscriptions")!))
    }
}
