import Foundation
import Testing
@testable import PaperTackCore

/// Who sees ads, how often a full-screen one may come, and which ad units a
/// build may use.
@Suite struct AdPolicyTests {
    // MARK: - Who sees ads

    @Test(arguments: [
        // proConfigured, proOnSale, entitlementsLoaded, hasPro, seesAds
        (true, true, true, false, true),
        (true, true, true, true, false),     // Pro: never
        (true, true, false, false, false),   // StoreKit has not answered yet: a paying user would see one
        (true, false, true, false, false),   // the App Store offered no plan here: nobody could remove the ad
        (true, false, true, true, false),
        (false, true, true, false, false),   // this build's checkout is off
        (false, false, true, false, false),
        (false, false, false, false, false),
        (false, true, true, true, false),
    ])
    func onlyAFreeUserWhoCouldBuyProSeesAds(configured: Bool, onSale: Bool, loaded: Bool, hasPro: Bool, sees: Bool) {
        #expect(AdAudience.seesAds(proConfigured: configured, proOnSale: onSale,
                                   entitlementsLoaded: loaded, hasPro: hasPro) == sees)
    }

    // MARK: - Whether the App Store sells Pro here (owner, 2026-12-10: sold in every country)

    @Test func proIsNotOnSaleUntilTheAppStoreOffersAPlan() {
        var offer = ProOffer()
        #expect(!offer.isOnSale)
        // No answer yet (offline, a StoreKit error): nothing loaded.
        offer.record(plans: 0, storefront: nil)
        #expect(!offer.isOnSale)
        offer.record(plans: 2, storefront: "USA")
        #expect(offer.isOnSale)
    }

    @Test func anAppStoreWithoutProNeverGetsAds() {
        var offer = ProOffer()
        for _ in 0..<5 { offer.record(plans: 0, storefront: "CHN") }
        #expect(!offer.isOnSale)
    }

    @Test func onePlanIsEnough() {
        var offer = ProOffer()
        offer.record(plans: 1, storefront: "USA")
        #expect(offer.isOnSale)
    }

    /// The store asks again every minute. Ads that came must not go because
    /// one of those asks found the network down.
    @Test func onceOfferedALaterAnswerWithNoPlansTakesNothingAway() {
        var offer = ProOffer()
        offer.record(plans: 2, storefront: "USA")
        offer.record(plans: 0, storefront: "USA")
        #expect(offer.isOnSale)
        offer.record(plans: 0, storefront: nil)
        #expect(offer.isOnSale, "an unknown App Store is not another App Store")
    }

    @Test func anotherAppStoreStartsAgain() {
        var offer = ProOffer()
        offer.record(plans: 2, storefront: "USA")
        offer.record(plans: 0, storefront: "CHN")
        #expect(!offer.isOnSale, "what the US App Store sells says nothing about this one")
        // Back again with nothing loaded: still not shown that Pro can be bought.
        offer.record(plans: 0, storefront: "USA")
        #expect(!offer.isOnSale)
        offer.record(plans: 2, storefront: "USA")
        #expect(offer.isOnSale)
    }

    @Test func anotherAppStoreThatSellsProKeepsAds() {
        var offer = ProOffer()
        offer.record(plans: 2, storefront: "USA")
        offer.record(plans: 2, storefront: "FRA")
        #expect(offer.isOnSale)
        offer.record(plans: 0, storefront: "FRA")
        #expect(offer.isOnSale)
    }

    /// StoreKit could not name the App Store when the plans loaded: the first
    /// one it names is taken to be that one, and a different one after it
    /// starts again.
    @Test func anAppStoreNamedLaterIsTheOneThePlansCameFrom() {
        var offer = ProOffer()
        offer.record(plans: 2, storefront: nil)
        #expect(offer.isOnSale)
        offer.record(plans: 0, storefront: "USA")
        #expect(offer.isOnSale)
        offer.record(plans: 0, storefront: "CHN")
        #expect(!offer.isOnSale)
    }

    // MARK: - Pacing

    @Test func theFirstFullScreenAdIsAllowed() {
        #expect(InterstitialPacing().allows(at: Date(timeIntervalSince1970: 1_000)))
    }

    @Test func anotherWaitsFiveMinutes() {
        let shown = Date(timeIntervalSince1970: 1_000_000)
        var pacing = InterstitialPacing()
        pacing.recordShown(at: shown)
        #expect(!pacing.allows(at: shown))
        #expect(!pacing.allows(at: shown.addingTimeInterval(299)))
        #expect(pacing.allows(at: shown.addingTimeInterval(300)))
        #expect(pacing.allows(at: shown.addingTimeInterval(86_400)))
        #expect(InterstitialPacing.minimumInterval == 300)
    }

    @Test func aClockSetBackDoesNotHoldAdsOffForGood() {
        let shown = Date(timeIntervalSince1970: 2_000_000)
        let pacing = InterstitialPacing(lastShown: shown)
        #expect(pacing.allows(at: shown.addingTimeInterval(-3 * 86_400)))
    }

    // MARK: - Ad units

    private let ownApp = "ca-app-pub-1234567890123456~1111111111"
    private let ownBanner = "ca-app-pub-1234567890123456/2222222222"
    private let ownInterstitial = "ca-app-pub-1234567890123456/3333333333"

    @Test func theOwnersUnitsAreUsedWithTheirAppID() {
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: ownInterstitial, build: .release)
                == AdUnits(banner: ownBanner, interstitial: ownInterstitial))
        // Spaces from a hand-edited xcconfig are not part of the ID.
        #expect(AdUnits.resolve(appID: " \(ownApp) ", banner: "\(ownBanner)\n", interstitial: ownInterstitial,
                                build: .release) == AdUnits(banner: ownBanner, interstitial: ownInterstitial))
    }

    @Test func aMissingUnitMeansNoAds() {
        for (banner, interstitial) in [(nil, ownInterstitial), (ownBanner, nil), ("", ownInterstitial), (ownBanner, "  ")] {
            #expect(AdUnits.resolve(appID: ownApp, banner: banner, interstitial: interstitial, build: .release) == nil)
        }
    }

    @Test func googlesSampleAppIDNeverShowsRealAds() {
        #expect(AdUnits.resolve(appID: AdUnits.googleSampleAppID, banner: ownBanner, interstitial: ownInterstitial,
                                build: .release) == nil)
    }

    @Test func googlesTestUnitsAreNotTheOwnersUnits() {
        #expect(AdUnits.resolve(appID: ownApp, banner: AdUnits.googleTest.banner, interstitial: ownInterstitial,
                                build: .release) == nil)
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: AdUnits.googleTest.interstitial,
                                build: .release) == nil)
    }

    @Test func debugTestAdsUseGooglesTestUnitsWithAnyValidAppID() {
        #expect(AdUnits.resolve(appID: AdUnits.googleSampleAppID, banner: nil, interstitial: nil, build: .debug(testUnits: true, liveUnits: false))
                == AdUnits.googleTest)
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: ownInterstitial, build: .debug(testUnits: true, liveUnits: false))
                == AdUnits.googleTest)
    }

    @Test func withoutAValidAppIDNothingStartsTheSDK() {
        // The SDK stops the app when started without a valid app ID, test ads included.
        for appID in [nil, "", "$(PAPERTACK_ADMOB_APP_ID)", "ca-app-pub-123", "ca-app-pub-12a~34",
                      "ca-app-pub-1234/5678", "ca-app-pub-~123", "ca-app-pub-123~", "pub-1234~5678"] as [String?] {
            #expect(AdUnits.resolve(appID: appID, banner: ownBanner, interstitial: ownInterstitial, build: .debug(testUnits: true, liveUnits: false)) == nil,
                    "\(String(describing: appID))")
        }
    }

    // MARK: - No ads on a Mac (owner; PM's audit, 2026-12-11)

    /// The iPhone and iPad build can run on an Apple silicon Mac
    /// (`ProcessInfo.isiOSAppOnMac`). The Mac has no ads: no units there,
    /// so the SDK is never started, whatever the build and its IDs.
    @Test func theiPadBuildOnAMacRequestsNoAds() {
        let owners = (app: "ca-app-pub-1111111111111111~2222222222", banner: "ca-app-pub-1111111111111111/3333333333",
                      full: "ca-app-pub-1111111111111111/4444444444")
        for build in [AdUnits.Build.release, .debug(testUnits: false, liveUnits: false),
                      .debug(testUnits: true, liveUnits: false), .debug(testUnits: false, liveUnits: true)] {
            #expect(AdUnits.resolve(appID: owners.app, banner: owners.banner, interstitial: owners.full,
                                    build: build, isiOSAppOnMac: true) == nil, "\(build)")
        }
        // On an iPhone or iPad nothing changes.
        #expect(AdUnits.resolve(appID: owners.app, banner: owners.banner, interstitial: owners.full,
                                build: .release, isiOSAppOnMac: false) == AdUnits(banner: owners.banner, interstitial: owners.full))
    }

    // MARK: - Debug builds never request live ads unless asked by name (PM, 2026-12-04)

    @Test func aDebugBuildWithTheOwnersUnitsUsesGooglesTestUnits() {
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: ownInterstitial,
                                build: .debug(testUnits: false, liveUnits: false)) == AdUnits.googleTest)
    }

    @Test func liveAdsInADebugBuildOnlyWhenAskedByName() {
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: ownInterstitial,
                                build: .debug(testUnits: false, liveUnits: true))
                == AdUnits(banner: ownBanner, interstitial: ownInterstitial))
        // Asking for test units as well: test units.
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: ownInterstitial,
                                build: .debug(testUnits: true, liveUnits: true)) == AdUnits.googleTest)
        // Live asked for, but the owner's units are not all there: none.
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: nil,
                                build: .debug(testUnits: false, liveUnits: true)) == nil)
        #expect(AdUnits.resolve(appID: AdUnits.googleSampleAppID, banner: nil, interstitial: nil,
                                build: .debug(testUnits: false, liveUnits: true)) == nil)
    }

    @Test func aDebugBuildWithoutTheOwnersUnitsShowsNoAdsUnlessAskedForTestAds() {
        // Whether a debug build shows ads at all is unchanged: only which units.
        for (banner, interstitial) in [(nil, nil), (ownBanner, nil), ("", ownInterstitial)] as [(String?, String?)] {
            #expect(AdUnits.resolve(appID: AdUnits.googleSampleAppID, banner: banner, interstitial: interstitial,
                                    build: .debug(testUnits: false, liveUnits: false)) == nil)
            #expect(AdUnits.resolve(appID: ownApp, banner: banner, interstitial: interstitial,
                                    build: .debug(testUnits: false, liveUnits: false)) == nil)
        }
    }

    @Test func aReleaseBuildNeverUsesGooglesTestUnits() {
        #expect(AdUnits.resolve(appID: AdUnits.googleSampleAppID, banner: nil, interstitial: nil, build: .release) == nil)
        #expect(AdUnits.resolve(appID: AdUnits.googleSampleAppID, banner: AdUnits.googleTest.banner,
                                interstitial: AdUnits.googleTest.interstitial, build: .release) == nil)
        #expect(AdUnits.resolve(appID: ownApp, banner: ownBanner, interstitial: ownInterstitial, build: .release)
                == AdUnits(banner: ownBanner, interstitial: ownInterstitial))
    }

    // MARK: - Non-personalised without tracking (owner, 2026-12-04)

    @Test(arguments: AdTrackingPermission.allCases)
    func adsArePersonalisedOnlyWhenTrackingIsAllowed(_ tracking: AdTrackingPermission) {
        let allowed = tracking == .authorized
        #expect(AdPersonalization.nonPersonalizedOnly(tracking: tracking) == !allowed, "\(tracking)")
        #expect(AdPersonalization.requestParameters(tracking: tracking) == (allowed ? [:] : ["npa": "1"]), "\(tracking)")
        // Google's Publisher Privacy Treatment: off unless tracking is allowed,
        // and then Google's default, never a forced "personalised".
        #expect(AdPersonalization.treatment(tracking: tracking) == (allowed ? .standard : .disabled), "\(tracking)")
    }

    @Test func everyTrackingAnswerIsCovered() {
        #expect(Set(AdTrackingPermission.allCases) == [.authorized, .denied, .restricted, .notDetermined])
    }

    // MARK: - Test devices

    @Test func testDeviceIdentifiersAreSplitTrimmedAndUnique() {
        #expect(AdDebugOptions.testDeviceIdentifiers(nil).isEmpty)
        #expect(AdDebugOptions.testDeviceIdentifiers("").isEmpty)
        #expect(AdDebugOptions.testDeviceIdentifiers(" ,  , ").isEmpty)
        #expect(AdDebugOptions.testDeviceIdentifiers("2077ef9a63d2b398840261c8221a0c9b")
                == ["2077ef9a63d2b398840261c8221a0c9b"])
        #expect(AdDebugOptions.testDeviceIdentifiers(" AAA, BBB  CCC,AAA\n") == ["AAA", "BBB", "CCC"])
    }

    @Test func malformedUnitsAreRefused() {
        for unit in ["ca-app-pub-1234~5678", "ca-app-pub-1234/56/78", "ca-app-pub-1234/", "1234/5678", "ca-app-pub-١٢٣/٤٥٦"] {
            #expect(AdUnits.resolve(appID: ownApp, banner: unit, interstitial: ownInterstitial, build: .release) == nil, "\(unit)")
        }
    }
}
