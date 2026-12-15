import Foundation
import StoreKit
import Testing
@testable import PaperTackUI

/// The paywall shows the free trial the App Store offers, at its own length
/// (the owner, 2026-12-15: "i added for three days"). The paywall knew only a
/// free week, so with three days set it said nothing about a trial while the
/// App Store would have given three days free; App Review asks that a trial
/// be stated before the purchase. A paid introductory price is not a free
/// trial.
@Suite struct FreeTrialTests {
    private func words(_ language: String) throws -> (bundle: Bundle, locale: Locale) {
        (try LocalizationTests.bundle(language), Locale(identifier: language))
    }

    @Test func anOfferIsReadAtItsOwnLength() {
        #expect(FreeTrial(paymentMode: .freeTrial, unit: .day, value: 3, periods: 1) == FreeTrial(count: 3, unit: .day))
        #expect(FreeTrial(paymentMode: .freeTrial, unit: .week, value: 1, periods: 1) == FreeTrial(count: 1, unit: .week))
        #expect(FreeTrial(paymentMode: .freeTrial, unit: .week, value: 2, periods: 1) == FreeTrial(count: 2, unit: .week))
        #expect(FreeTrial(paymentMode: .freeTrial, unit: .month, value: 1, periods: 1) == FreeTrial(count: 1, unit: .month))
        #expect(FreeTrial(paymentMode: .freeTrial, unit: .day, value: 7, periods: 1) == FreeTrial(count: 7, unit: .day))
    }

    @Test func aPaidIntroductoryPriceIsNotAFreeTrial() {
        #expect(FreeTrial(paymentMode: .payAsYouGo, unit: .month, value: 1, periods: 3) == nil)
        #expect(FreeTrial(paymentMode: .payUpFront, unit: .month, value: 3, periods: 1) == nil)
    }

    @Test func theWordsInEnglish() throws {
        let (bundle, locale) = try words("en")
        let cases: [(FreeTrial, length: String, button: String)] = [
            (FreeTrial(count: 3, unit: .day), "3\u{00A0}days", "Start 3-\u{2060}day free trial"),
            (FreeTrial(count: 1, unit: .week), "1\u{00A0}week", "Start 1-\u{2060}week free trial"),
            (FreeTrial(count: 2, unit: .week), "2\u{00A0}weeks", "Start 2-\u{2060}week free trial"),
            (FreeTrial(count: 1, unit: .month), "1\u{00A0}month", "Start 1-\u{2060}month free trial"),
        ]
        for (trial, length, button) in cases {
            #expect(L10n.proTrialLength(trial, bundle: bundle, locale: locale) == length)
            #expect(L10n.proTrialCTA(trial, bundle: bundle, locale: locale) == button)
        }
        #expect(L10n.proTrialBilling(FreeTrial(count: 3, unit: .day), "$7.99/year", bundle: bundle, locale: locale)
                == "3\u{00A0}days free, then $7.99/year.")
    }

    @Test func theWordsInFrenchAndSpanish() throws {
        let (fr, frLocale) = try words("fr")
        #expect(L10n.proTrialLength(FreeTrial(count: 3, unit: .day), bundle: fr, locale: frLocale) == "3\u{00A0}jours")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .week), bundle: fr, locale: frLocale) == "1\u{00A0}semaine")
        #expect(L10n.proTrialLength(FreeTrial(count: 2, unit: .week), bundle: fr, locale: frLocale) == "2\u{00A0}semaines")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .month), bundle: fr, locale: frLocale) == "1\u{00A0}mois")
        #expect(L10n.proTrialCTA(FreeTrial(count: 3, unit: .day), bundle: fr, locale: frLocale) == "Commencer l’essai gratuit de 3\u{00A0}jours")
        let (es, esLocale) = try words("es")
        #expect(L10n.proTrialLength(FreeTrial(count: 3, unit: .day), bundle: es, locale: esLocale) == "3\u{00A0}días")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .week), bundle: es, locale: esLocale) == "1\u{00A0}semana")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .month), bundle: es, locale: esLocale) == "1\u{00A0}mes")
        #expect(L10n.proTrialCTA(FreeTrial(count: 3, unit: .day), bundle: es, locale: esLocale) == "Iniciar prueba gratuita de 3\u{00A0}días")
    }

    /// A number never parts from its unit (QA 3, 2026-12-15: "3" and "días"
    /// on two lines on the Spanish button at the largest text size): a
    /// no-break space between them, and in English's "3-day" a word joiner
    /// after the hyphen, in every language, unit and count.
    @Test func aNumberStaysWithItsUnit() throws {
        for language in LocalizationTests.languages {
            let (bundle, locale) = try words(language)
            for unit in [FreeTrial.Unit.day, .week, .month, .year] {
                for count in [1, 2, 3] {
                    let trial = FreeTrial(count: count, unit: unit)
                    let texts = [L10n.proTrialLength(trial, bundle: bundle, locale: locale),
                                 L10n.proTrialCTA(trial, bundle: bundle, locale: locale)]
                    for text in texts {
                        #expect(!text.contains("\(count) "), "\(language): \(text)")
                        #expect(!text.contains("\(count)-") || text.contains("\(count)-\u{2060}"), "\(language): \(text)")
                    }
                }
            }
            for days in [1, 2, 3] {
                let text = L10n.proTrialRemaining(days, bundle: bundle, locale: locale)
                #expect(!text.contains("\(days) "), "\(language): \(text)")
            }
        }
    }

    /// Profile's trial line on a 3-day trial's last day.
    @Test func daysRemainingArePlural() throws {
        let (en, enLocale) = try words("en")
        #expect(L10n.proTrialRemaining(1, bundle: en, locale: enLocale) == "1\u{00A0}day remaining")
        #expect(L10n.proTrialRemaining(3, bundle: en, locale: enLocale) == "3\u{00A0}days remaining")
        #expect(L10n.proTrialEnds("Dec 18, 2026", remaining: 1, bundle: en, locale: enLocale) == "Trial ends Dec 18, 2026 · 1\u{00A0}day remaining")
        let (fr, frLocale) = try words("fr")
        #expect(L10n.proTrialRemaining(1, bundle: fr, locale: frLocale) == "1\u{00A0}jour restant")
        #expect(L10n.proTrialRemaining(2, bundle: fr, locale: frLocale) == "2\u{00A0}jours restants")
        let (es, esLocale) = try words("es")
        #expect(L10n.proTrialRemaining(1, bundle: es, locale: esLocale) == "queda 1\u{00A0}día")
        #expect(L10n.proTrialRemaining(3, bundle: es, locale: esLocale) == "quedan 3\u{00A0}días")
    }

    /// The paywall still opens on Yearly, whether or not there is a trial
    /// (owner, 2026-12-12).
    @MainActor @Test func thePlanSelectedFirstIsStillYearly() {
        let plans = [(id: "m", isAnnual: false), (id: "y", isAnnual: true)]
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: []) == "y")
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: ["m"]) == "y")
    }
}
