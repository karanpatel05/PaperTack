import StoreKit
import SwiftUI

struct ProPaywallView: View {
    @Bindable var store: SubscriptionStore
    /// The feature whose refusal opened this screen, if one did.
    var feature: ProFeature? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedID: String?

    /// "No ads" leads the list only where this build has ads to take away: an
    /// iPhone or iPad with an ad service installed. Never on the Mac, which
    /// has none, nor in the iPad build running on a Mac.
    @MainActor static var listsNoAds: Bool { Ads.service != nil }

    private var selected: Product? {
        let chosen = selectedID ?? Self.defaultPlanID(store.products.map { (id: $0.id, isAnnual: $0.isAnnual) }, eligibleForTrial: store.eligibleTrialIDs)
        return store.products.first { $0.id == chosen } ?? store.products.first
    }

    /// The plan selected when the paywall opens: the yearly one, whether
    /// or not this reader can have its free week (owner, 2026-12-12:
    /// "Yearly"); the billing line then says its price. The cards keep their
    /// order (Monthly, then Yearly); only the selection is chosen here.
    static func defaultPlanID(_ plans: [(id: String, isAnnual: Bool)], eligibleForTrial: Set<String>) -> String? {
        plans.first { $0.isAnnual }?.id ?? plans.first?.id
    }
    /// The selected plan's free trial, when this reader can have it: its
    /// length is the App Store's, whatever App Store Connect sets.
    private var trial: FreeTrial? {
        selected.flatMap { store.eligibleTrialIDs.contains($0.id) ? FreeTrial.offered(by: $0) : nil }
    }

    /// At the ordinary text sizes the plans, the billing line and the
    /// button stay at the foot of the sheet while the list above scrolls
    /// (QA 3, 2026-12-11: the list filled the sheet and no way to buy was in
    /// sight until the reader had scrolled past all of it). At the
    /// accessibility sizes they would fill the sheet: there they scroll with
    /// the rest, and the scroll bar shows on opening that there is more.
    private var pinsPlans: Bool { !typeSize.isAccessibilitySize }

    /// The height the list has on screen (the scroll area less the bar and
    /// the pinned foot), and the header's: measured, nil until laid out.
    @State private var room: CGFloat?
    @State private var headerHeight: CGFloat = 0
    /// About three rows of the list at the reader's text size.
    @ScaledMetric(relativeTo: .body) private var threeRows: CGFloat = 150

    /// The art only where it leaves room for the headline and at least three
    /// rows of the list above the pinned plans (PM, 2026-12-12: on the iPad's
    /// sheet and on phones it pushed the whole list out of sight). Never at
    /// the accessibility sizes (`docs/CLEAN_NATIVE_DESIGN.md`).
    private var showsArt: Bool {
        guard !typeSize.isAccessibilitySize else { return false }
        guard pinsPlans else { return true }
        guard let room else { return false }
        return room >= 24 + 175 + 24 + headerHeight + 24 + threeRows
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    VStack(alignment: .leading, spacing: 16) {
                        if Self.listsNoAds { benefit(L10n.proFeatureNoAds, "nosign", id: "noAds") }
                        ForEach(ProFeature.listed) { benefit($0.title, $0.symbol, id: $0.rawValue) }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(20).modifier(PremiumCard())
                    if !pinsPlans { purchase }
                    VStack(spacing: 12) {
                        Button { dismiss() } label: { TapTargetText(L10n.proContinueFree) }
                            .frame(minHeight: 44).accessibilityIdentifier("pro-continue-free")
                        Text(L10n.proFreeDetail).font(.app(.footnote)).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
                    }
                    SubscriptionLinks(store: store)
                }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height - $0.safeAreaInsets.top - $0.safeAreaInsets.bottom } action: { room = $0 }
            .scrollIndicatorsFlash(onAppear: true)
            .safeAreaInset(edge: .bottom, spacing: 0) { if pinsPlans { pinnedPurchase } }
            .background(Theme.libraryBackground)
            .navigationTitle(L10n.proTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.proClose, systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("pro-close")
                }
            }
        }
        .tint(Theme.accent)
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 560, minHeight: 560, idealHeight: 740)
        #endif
        .modifier(TallSheetOnPad())
        .task { await store.start() }
        .onChange(of: store.hasProAccess) { _, access in if access { dismiss() } }
        .accessibilityIdentifier("pro-paywall")
    }

    @ViewBuilder private var header: some View {
        if showsArt { ProPaperIllustration().accessibilityHidden(true) }
        VStack(spacing: 8) {
            Text(L10n.proHeadline).font(.app(.largeTitle, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(L10n.proSubtitle).foregroundStyle(Theme.secondaryText)
            if let feature {
                Label(L10n.proFeatureLocked(feature.title), systemImage: "lock.fill")
                    .font(.app(.callout, weight: .semibold)).foregroundStyle(Theme.accent)
                    .padding(.top, 4).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("pro-locked-feature").accessibilityValue(feature.rawValue)
            }
        }.multilineTextAlignment(.center)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
    }

    /// The foot of the sheet: the purchase on the sheet's own background,
    /// with a hairline above it that the list scrolls under.
    private var pinnedPurchase: some View {
        VStack(spacing: 12) { purchase }
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 10)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .background(Theme.libraryBackground)
            .overlay(alignment: .top) { Divider() }
    }

    /// The plans, the billing line (with the free week where it applies),
    /// the renewal terms and the button, or why there is nothing to buy.
    @ViewBuilder private var purchase: some View {
        if store.isLoading && store.products.isEmpty {
            ProgressView(L10n.proLoading)
        } else if store.products.isEmpty {
            Text(L10n.proUnavailable).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
            Button(L10n.proRetry) { Task { await store.refresh() } }
        } else {
            let planLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            planLayout {
                ForEach(store.products, id: \.id) { product in plan(product) }
            }
        }
        VStack(spacing: pinsPlans ? 8 : 12) {
            if let product = selected {
                Text(trial.map { L10n.proTrialBilling($0, product.billingLabel) } ?? product.billingLabel)
                    .font(.app(.headline)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("pro-billing")
                Text(L10n.proRenewalTerms).font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await store.purchase(product); if store.hasProAccess { dismiss() } }
                } label: {
                    Text(trial.map { L10n.proTrialCTA($0) } ?? L10n.proSubscribe)
                        .font(.app(.headline))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.filledAccent)
                    .disabled(store.isBusy || store.isLoading || !store.configuration.canPurchase || store.hasProAccess)
                    .accessibilityIdentifier("pro-purchase")
            }
            if !store.configuration.canPurchase {
                Text(L10n.proLegalUnavailable).font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            if store.isBusy { ProgressView(L10n.proLoading) }
            if let message = store.message { Text(message).font(.app(.callout)).accessibilityIdentifier("pro-message") }
        }
    }

    /// One line of what Pro unlocks; `pro-benefit-<id>` lets a UI test read
    /// each line's words from the picture (`ProWordsUITests`).
    private func benefit(_ text: String, _ symbol: String, id: String) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accent).accessibilityHidden(true)
                    Text(text).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: {
                    Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 28)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pro-benefit-\(id)")
    }

    /// A plan's price line: the theme's secondary grey, or navy on a selected
    /// card, where the grey on `Theme.selection` was 4.47:1 by day and 4.32:1
    /// at night (owner, 2026-12-04: "darken its price line").
    static func planDetailColour(selected: Bool) -> Color { selected ? Theme.navy : Theme.secondaryText }

    /// The purchase button's words on the accent. A paywall opened from
    /// Profile took the navy its presenter set and read dark on purple (PM,
    /// 2026-12-12), and the system's white is about 1.9:1 on the accent's
    /// night lavender. `.filledAccent` colours them, as every accent-filled
    /// button's: the label sets no colour of its own, which would also win
    /// where the Mac draws the button without its fill (white on white,
    /// 2026-12-14). This is the style's colour with the fill shown.
    static let purchaseLabelColour = FilledAccentButtonStyle.labelColour(fillShown: true)

    /// A plan's card. At the foot of the sheet it is compact: the mark
    /// beside the plan's name, the price under both, so the two cards stay
    /// short on a phone; at the accessibility sizes, where it scrolls, it
    /// keeps the mark above.
    private func plan(_ product: Product) -> some View {
        let isSelected = selected?.id == product.id
        let mark = Image(systemName: isSelected ? "checkmark.circle.fill" : "circle").foregroundStyle(Theme.accent)
        let name = Text(product.isAnnual ? L10n.proYearly : L10n.proMonthly).font(.app(.headline))
        let price = Text(product.billingLabel).font(.app(.subheadline)).foregroundStyle(Self.planDetailColour(selected: isSelected))
        return Button { selectedID = product.id } label: {
            Group {
                if pinsPlans {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) { mark; name }
                        price
                    }.fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        mark
                        VStack(alignment: .leading, spacing: 6) { name; price }.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.padding(pinsPlans ? 14 : 18).frame(maxWidth: .infinity, minHeight: pinsPlans ? 0 : 132, alignment: .topLeading)
                .background(isSelected ? Theme.selection : Theme.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(isSelected ? Theme.accent : Theme.separator, lineWidth: isSelected ? 2 : 1))
        }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(product.isAnnual ? "pro-plan-yearly" : "pro-plan-monthly")
    }
}

struct ProfileView: View {
    let session: LibrarySession
    @Bindable var store: SubscriptionStore
    /// Grows with the Pro title beside it. A fixed size left the mark
    /// shrinking away from the text at accessibility sizes.
    @ScaledMetric(relativeTo: .title2) private var proMarkSize: CGFloat = 24
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPaywall = false
    #if os(iOS)
    @State private var showSettings = false
    #else
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "person")
                        .font(.system(size: 34, weight: .light)).foregroundStyle(Theme.accent)
                        .frame(width: 84, height: 84).background(Theme.selection, in: Circle())
                        .frame(maxWidth: .infinity).accessibilityHidden(true)
                    TimelineView(.periodic(from: .now, by: 60)) { context in subscriptionCard(at: context.date) }
                    Button { showSettingsFromProfile() } label: {
                        Label(L10n.settingsTitle, systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading).padding(18)
                    }.buttonStyle(.plain).modifier(PremiumCard()).accessibilityIdentifier("profile-settings")
                    // Google's consent rules: where they apply (EU, UK,
                    // Switzerland) the ad choices made once can be changed.
                    if let ads = Ads.service, ads.privacyChoicesRequired {
                        Button { ads.showPrivacyChoices() } label: {
                            Label(L10n.adsPrivacyChoices, systemImage: "hand.raised")
                                .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                        }.buttonStyle(.plain).modifier(PremiumCard()).accessibilityIdentifier("profile-ad-privacy")
                    }
                    SubscriptionLinks(store: store, showsManagement: [.free, .expired].contains(store.state.displayKind(at: .now)))
                }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }.background(Theme.libraryBackground)
                .navigationTitle(L10n.profile)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.done) { dismiss() }.accessibilityIdentifier("profile-done")
                    }
                }
        }
        .tint(Theme.accent)
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 560, minHeight: 520, idealHeight: 700)
        #endif
        .sheet(isPresented: $showPaywall) { ProPaywallView(store: store) }
        #if os(iOS)
        .sheet(isPresented: $showSettings) { SettingsView(session: session) }
        #endif
        .task { await store.start() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await store.refresh() } } }
    }

    /// iPhone and iPad: Settings in a sheet over Profile, closed with its
    /// Done. The Mac: the Settings window (PaperTack → Settings…, ⌘,), which
    /// is built for that window and has no Done; in a sheet it could not be
    /// closed (the owner on TestFlight build 2, 2026-12-14). Profile stays
    /// open behind it, as it does behind the sheet on iPhone and iPad, and the
    /// window opens on the tab last used, as ⌘, does.
    private func showSettingsFromProfile() {
        #if os(iOS)
        showSettings = true
        #else
        openSettings()
        #endif
    }

    /// "PaperTack Pro" beside the mark, or under it when the two do not fit
    /// on one line: beside it at the largest text sizes, "PaperTack" broke
    /// in the middle ("PaperTac" / "k Pro", accessibility audit, 2026-12-04).
    private var proTitle: some View {
        let title = Text(L10n.proTitle)
        #if os(macOS)
        // The Mac: no ViewThatFits in a sheet with a toolbar (MacSheetViewThatFitsTests).
        // Its text sizes leave room for the title beside the mark.
        return Label { title } icon: { BrandMark.image(size: proMarkSize) }
        #else
        return ViewThatFits(in: .horizontal) {
            Label { title } icon: { BrandMark.image(size: proMarkSize) }
            VStack(alignment: .leading, spacing: 8) {
                BrandMark.image(size: proMarkSize)
                title.fixedSize(horizontal: false, vertical: true)
            }
        }
        #endif
    }

    private func subscriptionCard(at now: Date) -> some View {
        let state = store.state
        let kind = state.displayKind(at: now)
        return VStack(alignment: .leading, spacing: 16) {
            proTitle
                .font(.app(.title2, weight: .bold)).foregroundStyle(Theme.accent)
            switch ProfileCardContent.of(hasLoaded: store.hasLoaded, record: store.refreshRecord, hasPlan: state.productID != nil) {
            case .checking:
                ProgressView(L10n.proLoading)
            case .loadError:
                Text(L10n.proLoadError)
                Button(L10n.proRetry) { Task { await store.refresh() } }
            case .plan:
                Text(kind.title).font(.app(.title3, weight: .bold)).accessibilityIdentifier("profile-subscription-state")
                    .accessibilityValue(kind.rawValue)
                if let product = store.products.first(where: { $0.id == state.productID }) {
                    Text(product.isAnnual ? L10n.proYearly : L10n.proMonthly).foregroundStyle(Theme.secondaryText)
                }
                if state.hasAccess(at: now), [.trial, .canceled].contains(kind),
                   let date = state.trialEnd ?? (kind == .trial ? state.accessUntil : nil), date > now {
                    Text(L10n.proTrialEnds(date.formatted(date: .abbreviated, time: .omitted), remaining: state.remainingDays(at: now)))
                }
                if (kind == .canceled || kind == .billingIssue), let date = state.accessUntil, date > now {
                    Text(L10n.proAccessEnds(date.formatted(date: .abbreviated, time: .omitted)))
                } else if kind == .active, let date = state.renewalDate {
                    Text(L10n.proRenews(date.formatted(date: .abbreviated, time: .omitted)))
                }
                if kind == .free || kind == .expired {
                    Button(L10n.proUpgrade) { showPaywall = true }.buttonStyle(.filledAccent)
                        .accessibilityIdentifier("profile-upgrade")
                } else { ManageSubscriptionButton() }
            }
            Text(L10n.proContentSafe).font(.app(.footnote)).foregroundStyle(Theme.secondaryText)
            if let message = store.message { Text(message).font(.app(.callout)) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(24).modifier(PremiumCard())
    }
}

private struct SubscriptionLinks: View {
    @Bindable var store: SubscriptionStore
    var showsManagement = true
    var body: some View {
        VStack(spacing: 12) {
            Button { Task { await store.restore() } } label: { TapTargetText(L10n.proRestore) }
                .disabled(store.isBusy).frame(minHeight: 44).accessibilityIdentifier("pro-restore")
            if showsManagement { ManageSubscriptionButton() }
            if let url = store.configuration.termsURL { Link(destination: url) { TapTargetText(L10n.proTerms) }.frame(minHeight: 44) }
            if let url = store.configuration.privacyURL { Link(destination: url) { TapTargetText(L10n.proPrivacy) }.frame(minHeight: 44) }
            if let url = store.configuration.supportURL { Link(destination: url) { TapTargetText(L10n.proSupport) }.frame(minHeight: 44) }
        }.font(.app(.callout)).frame(maxWidth: .infinity)
    }
}

struct ManageSubscriptionButton: View {
    /// Where a reader manages their subscription.
    enum Route: Equatable {
        /// StoreKit's own sheet, in the app: TestFlight purchases show there
        /// and not on the App Store's account page (the owner's TestFlight
        /// testing, 2026-12-14), and a reader stays in PaperTack.
        case sheet(groupID: String?)
        /// The App Store's account page: the Mac has no such sheet.
        case link(URL)
    }

    nonisolated static let accountURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    /// iPhone and iPad: the sheet, opened on PaperTack's subscription group
    /// when the plans have loaded. The Mac: the link.
    nonisolated static func route(onIOS: Bool, groupIDs: [String]) -> Route {
        onIOS ? .sheet(groupID: groupIDs.first) : .link(accountURL)
    }

    @State private var isManaging = false

    var body: some View {
        switch Self.route(onIOS: Self.onIOS, groupIDs: Self.groupIDs) {
        case .link(let url):
            Link(destination: url) { TapTargetText(L10n.proManage) }
                .frame(minHeight: 44).accessibilityIdentifier("pro-manage")
        case .sheet(let groupID):
            Button { isManaging = true } label: { TapTargetText(L10n.proManage) }
                .frame(minHeight: 44).accessibilityIdentifier("pro-manage")
                .modifier(ManageSubscriptionsSheet(isPresented: $isManaging, groupID: groupID))
        }
    }

    private static var onIOS: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    /// The subscription groups of the plans the store has loaded.
    @MainActor private static var groupIDs: [String] {
        SubscriptionStore.shared.products.compactMap { $0.subscription?.subscriptionGroupID }
    }
}

/// StoreKit's Manage Subscriptions sheet, which exists on iPhone and iPad only.
private struct ManageSubscriptionsSheet: ViewModifier {
    @Binding var isPresented: Bool
    let groupID: String?

    func body(content: Content) -> some View {
        #if os(iOS)
        if let groupID {
            content.manageSubscriptionsSheet(isPresented: $isPresented, subscriptionGroupID: groupID)
        } else {
            content.manageSubscriptionsSheet(isPresented: $isPresented)
        }
        #else
        content
        #endif
    }
}

/// On an iPad the paywall takes the page-sized sheet, taller than the
/// default form sheet, which left room for only the art and the headline
/// above the pinned plans (PM, 2026-12-12). A phone's sheet is the whole
/// screen either way; the Mac sizes its own window.
private struct TallSheetOnPad: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) { content.presentationSizing(.page) } else { content }
        #else
        content
        #endif
    }
}

private struct ProPaperIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Theme.selection).frame(width: 120, height: 145).rotationEffect(.degrees(-12)).offset(x: -22, y: 5)
            VStack(alignment: .leading, spacing: 12) {
                BrandMark.image(size: 28).foregroundStyle(Theme.accent)
                ForEach(0..<3) { index in Capsule().fill(Theme.separator).frame(width: index == 2 ? 46 : 80, height: 4) }
            }.padding(24).frame(width: 130, height: 150).background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                .rotationEffect(.degrees(5)).shadow(color: Theme.paperShadow, radius: 10, y: 6)
        }.frame(height: 175)
    }
}

private extension Product {
    var isAnnual: Bool { subscription?.subscriptionPeriod.unit == .year }
    var billingLabel: String { isAnnual ? L10n.proYearPrice(displayPrice) : L10n.proMonthPrice(displayPrice) }
}
private extension ProSubscriptionState.Kind {
    var title: String {
        switch self {
        case .free: L10n.proFree
        case .trial: L10n.proTrial
        case .active: L10n.proActive
        case .canceled: L10n.proCanceled
        case .expired: L10n.proExpired
        case .billingIssue: L10n.proBillingIssue
        }
    }
}

/// A plain button's or link's words. On iOS they are 44 points tall inside
/// it, so the whole height takes the tap. A height set outside a button or
/// link only makes room around the words, which stay all there is to touch:
/// 19 points for Restore Purchases (accessibility audit, 2026-12-04).
///
/// Not on the Mac: there a button's label sets the height of its bordered
/// bezel, which grew to 44 points. Each call site keeps its outer 44-point
/// frame for the Mac's room around the control; on iOS that frame has
/// nothing left to add.
private struct TapTargetText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        #if os(iOS)
        Text(text).frame(minHeight: 44).contentShape(Rectangle())
        #else
        Text(text)
        #endif
    }
}

#if DEBUG
/// Debug builds only: `-PaperTackDebugShowPaywall stamps,measure,…` opens the
/// paywall naming each feature in turn at launch, the next one when the last
/// is closed, so a UI test can read every refusal's words at the largest
/// text size without walking to each tool (`ProWordsUITests`). Nothing is
/// refused or bought: it only shows the screen a refusal shows.
struct DebugPaywalls: ViewModifier {
    @State private var queue: [ProFeature] = (UserDefaults.standard.string(forKey: "PaperTackDebugShowPaywall") ?? "")
        .split(separator: ",").compactMap { ProFeature(rawValue: String($0)) }
    @State private var shown: ProFeature?

    func body(content: Content) -> some View {
        content
            .task { if shown == nil { shown = queue.first } }
            .sheet(item: $shown, onDismiss: next) { ProPaywallView(store: .shared, feature: $0) }
    }

    private func next() {
        if !queue.isEmpty { queue.removeFirst() }
        shown = queue.first
    }
}
#endif
