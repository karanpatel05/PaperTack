import Foundation
import Testing
import PaperTackCore
@testable import PaperTackUI
#if os(macOS)
import AppKit
import SwiftUI
#endif

/// Who gets ads in the app: the subscription store decides (`AdAudience` has
/// the rule), and an export reaches the ad service only for someone who sees
/// ads. Google's SDK itself is in the iOS app target and is not linked here.
@MainActor @Suite(.serialized) struct AdsGateTests {
    private final class SpyAdService: AdService {
        var exports = 0
        var privacyChoicesRequired = false
        func banner() -> AnyView { AnyView(EmptyView()) }
        func exportFinished() { exports += 1 }
        func showPrivacyChoices() {}
    }

    @Test func nobodySeesAdsWhileProCannotBeBought() async {
        let store = SubscriptionStore(configuration: .init(productIDs: []))
        #expect(!Ads.seesAds(store))
        await store.refresh()
        #expect(store.hasLoaded)
        #expect(!Ads.seesAds(store), "an ad nobody could buy their way out of")
        // Product IDs without published legal pages: checkout is off, so are ads.
        let unpublished = SubscriptionStore(configuration: .init(productIDs: ["monthly", "annual"]))
        await unpublished.refresh()
        #expect(!unpublished.configuration.canPurchase)
        #expect(!Ads.seesAds(unpublished))
    }

    @Test func noAdsBeforeStoreKitHasAnswered() {
        let store = SubscriptionStore(configuration: .init(productIDs: ["test.papertack.ads.monthly"], isLocalTestStore: true))
        #expect(store.configuration.canPurchase)
        #expect(!store.hasLoaded)
        #expect(!Ads.seesAds(store), "a paying user would see a banner at launch")
    }

    /// Owner, 2026-12-10 (sold in every country): product IDs in the build are
    /// not enough. No App Store has these plans, as in a country where Pro is
    /// not sold or with the network down, so StoreKit answers "free" and
    /// loads nothing. The other way round, plans loaded and ads on, needs
    /// Apple's local test store: `SubscriptionStoreKitTests`.
    @Test(.timeLimit(.minutes(1))) func noAdsWhileTheAppStoreHasOfferedNoPlan() async {
        let store = SubscriptionStore(configuration: .init(productIDs: ["test.papertack.ads.monthly"], isLocalTestStore: true))
        await store.refresh()
        #expect(store.hasLoaded)
        #expect(!store.hasProAccess)
        #expect(store.configuration.canPurchase)
        #expect(store.products.isEmpty)
        #expect(!store.proOffer.isOnSale)
        #expect(!Ads.seesAds(store), "an ad nobody here could buy their way out of")
        // Asked again, as the store does every minute: still none.
        await store.refresh()
        #expect(!Ads.seesAds(store))
    }

    @Test(.timeLimit(.minutes(1))) func anExportNeverReachesTheAdServiceForSomeoneWhoSeesNoAds() async {
        let spy = SpyAdService()
        Ads.service = spy
        defer { Ads.service = nil }

        let unconfigured = SubscriptionStore(configuration: .init(productIDs: []))
        await unconfigured.refresh()
        Ads.exportFinished(store: unconfigured)
        #expect(spy.exports == 0)

        let free = SubscriptionStore(configuration: .init(productIDs: ["test.papertack.ads.monthly"], isLocalTestStore: true))
        Ads.exportFinished(store: free)
        #expect(spy.exports == 0, "before StoreKit answered")
        await free.refresh()
        Ads.exportFinished(store: free)
        #expect(spy.exports == 0, "StoreKit answered, but the App Store offered no plan")
    }

    @Test func thisBuildsOwnStoreShowsNoAdsAndNoServiceIsInstalled() {
        // Subscriptions.plist ships without product IDs, and PaperTackUI never
        // installs an ad service itself; only the iOS app target does.
        #expect(!SubscriptionStore.shared.configuration.canPurchase)
        #expect(!Ads.seesAds)
        #expect(Ads.service == nil)
    }

    #if os(macOS)
    @Test func theMacCardLaysOutAndTheSlotIsEmptyWithoutAds() async throws {
        let card = NSHostingView(rootView: ProUpgradeCard().frame(width: 720))
        card.layoutSubtreeIfNeeded()
        #expect(card.fittingSize.height > 40, "card height \(card.fittingSize.height)")

        // For a look: the card as drawn.
        let size = CGSize(width: 720, height: card.fittingSize.height)
        card.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = card
        card.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        if let picture = card.bitmapImageRepForCachingDisplay(in: card.bounds) {
            card.cacheDisplay(in: card.bounds, to: picture)
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pn-ads-mac")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? picture.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("pro-card.png"))
        }
        window.contentView = nil

        // This build's store shows no ads, so the slot takes no room.
        let slot = NSHostingView(rootView: LibraryAdSlot().frame(width: 720))
        slot.layoutSubtreeIfNeeded()
        #expect(slot.fittingSize.height == 0)
    }
    #endif
}
