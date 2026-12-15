import Foundation
import Testing
@testable import PaperTackUI

/// What Profile's Pro card says while the subscription is refreshed (the
/// owner's TestFlight testing, 2026-12-15: "Couldn't refresh subscription
/// information" over and over on iPhone and iPad, with Pro still working).
/// A refresh in flight, a cancelled one, or one with a plan missing is not a
/// failure; the plan on record is shown whenever there is one; the error is
/// said only when there is nothing verified to show and StoreKit has not
/// answered in this run, or failed twice in a row.
@Suite struct SubscriptionRefreshTests {
    private struct Failed: Error {}

    @Test func aRefreshInFlightKeepsTheLastAnswer() {
        var record = RefreshRecord()
        record.finish(.answered)
        record.begin()
        #expect(!record.showsLoadError(hasPlan: false))
        #expect(record.lastAnswered)
    }

    @Test func aCancelledRefreshChangesNothing() {
        var record = RefreshRecord()
        record.finish(.answered)
        record.begin()
        record.finish(.cancelled)
        #expect(record.lastAnswered && record.failuresInARow == 0)
        #expect(!record.showsLoadError(hasPlan: false))
        // And before any answer: no error from a cancellation alone.
        var fresh = RefreshRecord()
        fresh.begin()
        fresh.finish(.cancelled)
        #expect(!fresh.showsLoadError(hasPlan: false))
    }

    /// One failure after a good answer keeps that answer on screen; two in a
    /// row are said.
    @Test func oneFailureAfterAnAnswerIsNotSaidTwoAre() {
        var record = RefreshRecord()
        record.finish(.answered)
        record.finish(.failed)
        #expect(!record.showsLoadError(hasPlan: false))
        record.finish(.failed)
        #expect(record.showsLoadError(hasPlan: false))
        record.finish(.answered)
        #expect(!record.showsLoadError(hasPlan: false))
    }

    @Test func noAnswerYetAndAFailureIsSaid() {
        var record = RefreshRecord()
        record.finish(.failed)
        #expect(record.showsLoadError(hasPlan: false))
    }

    /// A subscriber's plan is verified on the device: it is shown, never the
    /// error, however the network calls went.
    @Test func aSubscriberIsShownTheirPlanNeverTheError() {
        var record = RefreshRecord()
        record.finish(.failed)
        record.finish(.failed)
        #expect(!record.showsLoadError(hasPlan: true))
        #expect(ProfileCardContent.of(hasLoaded: true, record: record, hasPlan: true) == .plan)
    }

    /// The App Store gave one plan of two: StoreKit still answered, so a
    /// subscriber's card shows the plan and a free user's shows Free.
    @Test func aRefreshWithOnePlanMissingIsAnswered() {
        let outcome = SubscriptionStore.outcome(plansAsked: 2, plansLoaded: 1, error: nil)
        #expect(outcome == .answered)
        var record = RefreshRecord()
        record.finish(outcome)
        #expect(ProfileCardContent.of(hasLoaded: true, record: record, hasPlan: true) == .plan)
        #expect(ProfileCardContent.of(hasLoaded: true, record: record, hasPlan: false) == .plan)
    }

    /// The refresh being stopped is no answer. An error StoreKit gives, even a
    /// cancellation of its own while the refresh was not stopped, is a failure,
    /// decided from what the device holds.
    @Test func aCancellationIsNoAnswerAndAnErrorIsAFailure() {
        #expect(SubscriptionStore.outcome(plansAsked: 2, plansLoaded: 0, error: CancellationError(), wasCancelled: true) == .cancelled)
        #expect(SubscriptionStore.outcome(plansAsked: 2, plansLoaded: 0, error: CancellationError()) == .failed)
        #expect(SubscriptionStore.outcome(plansAsked: 2, plansLoaded: 0, error: Failed()) == .failed)
        #expect(SubscriptionStore.outcome(plansAsked: 2, plansLoaded: 2, error: nil) == .answered)
    }

    /// A StoreKit call that never returns (the PM, 2026-12-15): the refresh
    /// gives up on it as "timed out" rather than staying in flight for good,
    /// with every later refresh, Try Again included, joining it. The call here
    /// is let go after two seconds only so that a missing limit ends the test.
    @Test func aCallThatNeverReturnsEndsAsTimedOut() async {
        let stuck = StuckCall()
        let letGo = Task { try? await Task.sleep(for: .seconds(2)); await stuck.release() }
        defer { letGo.cancel() }
        let started = ContinuousClock.now
        await #expect(throws: StoreKitTimedOut.self) {
            try await SubscriptionStore.answer(within: .milliseconds(100)) { await stuck.wait(); return 1 }
        }
        #expect(ContinuousClock.now - started < .seconds(1))
        #expect(String(describing: StoreKitTimedOut()) == "timed out")
        await stuck.release()
        // A call that answers in time is given its answer.
        let quick = try? await SubscriptionStore.answer(within: .seconds(5)) { 7 }
        #expect(quick == 7)
    }

    @Test func theCardChecksFirstThenShowsThePlanOrTheError() {
        #expect(ProfileCardContent.of(hasLoaded: false, record: RefreshRecord(), hasPlan: false) == .checking)
        var failed = RefreshRecord()
        failed.finish(.failed)
        #expect(ProfileCardContent.of(hasLoaded: true, record: failed, hasPlan: false) == .loadError)
    }

    /// Never bought: the status query answers with nothing, and the reader is
    /// Free, not "couldn't refresh".
    @Test func anEmptyStatusAnswerIsFree() {
        let facts = ProStoreFacts(localEntitlements: [], statusAnswer: [], latestVerified: [])
        let (state, firm) = ProAccessDecision.decide(facts, lastFirm: nil, now: .now)
        #expect(state.kind == .free && state.productID == nil && firm?.kind == .free)
        var record = RefreshRecord()
        record.finish(SubscriptionStore.outcome(plansAsked: 2, plansLoaded: 2, error: nil))
        #expect(ProfileCardContent.of(hasLoaded: true, record: record, hasPlan: state.productID != nil) == .plan)
    }
}

/// A call that does not return until released.
private actor StuckCall {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async { await withCheckedContinuation { waiting.append($0) } }
    func release() {
        waiting.forEach { $0.resume() }
        waiting = []
    }
}
