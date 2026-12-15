import Foundation
import Observation
import os
import PaperTackCore
import PaperTackStore
import PaperTackSync
import StoreKit

/// Public release inputs. Empty configuration is intentional: never invent a
/// product, a price, or a legal destination when App Store setup is incomplete.
struct SubscriptionConfiguration: Sendable {
    var productIDs: [String]
    var privacyURL: URL? = nil
    var termsURL: URL? = nil
    var supportURL: URL? = nil
    /// Set only by the debug launch argument below, for runs against Xcode's
    /// local StoreKit test products, which have no published legal pages.
    var isLocalTestStore = false
    var canPurchase: Bool { !productIDs.isEmpty && (isLocalTestStore || (privacyURL != nil && termsURL != nil)) }

    enum ReadError: Error, Equatable { case unreadable, missingLegalPages }

    static var bundled: Self { bundled(UserDefaults.standard) }

    /// The configuration this build sells with. A Release build always reads
    /// `Subscriptions.plist`, so the Free/Pro boundary is on wherever the App
    /// Store's plans load. A Debug build sells nothing unless asked (the PM,
    /// 2026-12-11): every UI test runs with the boundary off, as it always
    /// has. `-PaperTackDebugProProducts id1,id2` asks for Xcode's local test
    /// products; `-PaperTackDebugRealProducts YES` reads the real plist, for a
    /// sandbox try on a device. Nothing is simulated in either.
    static func bundled(_ defaults: UserDefaults) -> Self {
        #if DEBUG
        if let ids = defaults.string(forKey: "PaperTackDebugProProducts")?
            .split(separator: ",").map(String.init), !ids.isEmpty {
            return Self(productIDs: ids, isLocalTestStore: true)
        }
        guard defaults.bool(forKey: "PaperTackDebugRealProducts") else { return Self(productIDs: []) }
        #endif
        // A plist this build cannot use sells nothing rather than locking
        // features it cannot sell (the shipped file is checked by a test).
        guard let url = ResourceBundle.ui.url(forResource: "Subscriptions", withExtension: "plist"),
              let data = try? Data(contentsOf: url), let loaded = try? read(plist: data) else { return Self(productIDs: []) }
        return loaded
    }

    /// The one reading of `Subscriptions.plist`. Product IDs come only with
    /// both legal pages (privacy and terms, `https`, no placeholder host):
    /// Apple asks for both before a subscription is sold, and a build that
    /// locked features with nothing it could sell would be worse than one
    /// with no boundary.
    static func read(plist data: Data) throws -> Self {
        guard let values = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
            throw ReadError.unreadable
        }
        func link(_ key: String) -> URL? {
            guard let text = values[key] as? String, let url = URL(string: text),
                  url.scheme == "https", let host = url.host, !host.isEmpty,
                  !host.contains("example.") else { return nil }
            return url
        }
        let ids = (values["ProductIDs"] as? [String] ?? []).filter { !$0.isEmpty }
        let configuration = Self(productIDs: ids, privacyURL: link("PrivacyURL"), termsURL: link("TermsURL"), supportURL: link("SupportURL"))
        if !ids.isEmpty, configuration.privacyURL == nil || configuration.termsURL == nil { throw ReadError.missingLegalPages }
        return configuration
    }
}

struct ProSubscriptionState: Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case free, trial, active, canceled, expired, billingIssue }
    var kind: Kind = .free
    var productID: String? = nil
    var accessUntil: Date? = nil
    var renewalDate: Date? = nil
    var trialEnd: Date? = nil
    /// Pro kept while the App Store cannot be asked, past the expiry or trial
    /// end StoreKit last verified (`ProAccessDecision.offlineHold`).
    /// `accessUntil` is then the end of the hold.
    var isHeld = false

    func hasAccess(at date: Date = .now) -> Bool {
        guard kind != .free && kind != .expired, let accessUntil else { return false }
        return accessUntil > date
    }
    func displayKind(at date: Date = .now) -> Kind {
        if [.active, .trial, .canceled].contains(kind), !hasAccess(at: date) { return .expired }
        return kind
    }
    func remainingDays(at date: Date = .now) -> Int {
        max(0, Int(ceil(((trialEnd ?? accessUntil)?.timeIntervalSince(date) ?? 0) / 86_400)))
    }
}

/// What one refresh learned from StoreKit, before anything is decided.
struct ProStoreFacts: Equatable, Sendable {
    /// The latest verified transaction of a configured product, as StoreKit
    /// keeps it on the device: readable with no network.
    struct Verified: Equatable, Sendable {
        var productID: String
        var expiration: Date?
        var revoked: Bool
    }
    /// Verified, in date and not revoked (`Transaction.currentEntitlements`),
    /// with a billing-issue grace already known.
    var localEntitlements: [ProSubscriptionState]
    /// What StoreKit's status query said, when it ran for every configured
    /// group. Nil when it did not run: offline, plans not loaded, an error.
    var statusAnswer: [ProSubscriptionState]?
    var latestVerified: [Verified]
}

/// The last thing StoreKit said for certain: what its status query answered,
/// or a refund or revocation it reported. Kept between launches.
struct ProFirmAnswer: Codable, Equatable, Sendable {
    var kind: ProSubscriptionState.Kind
    var productID: String?
    var accessUntil: Date?
    var at: Date
}

/// Where the last firm answer is kept: the app's own preferences. Editing it
/// buys nothing lasting: a hold is measured from the expiry StoreKit
/// verified, never from what is saved here.
struct ProFirmAnswerStore {
    static let key = "PaperTackProFirmAnswer"
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load() -> ProFirmAnswer? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(ProFirmAnswer.self, from: $0) }
    }

    func save(_ answer: ProFirmAnswer) {
        if let data = try? JSONEncoder().encode(answer) { defaults.set(data, forKey: Self.key) }
    }
}

/// Who has Pro, from what one refresh learned (PM, 2026-12-12), for every
/// Pro feature:
/// - "Not entitled" is firm only when StoreKit's status query ran and said so.
/// - While StoreKit cannot answer, the last firm answer stands: a reader
///   whose subscription was going to renew keeps Pro for at most
///   `offlineHold` past the expiry or trial end StoreKit verified, so a
///   paying reader on a plane over their renewal date is not locked out,
///   and there is no lasting way round the boundary.
/// - A refund or revocation StoreKit reports is firm at once.
enum ProAccessDecision {
    static let offlineHold: TimeInterval = 7 * 86_400

    static func decide(_ facts: ProStoreFacts, lastFirm: ProFirmAnswer?, now: Date) -> (state: ProSubscriptionState, firm: ProFirmAnswer?) {
        var candidates = facts.localEntitlements
        for answered in facts.statusAnswer ?? [] {
            candidates.removeAll { $0.productID == answered.productID }
            candidates.append(answered)
        }
        // Historical transactions distinguish a lapsed subscriber from a new user.
        if candidates.isEmpty {
            candidates = facts.latestVerified.map { ProSubscriptionState(kind: .expired, productID: $0.productID, accessUntil: $0.expiration) }
        }
        let best = pick(candidates, now: now)
        if facts.statusAnswer != nil {
            return (best, ProFirmAnswer(kind: best.kind, productID: best.productID, accessUntil: best.accessUntil, at: now))
        }
        if best.hasAccess(at: now) { return (best, nil) }
        // The plan StoreKit last said the reader had, as it verified it on
        // the device. Only its own refund or revocation is news: another
        // plan's latest transaction can be a refund from long ago.
        if let last = lastFirm, last.kind == .active || last.kind == .trial,
           let verified = facts.latestVerified.first(where: { $0.productID == last.productID }) {
            if verified.revoked {
                return (ProSubscriptionState(kind: .expired, productID: verified.productID, accessUntil: verified.expiration),
                        ProFirmAnswer(kind: .expired, productID: verified.productID, accessUntil: verified.expiration, at: now))
            }
            if let end = verified.expiration, now < end.addingTimeInterval(offlineHold) {
                return (ProSubscriptionState(kind: last.kind, productID: last.productID, accessUntil: end.addingTimeInterval(offlineHold),
                                             trialEnd: last.kind == .trial ? end : nil, isHeld: true), nil)
            }
        }
        return (best, nil)
    }

    /// The candidate with access, else the one with the latest end.
    static func pick(_ candidates: [ProSubscriptionState], now: Date) -> ProSubscriptionState {
        candidates.sorted { a, b in
            if a.hasAccess(at: now) != b.hasAccess(at: now) { return a.hasAccess(at: now) }
            return (a.accessUntil ?? .distantPast) > (b.accessUntil ?? .distantPast)
        }.first ?? .init()
    }
}

/// A plan's free trial, as the App Store offers it to someone new to the
/// plan: its length, whatever App Store Connect sets (the owner set 3 days,
/// 2026-12-15, and the paywall knew only 7, so it said nothing while the App
/// Store would have given 3 days free). A paid introductory price is not a
/// free trial.
struct FreeTrial: Equatable, Sendable {
    enum Unit: String, Sendable { case day, week, month, year }
    var count: Int
    var unit: Unit

    init(count: Int, unit: Unit) {
        self.count = count
        self.unit = unit
    }

    /// The free trial an introductory offer is, or nil: a paid offer, or none.
    init?(paymentMode: Product.SubscriptionOffer.PaymentMode, unit: Product.SubscriptionPeriod.Unit, value: Int, periods: Int) {
        guard paymentMode == .freeTrial else { return nil }
        let total = value * max(periods, 1)
        guard total > 0 else { return nil }
        switch unit {
        case .day: self.init(count: total, unit: .day)
        case .week: self.init(count: total, unit: .week)
        case .month: self.init(count: total, unit: .month)
        case .year: self.init(count: total, unit: .year)
        @unknown default: return nil
        }
    }

    /// The free trial `product` offers new subscribers, if it offers one.
    static func offered(by product: Product) -> FreeTrial? {
        guard let offer = product.subscription?.introductoryOffer else { return nil }
        return FreeTrial(paymentMode: offer.paymentMode, unit: offer.period.unit, value: offer.period.value,
                         periods: offer.periodCount)
    }
}

/// How this run's refreshes have gone, for what Profile's Pro card says
/// (the owner's TestFlight testing, 2026-12-15: "Couldn't refresh
/// subscription information" over and over, Pro still working).
struct RefreshRecord: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        /// StoreKit's calls returned.
        case answered
        /// One of them threw.
        case failed
        /// Stopped before it was done: no answer, and nothing learned.
        case cancelled
    }

    /// The last refresh that finished got StoreKit's answer.
    private(set) var lastAnswered = false
    /// A refresh in this run got StoreKit's answer.
    private(set) var hasAnswered = false
    private(set) var failuresInARow = 0

    /// A refresh has started. Nothing changes until it finishes: the last
    /// answer stays on screen while StoreKit is asked again.
    mutating func begin() {}

    mutating func finish(_ outcome: Outcome) {
        switch outcome {
        case .answered:
            lastAnswered = true
            hasAnswered = true
            failuresInARow = 0
        case .failed:
            lastAnswered = false
            failuresInARow += 1
        case .cancelled:
            break
        }
    }

    /// Whether Profile says it could not refresh: only with no plan on
    /// record to show, after a failure, when StoreKit has not answered in
    /// this run or has now failed twice in a row.
    func showsLoadError(hasPlan: Bool) -> Bool {
        !hasPlan && failuresInARow > 0 && (!hasAnswered || failuresInARow >= 2)
    }
}

/// A StoreKit call that did not answer in time (`SubscriptionStore.answer`).
struct StoreKitTimedOut: Error, CustomStringConvertible {
    var description: String { "timed out" }
}

/// Resumes a continuation once: with whichever of a call and its time
/// limit gets there first.
private final class FirstAnswer<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, any Error>?

    init(_ continuation: CheckedContinuation<T, any Error>) { self.continuation = continuation }

    /// True when this was the first, and the continuation was resumed with it.
    @discardableResult func finish(_ result: Result<T, any Error>) -> Bool {
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        guard let waiting else { return false }
        waiting.resume(with: result)
        return true
    }
}

/// What Profile's Pro card shows.
enum ProfileCardContent: Equatable {
    case checking, loadError, plan

    static func of(hasLoaded: Bool, record: RefreshRecord, hasPlan: Bool) -> Self {
        guard hasLoaded else { return .checking }
        return record.showsLoadError(hasPlan: hasPlan) ? .loadError : .plan
    }
}

@MainActor @Observable
final class SubscriptionStore {
    static let shared = SubscriptionStore()
    private static let log = Logger(subsystem: "PaperTack", category: "subscription")
    let configuration: SubscriptionConfiguration
    private(set) var products: [Product] = []
    private(set) var eligibleTrialIDs: Set<String> = []
    private(set) var state = ProSubscriptionState()
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var isBusy = false
    /// How this run's refreshes have gone (`RefreshRecord`).
    private(set) var refreshRecord = RefreshRecord()
    var lastRefreshSucceeded: Bool { refreshRecord.lastAnswered }
    /// Whether the App Store has offered Pro's plans in this run of the app:
    /// what ads wait for (`ProOffer`, `Ads.seesAds`).
    private(set) var proOffer = ProOffer()
    @ObservationIgnored private var notebookMutationInProgress = false
    @ObservationIgnored private var notebookWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var refreshRequested = false
    @ObservationIgnored private var refreshWaiters: [CheckedContinuation<Void, Never>] = []
    var message: String?
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private let firmAnswers: ProFirmAnswerStore

    init(configuration: SubscriptionConfiguration = .bundled, firmAnswers: ProFirmAnswerStore = ProFirmAnswerStore()) {
        self.configuration = configuration
        self.firmAnswers = firmAnswers
    }
    deinit { updateTask?.cancel(); statusTask?.cancel(); refreshTask?.cancel() }

    var hasProAccess: Bool { state.hasAccess() }

    /// What iCloud sync may do (`CloudSyncController.setEntitlement`).
    var syncEntitlement: SyncEntitlement {
        .forSubscription(sellsPro: enforcesProBoundary, hasAnswered: hasLoaded, hasPro: hasProAccess,
                         billingProblem: state.kind == .billingIssue)
    }
    /// The existing pre-commercial build remains usable before product setup.
    /// Once IDs are supplied, only verified StoreKit access permits Pro work.
    var enforcesProBoundary: Bool { !configuration.productIDs.isEmpty }

    /// Every Pro check in the app goes through here. The feature is not used
    /// to decide yet (one subscription unlocks them all), but naming it is
    /// what lets the paywall say what was refused.
    func allows(_ feature: ProFeature) -> Bool { !enforcesProBoundary || hasProAccess }

    func require(_ feature: ProFeature) throws {
        guard allows(feature) else { throw ProAccessError.required(feature) }
    }


    /// Serializes quota checks and writes across windows sharing this service.
    func withNotebookAllowance<T>(in library: LibraryStore, additional: Int,
                                  operation: () async throws -> T) async throws -> T {
        if notebookMutationInProgress {
            await withCheckedContinuation { notebookWaiters.append($0) }
        } else { notebookMutationInProgress = true }
        defer {
            if notebookWaiters.isEmpty { notebookMutationInProgress = false }
            else { notebookWaiters.removeFirst().resume() }
        }
        try Task.checkCancellation()
        if !allows(.notebooks) && additional > 0 {
            let count = try await library.items(in: .all).filter { $0.item.kind == .notebook }.count
            guard count + additional <= ProFeature.freeNotebookAllowance else { throw ProAccessError.required(.notebooks) }
        }
        return try await operation()
    }

    func start() async {
        if updateTask == nil {
            updateTask = Task { [weak self] in
                for await result in Transaction.updates {
                    guard !Task.isCancelled else { return }
                    guard let self else { return }
                    if case .verified(let transaction) = result,
                       self.configuration.productIDs.contains(transaction.productID) {
                        await self.refresh()
                        await transaction.finish()
                    }
                }
            }
            statusTask = Task { [weak self] in
                for await _ in Product.SubscriptionInfo.Status.updates {
                    guard !Task.isCancelled else { return }
                    await self?.refresh()
                }
            }
            refreshTask = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                    await self?.refresh()
                }
            }
        }
        await refresh()
    }

    /// Join an in-flight request and force a fresh pass before releasing callers.
    /// A purchase that arrives while products are loading cannot be discarded.
    func refresh() async {
        if isLoading {
            refreshRequested = true
            await withCheckedContinuation { refreshWaiters.append($0) }
            return
        }
        isLoading = true
        repeat {
            refreshRequested = false
            refreshRecord.begin()
            // The store's own task: a view that closes, taking its task with
            // it, cancels nothing StoreKit is doing for everyone.
            let outcome = await Task { await self.refreshSnapshot() }.value
            refreshRecord.finish(outcome)
            if outcome != .cancelled { hasLoaded = true }
        } while refreshRequested
        isLoading = false
        let waiters = refreshWaiters
        refreshWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    private func refreshSnapshot() async -> RefreshRecord.Outcome {
        let ids = configuration.productIDs
        guard !ids.isEmpty else { state = .init(); return .answered }
        var failure: (any Error)?
        /// Which StoreKit call a failure came from, for the log.
        var step = "products"
        var candidates: [ProSubscriptionState] = []
        // What StoreKit's status query said, kept only if it ran for every group.
        var answered: [ProSubscriptionState] = []
        var statusRan = false
        // The plans the App Store gives on this pass: none if it does not answer.
        var plansLoaded = 0
        // Verified current entitlements work even if fetching storefront products fails.
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, ids.contains(t.productID), !t.isUpgraded,
               t.revocationDate == nil, let end = t.expirationDate {
                if end > .now {
                    candidates.append(.init(kind: isTrial(t) ? .trial : .active,
                                            productID: t.productID, accessUntil: end, trialEnd: isTrial(t) ? end : nil))
                } else if state.kind == .billingIssue, state.productID == t.productID, state.hasAccess() {
                    // StoreKit still reports this verified current entitlement.
                    // Retain its previously verified grace deadline if storefront
                    // loading fails; a successful status query below supersedes it.
                    candidates.append(state)
                }
            }
        }
        // Stopped while reading what the device holds: decide nothing on half of it.
        if Task.isCancelled { return .cancelled }
        do {
            products = try await Self.answer(within: Self.storeKitLimit) { try await Product.products(for: ids) }.filter { product in
                guard product.type == .autoRenewable, let period = product.subscription?.subscriptionPeriod else { return false }
                return period.value == 1 && (period.unit == .month || period.unit == .year)
            }.sorted { $0.subscription!.subscriptionPeriod.unit == .month && $1.subscription!.subscriptionPeriod.unit == .year }
            plansLoaded = products.count
            var eligibility = Set<String>()
            var checkedGroups = Set<String>()
            for product in products {
                guard let subscription = product.subscription else { continue }
                if FreeTrial.offered(by: product) != nil, await subscription.isEligibleForIntroOffer {
                    eligibility.insert(product.id)
                }
                guard checkedGroups.insert(subscription.subscriptionGroupID).inserted else { continue }
                step = "status"
                let statuses = try await Self.answer(within: Self.storeKitLimit) { try await subscription.status }
                for status in statuses {
                    guard case .verified(let t) = status.transaction,
                          case .verified(let renewal) = status.renewalInfo,
                          ids.contains(t.productID), !t.isUpgraded else { continue }
                    let kind: ProSubscriptionState.Kind
                    var accessUntil: Date?
                    switch status.state {
                    case .subscribed where t.revocationDate == nil:
                        kind = !renewal.willAutoRenew ? .canceled : (isTrial(t) ? .trial : .active)
                        accessUntil = t.expirationDate
                    case .inGracePeriod where t.revocationDate == nil:
                        kind = .billingIssue; accessUntil = renewal.gracePeriodExpirationDate
                    case .inBillingRetryPeriod: kind = .billingIssue
                    default: kind = .expired
                    }
                    answered.append(.init(kind: kind, productID: t.productID, accessUntil: accessUntil,
                                          renewalDate: renewal.willAutoRenew ? renewal.renewalDate : nil,
                                          trialEnd: isTrial(t) ? t.expirationDate : nil))
                }
            }
            // An answer from StoreKit's servers for every group asked.
            statusRan = !checkedGroups.isEmpty
            eligibleTrialIDs = eligibility
            if message == L10n.proLoadError { message = nil }
        } catch {
            // Our own refresh stopped: no answer, and nothing is decided. A
            // cancellation StoreKit throws while we were not stopped is a
            // failure like any other, decided from what the device holds.
            if Task.isCancelled { return .cancelled }
            // Said on Profile's card only when there is nothing verified to
            // show (`RefreshRecord`); which call failed goes to the log.
            failure = error
            eligibleTrialIDs = []
        }
        // What ads wait for (owner, 2026-12-10): Pro on sale in this person's
        // App Store, shown by plans that loaded, not by IDs in the build.
        let storefront = await Storefront.current?.countryCode
        proOffer.record(plans: plansLoaded, storefront: storefront)
        // What StoreKit verified last for each product, kept on the device.
        var latest: [ProStoreFacts.Verified] = []
        for id in ids {
            if case .verified(let t) = await Transaction.latest(for: id), !t.isUpgraded {
                latest.append(.init(productID: id, expiration: t.expirationDate, revoked: t.revocationDate != nil))
            }
        }
        let facts = ProStoreFacts(localEntitlements: candidates, statusAnswer: statusRan ? answered : nil, latestVerified: latest)
        let (decided, firm) = ProAccessDecision.decide(facts, lastFirm: firmAnswers.load(), now: .now)
        if Task.isCancelled { return .cancelled }
        if let firm { firmAnswers.save(firm) }
        state = decided
        // On the device's log, in every build, with no account values: what
        // each refresh met (Console, subsystem PaperTack, category subscription).
        let summary = "plans \(plansLoaded)/\(Set(ids).count), statuses \(statusRan ? String(answered.count) : "not asked"), "
            + "on the device \(candidates.count), decided \(decided.kind.rawValue); trials: "
            + products.map { product in
                let trial = FreeTrial.offered(by: product).map { "\($0.count) \($0.unit.rawValue)" } ?? "none"
                return "\(product.subscription?.subscriptionPeriod.unit == .year ? "yearly" : "monthly") offered \(trial), eligible \(eligibleTrialIDs.contains(product.id) ? "yes" : "no")"
            }.joined(separator: ", ")
        if let failure {
            Self.log.error("refresh failed at \(step, privacy: .public): \(String(describing: failure), privacy: .public); \(summary, privacy: .public)")
        } else {
            Self.log.info("refresh answered: \(summary, privacy: .public)")
        }
        return Self.outcome(plansAsked: Set(ids).count, plansLoaded: plansLoaded, error: failure, wasCancelled: Task.isCancelled)
    }

    /// How long one StoreKit call may take before the refresh gives up on it.
    static let storeKitLimit: Duration = .seconds(20)

    /// `call`'s answer, or `StoreKitTimedOut` after `limit` (the PM,
    /// 2026-12-15): a call that never returns ends the refresh's wait for
    /// it, rather than leaving the refresh in flight for good with every
    /// later one, Try Again included, joining it. The call is cancelled
    /// and left behind, not waited for.
    /// The limit counts from the moment of asking: time the call spends
    /// waiting for a busy main actor, where it is made, counts against it
    /// (QA 3). `sleep` is what the limit waits with: the clock's own in the
    /// app, one a test drives in its tests, so they hold however busy the
    /// machine is.
    nonisolated static func answer<T: Sendable>(within limit: Duration,
                                                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                                                _ call: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let first = FirstAnswer(continuation)
            // StoreKit is asked from the main actor, as it always was here.
            let worker = Task { @MainActor in
                do { first.finish(.success(try await call())) } catch { first.finish(.failure(error)) }
            }
            Task {
                try? await sleep(limit)
                if first.finish(.failure(StoreKitTimedOut())) { worker.cancel() }
            }
        }
    }

    /// What one refresh came to.
    /// StoreKit's calls returning is an answer, whether or not every plan
    /// came back (the paywall shows what did). The refresh being stopped is
    /// no answer; an error StoreKit gives, a cancellation of its own included,
    /// is a failure.
    nonisolated static func outcome(plansAsked: Int, plansLoaded: Int, error: (any Error)?,
                                    wasCancelled: Bool = false) -> RefreshRecord.Outcome {
        if wasCancelled { return .cancelled }
        return error == nil ? .answered : .failed
    }

    private func isTrial(_ transaction: Transaction) -> Bool {
        if #available(iOS 17.2, macOS 14.2, *) {
            return transaction.offer?.type == .introductory && transaction.offer?.paymentMode == .freeTrial
        } else {
            return transaction.offerType == .introductory && transaction.offerPaymentModeStringRepresentation == "FREE_TRIAL"
        }
    }

    func purchase(_ product: Product) async {
        guard !isBusy, configuration.canPurchase, configuration.productIDs.contains(product.id) else { return }
        isBusy = true; message = nil
        defer { isBusy = false }
        do {
            await handlePurchaseResult(try await product.purchase())
        } catch StoreKitError.userCancelled {
            // Dismissing Apple’s purchase flow is not an error.
        } catch { message = L10n.proPurchaseError }
    }

    func handlePurchaseResult(_ result: Product.PurchaseResult) async {
        switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { message = L10n.proVerificationError; return }
                await refresh()
                await transaction.finish()
            case .pending: message = L10n.proPending
            case .userCancelled: break
            @unknown default: message = L10n.proPurchaseError
            }
    }

    func restore() async {
        guard !isBusy else { return }
        guard !configuration.productIDs.isEmpty else { message = L10n.proUnavailable; return }
        isBusy = true; message = nil
        defer { isBusy = false }
        do {
            try await AppStore.sync()
            await refresh()
            message = hasProAccess ? L10n.proRestored : (lastRefreshSucceeded ? L10n.proNothingToRestore : L10n.proLoadError)
        } catch StoreKitError.userCancelled {
        } catch { message = L10n.proRestoreError }
    }
}

enum ProAccessError: LocalizedError {
    case required(ProFeature)
    var feature: ProFeature { switch self { case .required(let feature): feature } }
    var errorDescription: String? { L10n.proFeatureLocked(feature.title) }
}
