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
    /// with every later refresh, Try Again included, joining it. The test
    /// drives the limit's clock itself, so nothing here depends on how busy
    /// the machine is (a full suite once took 8.2 s over the old version).
    @Test func aCallThatNeverReturnsEndsAsTimedOut() async {
        let stuck = StuckCall()
        let clock = TestClock()
        // Only for a limit that ignores this clock: the watch below ends, and
        // the test fails on `wasWaitedOn` rather than hanging.
        let safety = Task { try? await Task.sleep(for: .seconds(30)); await clock.stopWatching() }
        defer { safety.cancel() }
        let asked = Task {
            try await SubscriptionStore.answer(within: .seconds(20), sleep: { _ in await clock.sleep() }) {
                await stuck.wait()
                return 1
            }
        }
        await clock.waitUntilWaitedOn()
        #expect(await clock.wasWaitedOn, "the limit did not wait on the clock it was given")
        await clock.advance()
        // The call is still stuck: only the limit can have ended the wait.
        await #expect(throws: StoreKitTimedOut.self) { try await asked.value }
        #expect(String(describing: StoreKitTimedOut()) == "timed out")
        await stuck.release()
    }

    /// A call that answers in time is given its answer through the limit,
    /// on the test's clock (QA 3): the 20 s deadline is set and never
    /// reached, and moving the clock past it afterwards changes nothing.
    /// No real-time deadline: in a full suite the worker, which asks from
    /// the main actor, once waited more than 5 s for it.
    @Test func aCallThatAnswersInTimeIsGivenItsAnswer() async throws {
        let clock = TestClock()
        let answer = try await SubscriptionStore.answer(within: .seconds(20), sleep: { _ in await clock.sleep() }) { 7 }
        #expect(answer == 7)
        await clock.advance()
        #expect(answer == 7)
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

/// The time limit's clock, moved on by the test, not by the machine's.
private actor TestClock {
    private var sleepers: [CheckedContinuation<Void, Never>] = []
    private var watchers: [CheckedContinuation<Void, Never>] = []
    /// Something has waited on this clock.
    private(set) var wasWaitedOn = false

    func sleep() async {
        wasWaitedOn = true
        await withCheckedContinuation { sleeper in
            sleepers.append(sleeper)
            watchers.forEach { $0.resume() }
            watchers = []
        }
    }

    /// Returns once something is waiting on this clock.
    func waitUntilWaitedOn() async {
        guard sleepers.isEmpty else { return }
        await withCheckedContinuation { watchers.append($0) }
    }

    /// Every wait on this clock ends.
    func advance() {
        sleepers.forEach { $0.resume() }
        sleepers = []
    }

    /// Whoever waits for a sleeper stops waiting: for a limit that never
    /// uses this clock.
    func stopWatching() {
        watchers.forEach { $0.resume() }
        watchers = []
    }
}
