import Testing
import SwiftUI
@testable import PaperTackUI

/// What the paywall lists, and the Pro checks made where the work is done
/// (owner's Free and Pro decisions, 2026-12-11).
@MainActor @Suite(.serialized) struct ProFeatureListTests {
    private final class SpyAdService: AdService {
        var privacyChoicesRequired = false
        func banner() -> AnyView { AnyView(EmptyView()) }
        func exportFinished() {}
        func showPrivacyChoices() {}
    }

    /// One feature, two wordings: Key Details needs on-device AI, Extract
    /// Details does not, and both are behind `keyDetails`.
    @Test func theDetailsLineNamesOnlyWhatThisDeviceHas() {
        #expect(ProFeature.detailsLine(onDeviceAI: true) == L10n.proFeatureKeyDetails)
        #expect(ProFeature.detailsLine(onDeviceAI: false) == L10n.proFeatureExtractDetails)
        #expect(L10n.proFeatureKeyDetails != L10n.proFeatureExtractDetails)
        // Listed on every device: Extract Details is locked on every device.
        #expect(ProFeature.keyDetails.isOffered)
    }

    @Test func noAdsLeadsTheListOnlyWhereThisBuildHasAds() {
        let installed = Ads.service
        defer { Ads.service = installed }
        Ads.service = nil
        #expect(!ProPaywallView.listsNoAds, "the Mac, and a build without ad units, have no ads to take away")
        Ads.service = SpyAdService()
        #expect(ProPaywallView.listsNoAds)
    }

    /// Each of these is refused under its own name, not a neighbour's line
    /// (QA 3, 2026-12-11: Measure, a stamp, a sticker and editing a PDF said
    /// "Shapes and text markup"; handwriting to text said "Text recognition…";
    /// Find & Redact said "Redact pages"; limits on copying or printing said
    /// "Password-protected PDFs", QA 3 at 22:15).
    @Test func eachRefusalNamesItsOwnThing() {
        let named: [(ProFeature, String, ProFeature)] = [
            (.stamps, L10n.proFeatureStamps, .markup), (.stickers, L10n.proFeatureStickers, .markup),
            (.editPDF, L10n.proFeatureEditPDF, .markup), (.measure, L10n.proFeatureMeasure, .markup),
            (.handwriting, L10n.proFeatureHandwriting, .textRecognition), (.findRedact, L10n.findRedactTitle, .redact),
            (.readerLimits, L10n.proFeatureReaderLimits, .passwordExport),
        ]
        for (feature, name, line) in named {
            #expect(feature.title == name, "\(feature) is refused as “\(feature.title)”")
            #expect(feature.title != line.title, "\(feature) borrows the line of \(line)")
            #expect(feature.listedUnder == line)
        }
    }

    /// The list keeps its lines: a feature named in another line is not listed again.
    @Test func theListNamesEachFeatureOnce() {
        #expect(ProFeature.listed.allSatisfy { $0.listedUnder == nil })
        #expect(Set(ProFeature.listed.map(\.title)).count == ProFeature.listed.count)
        #expect(ProFeature.allCases.filter { $0.listedUnder != nil }.count == 7)
    }

    /// iCloud sync is sold as Pro, on a line of its own near the top
    /// (owner, 2026-12-12).
    @Test func iCloudSyncIsOnTheList() {
        #expect(ProFeature.listed.contains(.sync))
        #expect(ProFeature.sync.title == L10n.proFeatureSync)
        #expect(ProFeature.listed.prefix(2).contains(.sync))
    }

    /// The stamps tool's symbols are refused as stamps; the same sheet in
    /// its shapes mode, and the Shapes tool (whose grid has a star too),
    /// place markup (QA 3, 2026-12-12).
    @Test func aSymbolStampIsRefusedAsAStamp() {
        #expect(ShapeAnnotationSheet.proFeature(stampsOnly: true) == .stamps)
        #expect(ShapeAnnotationSheet.proFeature(stampsOnly: false) == .markup)
    }

    /// The yearly plan is selected first, with or without its free week
    /// (owner, 2026-12-12).
    @Test func theYearlyPlanIsSelectedFirst() {
        let plans = [(id: "papertack.pro.monthly", isAnnual: false), (id: "papertack.pro.yearly", isAnnual: true)]
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: ["papertack.pro.monthly", "papertack.pro.yearly"]) == "papertack.pro.yearly")
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: ["papertack.pro.monthly"]) == "papertack.pro.yearly")
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: []) == "papertack.pro.yearly")
        #expect(ProPaywallView.defaultPlanID([plans[0]], eligibleForTrial: []) == "papertack.pro.monthly")
        #expect(ProPaywallView.defaultPlanID([], eligibleForTrial: []) == nil)
    }

    @Test func sharingExtractedDetailsIsRefusedWithoutPro() {
        let free = SubscriptionStore(configuration: .init(productIDs: ["test.papertack.details"]))
        #expect(DetailsSheet.refusal(free) == .keyDetails)
        #expect(DetailsSheet.refusal(SubscriptionStore(configuration: .init(productIDs: []))) == nil)
    }
}
