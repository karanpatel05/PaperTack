import Testing
@testable import PaperTackUI

/// Compress is Pro where the copy is made, not only where its sheet opens:
/// a subscription can lapse while the Mac's side panel still shows it
/// (PM's audit, 2026-12-11).
@MainActor @Suite struct CompressGateTests {
    @Test func compressingIsRefusedWithoutPro() {
        // The boundary on and nothing bought: a free user, or one whose Pro has gone.
        let free = SubscriptionStore(configuration: .init(productIDs: ["test.papertack.compress"]))
        #expect(CompressSheet.refusal(free) == .compress)
        // No products set up: nothing is Pro in this build.
        let open = SubscriptionStore(configuration: .init(productIDs: []))
        #expect(CompressSheet.refusal(open) == nil)
    }
}
