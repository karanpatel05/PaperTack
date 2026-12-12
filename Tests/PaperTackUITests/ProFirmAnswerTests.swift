import Foundation
import Testing
@testable import PaperTackUI

/// What a refresh of the subscription store decides from what StoreKit told
/// it (`ProAccessDecision`), for every Pro feature (PM, 2026-12-12):
/// - "not entitled" is firm only when StoreKit's status query ran and said so;
/// - while StoreKit cannot answer, the last firm answer is kept, for at most
///   seven days past the expiry or trial end StoreKit last verified;
/// - a refund or revocation StoreKit reports is firm at once.
@Suite struct ProFirmAnswerTests {
    private let monthly = "monthly"
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func days(_ count: Double) -> TimeInterval { count * 86_400 }

    /// What StoreKit verified for the product, kept on the device.
    private func latest(expiring end: Date, revoked: Bool = false) -> ProStoreFacts.Verified {
        ProStoreFacts.Verified(productID: monthly, expiration: end, revoked: revoked)
    }

    /// The last firm answer: the status query said this.
    private func firm(_ kind: ProSubscriptionState.Kind, until end: Date) -> ProFirmAnswer {
        ProFirmAnswer(kind: kind, productID: monthly, accessUntil: end, at: end.addingTimeInterval(-days(20)))
    }

    @Test func aPayingReaderOfflineOverTheirRenewalDateKeepsPro() {
        let renewal = now.addingTimeInterval(-days(2))
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: renewal)])
        let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: firm(.active, until: renewal), now: now)
        #expect(state.hasAccess(at: now))
        #expect(state.isHeld)
        #expect(state.accessUntil == renewal.addingTimeInterval(days(7)))
        #expect(newFirm == nil, "a hold is not a new firm answer")
    }

    @Test func theHoldEndsSevenDaysPastTheExpiry() {
        let renewal = now.addingTimeInterval(-days(7) - 60)
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: renewal)])
        let (state, _) = ProAccessDecision.decide(facts, lastFirm: firm(.active, until: renewal), now: now)
        #expect(!state.hasAccess(at: now))
        #expect(!state.isHeld)
    }

    @Test func aTrialThatWouldConvertIsHeldOverItsEnd() {
        let trialEnd = now.addingTimeInterval(-days(1))
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: trialEnd)])
        let (state, _) = ProAccessDecision.decide(facts, lastFirm: firm(.trial, until: trialEnd), now: now)
        #expect(state.hasAccess(at: now) && state.isHeld)
    }

    @Test func aFirmLapseIsKeptWhileStoreKitCannotAnswer() {
        let end = now.addingTimeInterval(-days(1))
        // Online: the status query ran and said expired.
        let online = ProStoreFacts(localEntitlements: [], statusAnswer: [ProSubscriptionState(kind: .expired, productID: monthly, accessUntil: end)],
                                   latestVerified: [latest(expiring: end)])
        let (lapsed, lapseFirm) = ProAccessDecision.decide(online, lastFirm: firm(.active, until: end), now: now)
        #expect(!lapsed.hasAccess(at: now))
        #expect(lapseFirm?.kind == .expired)

        // Then offline, inside the seven days: no hold, the firm answer stands.
        let offline = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: end)])
        let (state, _) = ProAccessDecision.decide(offline, lastFirm: lapseFirm, now: now.addingTimeInterval(60))
        #expect(!state.hasAccess(at: now.addingTimeInterval(60)))
        #expect(!state.isHeld)
    }

    @Test func aRefundIsFirmAtOnceEvenOffline() {
        let renewal = now.addingTimeInterval(-days(1))
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: renewal, revoked: true)])
        let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: firm(.active, until: renewal), now: now)
        #expect(!state.hasAccess(at: now))
        #expect(!state.isHeld)
        #expect(newFirm?.kind == .expired, "a revocation StoreKit reports is a firm answer")
    }

    @Test func aRefundInsideThePaidPeriodIsFirmAtOnce() {
        // StoreKit drops a revoked transaction from the current entitlements.
        let end = now.addingTimeInterval(days(20))
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: end, revoked: true)])
        let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: firm(.active, until: end), now: now)
        #expect(!state.hasAccess(at: now))
        #expect(newFirm?.kind == .expired)
    }

    /// A refund of a plan the reader left long ago is not news about the
    /// plan they have now (QA 3's case on `75ee6de`): StoreKit's latest
    /// transaction for the old plan stays the refunded one.
    @Test func aRefundLongAgoOnAnotherPlanDoesNotEndTheHold() {
        let renewal = now.addingTimeInterval(-days(2))
        let oldRefund = ProStoreFacts.Verified(productID: "monthly", expiration: now.addingTimeInterval(-days(200)), revoked: true)
        let yearly = ProStoreFacts.Verified(productID: "yearly", expiration: renewal, revoked: false)
        let held = ProFirmAnswer(kind: .active, productID: "yearly", accessUntil: renewal, at: renewal.addingTimeInterval(-days(20)))
        for order in [[oldRefund, yearly], [yearly, oldRefund]] {
            let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: order)
            let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: held, now: now)
            #expect(state.hasAccess(at: now) && state.isHeld && state.productID == "yearly")
            #expect(state.accessUntil == renewal.addingTimeInterval(days(7)))
            #expect(newFirm == nil, "an old refund on another plan is not a firm answer")
        }
    }

    /// The narrowing must not go too far (QA 3): a refund of the plan the
    /// hold is for is firm at once, wherever it is listed.
    @Test func aRefundOfTheHeldPlanIsFirmWhereverItIsListed() {
        let renewal = now.addingTimeInterval(-days(2))
        let otherPlan = ProStoreFacts.Verified(productID: "monthly", expiration: now.addingTimeInterval(-days(200)), revoked: false)
        let refunded = ProStoreFacts.Verified(productID: "yearly", expiration: renewal, revoked: true)
        let held = ProFirmAnswer(kind: .active, productID: "yearly", accessUntil: renewal, at: renewal.addingTimeInterval(-days(20)))
        for order in [[otherPlan, refunded], [refunded, otherPlan]] {
            let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: order)
            let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: held, now: now)
            #expect(!state.hasAccess(at: now) && !state.isHeld)
            #expect(newFirm?.kind == .expired && newFirm?.productID == "yearly")
        }
    }

    @Test func aCancelledSubscriptionIsNotHeld() {
        let end = now.addingTimeInterval(-days(1))
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: end)])
        let (state, _) = ProAccessDecision.decide(facts, lastFirm: firm(.canceled, until: end), now: now)
        #expect(!state.hasAccess(at: now), "it was not going to renew")
    }

    @Test func withoutAFirmAnswerNothingIsHeld() {
        let end = now.addingTimeInterval(-days(1))
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: end)])
        let (state, _) = ProAccessDecision.decide(facts, lastFirm: nil, now: now)
        #expect(!state.hasAccess(at: now))
    }

    @Test func theHoldIsMeasuredFromWhatStoreKitVerifiedNotFromWhatWasSaved() {
        // A saved answer edited to a far date buys nothing past the verified expiry.
        let verified = now.addingTimeInterval(-days(10))
        let edited = ProFirmAnswer(kind: .active, productID: monthly, accessUntil: .distantFuture, at: now)
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [latest(expiring: verified)])
        let (state, _) = ProAccessDecision.decide(facts, lastFirm: edited, now: now)
        #expect(!state.hasAccess(at: now))
        // And with nothing verified on the device, nothing is held.
        let none = ProStoreFacts(localEntitlements: [], statusAnswer: nil, latestVerified: [])
        #expect(!ProAccessDecision.decide(none, lastFirm: edited, now: now).state.hasAccess(at: now))
    }

    @Test func anInDateEntitlementOnTheDeviceKeepsProOfflineAsBefore() {
        let end = now.addingTimeInterval(days(10))
        let local = ProSubscriptionState(kind: .active, productID: monthly, accessUntil: end)
        let facts = ProStoreFacts(localEntitlements: [local], statusAnswer: nil, latestVerified: [latest(expiring: end)])
        let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: nil, now: now)
        #expect(state == local)
        #expect(newFirm == nil, "only the status query gives a firm answer")
    }

    @Test func theStatusQueryAnswersFirmlyAndOverridesTheDevice() {
        let end = now.addingTimeInterval(days(10))
        let local = ProSubscriptionState(kind: .active, productID: monthly, accessUntil: end)
        let answered = ProSubscriptionState(kind: .canceled, productID: monthly, accessUntil: end)
        let facts = ProStoreFacts(localEntitlements: [local], statusAnswer: [answered], latestVerified: [latest(expiring: end)])
        let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: nil, now: now)
        #expect(state == answered)
        #expect(newFirm == ProFirmAnswer(kind: .canceled, productID: monthly, accessUntil: end, at: now))
    }

    @Test func aNewcomerIsFreeAndFirmlySoOnceTheStatusQueryRan() {
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: [], latestVerified: [])
        let (state, newFirm) = ProAccessDecision.decide(facts, lastFirm: nil, now: now)
        #expect(state.kind == .free && !state.hasAccess(at: now))
        #expect(newFirm?.kind == .free)
    }

    @Test func theFirmAnswerIsKeptBetweenLaunches() throws {
        let defaults = try #require(UserDefaults(suiteName: "ProFirmAnswerTests-\(UUID().uuidString)"))
        let store = ProFirmAnswerStore(defaults: defaults)
        #expect(store.load() == nil)
        let answer = ProFirmAnswer(kind: .trial, productID: monthly, accessUntil: now, at: now)
        store.save(answer)
        #expect(ProFirmAnswerStore(defaults: defaults).load() == answer)
    }
}
