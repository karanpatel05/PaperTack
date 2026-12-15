#if canImport(StoreKitTest)
import Foundation
import XCTest
import StoreKit
import StoreKitTest
import SwiftUI
import Testing
@testable import PaperTackUI

/// Apple’s local StoreKit environment, never a production entitlement override.
/// App-hosted: the `PaperTack-MacSubscriptions` scheme runs these in the Mac
/// app (no simulator), `PaperTack-Subscriptions` in the iOS app.
private final class SubscriptionTestBundle: NSObject {}

@Suite(.serialized) @MainActor struct SubscriptionStoreKitTests {
    private static let legal = (privacy: URL(string: "https://legal.invalid/privacy"), terms: URL(string: "https://legal.invalid/terms"))

    @Test func trialCancellationExpiryAndRefundUseVerifiedStoreKitState() async throws {
        let session = try await freshSession()
        defer { session.clearTransactions() }
        let ids = ["test.papertack.pro.monthly", "test.papertack.pro.yearly"]
        let store = SubscriptionStore(configuration: .init(productIDs: ids, privacyURL: Self.legal.privacy, termsURL: Self.legal.terms))
        await store.start()
        #expect(store.products.count == 2)
        #expect(store.state.kind == .free)
        // The suite's one check that the plans' free trial is offered to this
        // reader. It must stay here, before any purchase in this process: once
        // a trial has been bought, the local store answers no for the group,
        // resets and cleared transactions or not (QA 3, 2026-12-15).
        #expect(store.eligibleTrialIDs == Set(ids))
        expectLocked(store, "before buying")
        let monthly = try #require(store.products.first { $0.id == ids[0] })
        await store.purchase(monthly)
        await awaitPurchase(store, "monthly")
        #expect(store.hasProAccess)
        #expect(store.state.kind == .trial)
        #expect(store.state.remainingDays() == 3)
        expectUnlocked(store, "in the free trial")
        await store.refresh()
        #expect(store.eligibleTrialIDs.isEmpty)
        let transaction = try #require(session.allTransactions().filter { $0.productIdentifier == ids[0] }.max { $0.purchaseDate < $1.purchaseDate })
        try session.disableAutoRenewForTransaction(identifier: transaction.identifier)
        #expect(session.allTransactions().first { $0.identifier == transaction.identifier }?.autoRenewingEnabled == false)
        await settle(store) { $0.state.kind == .canceled }
        if store.state.kind != .canceled {
            for status in try await monthly.subscription!.status {
                if case .verified(let renewal) = status.renewalInfo {
                    print("TEST queried renewal: autoRenew=\(renewal.willAutoRenew), signed=\(renewal.signedDate), state=\(status.state.rawValue)")
                }
            }
            print("TEST refresh success=\(store.lastRefreshSucceeded), message=\(store.message ?? "none")")
        }
        #expect(store.state.kind == .canceled)
        #expect(store.hasProAccess)
        expectUnlocked(store, "canceled, until the period ends")
        try session.expireSubscription(productIdentifier: ids[0])
        await settle(store) { !$0.hasProAccess && $0.state.kind == .expired }
        if store.hasProAccess {
            for status in try await monthly.subscription!.status {
                if case .verified(let t) = status.transaction {
                    print("TEST expiry status=\(status.state.rawValue), expiration=\(String(describing: t.expirationDate)), id=\(t.id)")
                }
            }
        }
        #expect(!store.hasProAccess)
        #expect(store.state.kind == .expired)
        expectLocked(store, "expired")
        // Bought again in the app, as a person would. (`SKTestSession.buyProduct`,
        // a purchase made off the device, fails in the Mac app: TransactionError 3.)
        let yearly = try #require(store.products.first { $0.id == ids[1] })
        await store.purchase(yearly)
        await awaitPurchase(store, "yearly after expiry")
        await settle(store) { $0.hasProAccess && $0.state.productID == ids[1] }
        #expect(store.hasProAccess)
        expectUnlocked(store, "bought again")
        let latest = try #require(session.allTransactions().last)
        // The local store's refund is Apple's revocation: the transaction
        // gets a revocation date and the entitlement goes away.
        try session.refundTransaction(identifier: latest.identifier)
        await settle(store) { !$0.hasProAccess }
        #expect(!store.hasProAccess)
        expectLocked(store, "refunded")
    }

    /// The owner's prices (2026-12-02): US $0.99 a month, $7.99 a year. The
    /// paywall shows `displayPrice` as StoreKit gives it and works out no
    /// discount from it. An ordinary renewal keeps Pro and ends the free trial.
    @Test func ownersPricesAndAnOrdinaryRenewal() async throws {
        let session = try await freshSession()
        defer { session.clearTransactions() }
        let ids = ["test.papertack.pro.monthly", "test.papertack.pro.yearly"]
        let store = SubscriptionStore(configuration: .init(productIDs: ids, privacyURL: Self.legal.privacy, termsURL: Self.legal.terms))
        await store.start()
        let monthly = try #require(store.products.first { $0.id == ids[0] })
        let yearly = try #require(store.products.first { $0.id == ids[1] })
        #expect(store.products.map(\.id) == ids, "monthly first, then yearly")
        #expect(monthly.price == Decimal(string: "0.99"))
        #expect(yearly.price == Decimal(string: "7.99"))
        #expect(monthly.displayPrice == "$0.99")
        #expect(yearly.displayPrice == "$7.99")
        // The App Store's offer, as the owner set it (2026-12-15): three days free.
        #expect(FreeTrial.offered(by: monthly) == FreeTrial(count: 3, unit: .day) && FreeTrial.offered(by: yearly) == FreeTrial(count: 3, unit: .day))

        await store.purchase(yearly)
        await awaitPurchase(store, "yearly")
        #expect(store.state.kind == .trial)
        let trialEnd = try #require(store.state.accessUntil)
        try session.forceRenewalOfSubscription(productIdentifier: ids[1])
        await settle(store) { $0.state.kind == .active && ($0.state.accessUntil ?? .distantPast) > trialEnd }
        #expect(store.state.kind == .active)
        #expect(store.state.productID == ids[1])
        #expect((store.state.accessUntil ?? .distantPast) > trialEnd)
        #expect(store.state.renewalDate != nil, "auto-renew is still on")
        #expect(store.state.trialEnd == nil)
        expectUnlocked(store, "renewed")
    }

    @Test func failedPendingAndRestoredPurchases() async throws {
        let session = try await freshSession()
        defer { session.clearTransactions() }
        let id = "test.papertack.pro.monthly"
        let configuration = SubscriptionConfiguration(productIDs: [id], privacyURL: Self.legal.privacy, termsURL: Self.legal.terms)
        let store = SubscriptionStore(configuration: configuration)
        await store.start()
        let product = try #require(store.products.first)
        // The runtime maps injected userCancelled to unknown ASD error 907.
        // Normal PurchaseResult.userCancelled is covered by SubscriptionStateTests.
        try await session.setSimulatedError(.generic(.unknown), forAPI: .purchase)
        await store.purchase(product)
        #expect(store.message == L10n.proPurchaseError)
        #expect(!store.hasProAccess)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.askToBuyEnabled = true
        await store.purchase(product)
        #expect(store.message == L10n.proPending)
        #expect(!store.hasProAccess)
        expectLocked(store, "waiting for Ask to Buy")
        // The failed purchase can leave a transaction of its own: approve the one waiting.
        let waiting = session.allTransactions().filter { $0.pendingAskToBuyConfirmation }
        let transaction = try #require(waiting.last)
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        // Pro is granted by Transaction/Status.updates, without another purchase.
        let deadline = Date().addingTimeInterval(45)
        while !store.hasProAccess && Date() < deadline { try await Task.sleep(for: .milliseconds(250)) }
        #expect(store.hasProAccess)
        expectUnlocked(store, "Ask to Buy approved")
        await store.restore()
        #expect(store.hasProAccess)
        #expect(store.message == L10n.proRestored)

        // A store with nothing in memory, as after a relaunch: no Pro until
        // StoreKit says so, then Restore finds it. (The same local store holds
        // the purchase, so this is not restore on another device: sandbox.)
        let relaunched = SubscriptionStore(configuration: configuration)
        #expect(!relaunched.hasProAccess, "nothing persisted grants Pro")
        await relaunched.restore()
        #expect(relaunched.hasProAccess)
        #expect(relaunched.message == L10n.proRestored)
        expectUnlocked(relaunched, "restored")
    }

    @Test(arguments: [false, true])
    func billingRetryOnlyGrantsAccessDuringGrace(_ grace: Bool) async throws {
        let session = try await freshSession()
        session.shouldEnterBillingRetryOnRenewal = true
        session.billingGracePeriodIsEnabled = grace
        session.timeRate = .realTime
        defer { session.resetToDefaultState(); session.clearTransactions() }
        let id = "test.papertack.pro.monthly"
        let store = SubscriptionStore(configuration: .init(productIDs: [id], privacyURL: Self.legal.privacy, termsURL: Self.legal.terms))
        await store.start()
        let product = try #require(store.products.first)
        await store.purchase(product)
        await awaitPurchase(store, "monthly, billing grace \(grace)")
        #expect(store.hasProAccess)
        try session.forceRenewalOfSubscription(productIdentifier: id)
        await settle(store) { $0.state.kind == .billingIssue }
        #expect(store.state.kind == .billingIssue)
        #expect(store.hasProAccess == grace)
        if grace { expectUnlocked(store, "billing grace period") } else { expectLocked(store, "billing retry without grace") }
        // Resolving the billing issue (`resolveIssueForTransaction`) is not
        // tested here: in the Mac app the local store brought Pro back in only
        // 8 of 18 tries (2026-12-04). It is a sandbox check.
    }

    /// The owner's 3-day free trial (App Store Connect, 2026-12-15; the
    /// fixture matches it): the paywall knew only a free week, so it said
    /// nothing while the App Store would have given three days free. Offered
    /// at its own length now, and a purchase starts a trial with three days left.
    @Test func aThreeDayTrialIsOfferedAtItsLengthAndRunsThreeDays() async throws {
        let session = try await freshSession()
        defer { session.resetToDefaultState(); session.clearTransactions() }
        let ids = ["test.papertack.pro.monthly", "test.papertack.pro.yearly"]
        let store = SubscriptionStore(configuration: .init(productIDs: ids, privacyURL: Self.legal.privacy, termsURL: Self.legal.terms))
        await store.start()
        let yearly = try #require(store.products.first { $0.id == ids[1] })
        let trial = try #require(FreeTrial.offered(by: yearly), "no free trial read from a 3-day offer")
        #expect(trial == FreeTrial(count: 3, unit: .day))
        // Whether this reader may have the trial is asked before any purchase,
        // in `trialCancellationExpiryAndRefundUseVerifiedStoreKitState`: after
        // other tests in this process have bought trials, the local store still
        // answers no for the group, even after `resetToDefaultState()` and
        // `clearTransactions()` (QA 3, 2026-12-15).
        #expect(L10n.proTrialCTA(trial).contains("3"))
        await store.purchase(yearly)
        await awaitPurchase(store, "yearly, 3-day trial")
        #expect(store.state.kind == .trial)
        #expect(store.state.remainingDays() == 3)
    }

    /// The owner's TestFlight Pro, 2026-12-15: "Couldn't refresh subscription
    /// information" on Profile while Pro worked. A subscriber's card shows the
    /// plan whatever a refresh meets: a plan the App Store does not give, a
    /// status query that fails twice, a refresh whose caller goes away.
    @Test func aSubscribersCardShowsThePlanWhateverTheRefreshMeets() async throws {
        let session = try await freshSession()
        defer { session.resetToDefaultState(); session.clearTransactions() }
        // A third ID this store does not sell: one plan "missing".
        let ids = ["test.papertack.pro.monthly", "test.papertack.pro.yearly", "test.papertack.pro.missing"]
        let store = SubscriptionStore(configuration: .init(productIDs: ids, privacyURL: Self.legal.privacy, termsURL: Self.legal.terms))
        await store.start()
        #expect(store.products.count == 2)
        #expect(store.lastRefreshSucceeded, "two plans of three is still StoreKit's answer")
        let monthly = try #require(store.products.first { $0.id == ids[0] })
        await store.purchase(monthly)
        await awaitPurchase(store, "monthly, with a plan missing")
        #expect(store.hasProAccess)
        func card() -> ProfileCardContent {
            .of(hasLoaded: store.hasLoaded, record: store.refreshRecord, hasPlan: store.state.productID != nil)
        }
        #expect(card() == .plan)

        try await session.setSimulatedError(.generic(.networkError(URLError(.timedOut))), forAPI: .subscriptionStatus)
        await store.refresh()
        await store.refresh()
        #expect(store.hasProAccess, "a failed status query took Pro away")
        #expect(card() == .plan)
        #expect(store.message == nil, "a refresh failure was said under the plan")
        try await session.setSimulatedError(nil, forAPI: .subscriptionStatus)

        // Profile closed while it was refreshing: its task is cancelled.
        let caller = Task { await store.refresh() }
        caller.cancel()
        await caller.value
        #expect(store.hasProAccess && card() == .plan && store.message == nil)
    }

    /// Owner, 2026-12-10 (sold in every country): ads only where Pro can be
    /// bought. Product IDs in the build do not show that; the App Store must
    /// have offered the plans in this run of the app. The local store first
    /// refuses to load them, as with the network down, then gives them, then
    /// refuses again. A country where Pro is not sold cannot be made here:
    /// the test file sells its plans in every one.
    @Test func adsWaitForTheAppStoreToOfferPro() async throws {
        let session = try await freshSession()
        let installed = Ads.service
        let spy = SpyAdService()
        Ads.service = spy
        defer {
            Ads.service = installed
            session.storefront = "USA"
            session.resetToDefaultState()
            session.clearTransactions()
        }
        let ids = ["test.papertack.pro.monthly", "test.papertack.pro.yearly"]
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let store = SubscriptionStore(configuration: .init(productIDs: ids, privacyURL: Self.legal.privacy, termsURL: Self.legal.terms))
        await store.refresh()
        #expect(store.hasLoaded)
        #expect(store.configuration.canPurchase)
        #expect(store.products.isEmpty)
        // No plan on record and no answer yet: Profile says it could not
        // refresh; a refresh failure no longer writes the store's message.
        #expect(ProfileCardContent.of(hasLoaded: store.hasLoaded, record: store.refreshRecord,
                                      hasPlan: store.state.productID != nil) == .loadError)
        #expect(store.message == nil)
        #expect(!store.hasProAccess)
        #expect(!Ads.seesAds(store), "the plans did not load, so nobody here could buy their way out of an ad")
        Ads.exportFinished(store: store)
        #expect(spy.exports == 0)

        // The App Store answers: Pro can be bought here, and ads may come.
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await store.refresh()
        #expect(store.products.count == 2)
        #expect(store.proOffer.isOnSale)
        #expect(Ads.seesAds(store))
        Ads.exportFinished(store: store)
        #expect(spy.exports == 1)

        // The network goes again. The store asks every minute, and one ask
        // that fails must not take the ads away and bring them back.
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        await store.refresh()
        #expect(store.refreshRecord.failuresInARow == 1, "the plans loaded although the local store was told to refuse")
        // One failure after an answer: the answer (Free) stays on Profile.
        #expect(ProfileCardContent.of(hasLoaded: store.hasLoaded, record: store.refreshRecord,
                                      hasPlan: store.state.productID != nil) == .plan)
        #expect(Ads.seesAds(store), "ads went because one ask failed")

        // Another App Store, where the plans do not load: what the first
        // one sold says nothing about this one.
        session.storefront = "FRA"
        await settle(store) { !$0.proOffer.isOnSale }
        print("TEST storefront now \(await Storefront.current?.countryCode ?? "unknown"), offer \(store.proOffer)")
        #expect(!Ads.seesAds(store), "ads in an App Store that has not offered Pro")
    }

    private final class SpyAdService: AdService {
        var exports = 0
        var privacyChoicesRequired = false
        func banner() -> AnyView { AnyView(EmptyView()) }
        func exportFinished() { exports += 1 }
        func showPrivacyChoices() {}
    }

    /// A local test session with no transactions. After `clearTransactions()`
    /// the Mac app's StoreKit can keep answering from what it saw before, and
    /// a purchase made next was then missing from `Transaction.currentEntitlements`
    /// (2026-12-04). Syncing with the local store starts from what it holds.
    private func freshSession() async throws -> SKTestSession {
        let fixture = try #require(Bundle(for: SubscriptionTestBundle.self).url(forResource: "PaperTack", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: fixture)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        try? await AppStore.sync()
        return session
    }

    /// Waits for Pro through the store's own listeners (transaction and status
    /// updates), without asking it to refresh. In the Mac app a purchase can
    /// reach `Transaction.currentEntitlements` about half a second after
    /// `purchase()` returns; the listeners must bring it in well before the
    /// store's 60-second refresh.
    private func awaitPurchase(_ store: SubscriptionStore, _ when: String) async {
        let start = Date()
        while !store.hasProAccess && Date().timeIntervalSince(start) < 20 {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let elapsed = Date().timeIntervalSince(start)
        print("TEST purchase seen after \(String(format: "%.1f", elapsed)) s (\(when)): pro=\(store.hasProAccess) state=\(store.state.kind)")
        #expect(elapsed < 5, "Pro after \(elapsed) s: \(when)")
    }

    private func settle(_ store: SubscriptionStore, until ready: (SubscriptionStore) -> Bool) async {
        let deadline = Date().addingTimeInterval(45)
        while Date() < deadline {
            await store.refresh()
            if ready(store) { return }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// Pro on: every Pro feature is allowed, and no ad (nor the Mac's Pro card) shows.
    private func expectUnlocked(_ store: SubscriptionStore, _ when: Comment) {
        #expect(ProFeature.allCases.allSatisfy(store.allows), when)
        #expect(!Ads.seesAds(store), when)
    }

    /// Pro off: every Pro feature is refused by name, and ads show.
    private func expectLocked(_ store: SubscriptionStore, _ when: Comment) {
        #expect(!ProFeature.allCases.contains(where: store.allows), when)
        for feature in ProFeature.allCases {
            #expect(throws: ProAccessError.self, when) { try store.require(feature) }
        }
        #expect(Ads.seesAds(store), when)
    }
}
#endif
