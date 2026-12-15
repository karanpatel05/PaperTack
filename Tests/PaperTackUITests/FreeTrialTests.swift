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
            (FreeTrial(count: 3, unit: .day), "3 days", "Start 3-day free trial"),
            (FreeTrial(count: 1, unit: .week), "1 week", "Start 1-week free trial"),
            (FreeTrial(count: 2, unit: .week), "2 weeks", "Start 2-week free trial"),
            (FreeTrial(count: 1, unit: .month), "1 month", "Start 1-month free trial"),
        ]
        for (trial, length, button) in cases {
            #expect(L10n.proTrialLength(trial, bundle: bundle, locale: locale) == length)
            #expect(L10n.proTrialCTA(trial, bundle: bundle, locale: locale) == button)
        }
        #expect(L10n.proTrialBilling(FreeTrial(count: 3, unit: .day), "$7.99/year", bundle: bundle, locale: locale)
                == "3 days free, then $7.99/year.")
    }

    @Test func theWordsInFrenchAndSpanish() throws {
        let (fr, frLocale) = try words("fr")
        #expect(L10n.proTrialLength(FreeTrial(count: 3, unit: .day), bundle: fr, locale: frLocale) == "3 jours")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .week), bundle: fr, locale: frLocale) == "1 semaine")
        #expect(L10n.proTrialLength(FreeTrial(count: 2, unit: .week), bundle: fr, locale: frLocale) == "2 semaines")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .month), bundle: fr, locale: frLocale) == "1 mois")
        #expect(L10n.proTrialCTA(FreeTrial(count: 3, unit: .day), bundle: fr, locale: frLocale) == "Commencer l’essai gratuit de 3 jours")
        let (es, esLocale) = try words("es")
        #expect(L10n.proTrialLength(FreeTrial(count: 3, unit: .day), bundle: es, locale: esLocale) == "3 días")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .week), bundle: es, locale: esLocale) == "1 semana")
        #expect(L10n.proTrialLength(FreeTrial(count: 1, unit: .month), bundle: es, locale: esLocale) == "1 mes")
        #expect(L10n.proTrialCTA(FreeTrial(count: 3, unit: .day), bundle: es, locale: esLocale) == "Iniciar prueba gratuita de 3 días")
    }

    /// Profile's trial line on a 3-day trial's last day.
    @Test func daysRemainingArePlural() throws {
        let (en, enLocale) = try words("en")
        #expect(L10n.proTrialRemaining(1, bundle: en, locale: enLocale) == "1 day remaining")
        #expect(L10n.proTrialRemaining(3, bundle: en, locale: enLocale) == "3 days remaining")
        #expect(L10n.proTrialEnds("Dec 18, 2026", remaining: 1, bundle: en, locale: enLocale) == "Trial ends Dec 18, 2026 · 1 day remaining")
        let (fr, frLocale) = try words("fr")
        #expect(L10n.proTrialRemaining(1, bundle: fr, locale: frLocale) == "1 jour restant")
        #expect(L10n.proTrialRemaining(2, bundle: fr, locale: frLocale) == "2 jours restants")
        let (es, esLocale) = try words("es")
        #expect(L10n.proTrialRemaining(1, bundle: es, locale: esLocale) == "queda 1 día")
        #expect(L10n.proTrialRemaining(3, bundle: es, locale: esLocale) == "quedan 3 días")
    }

    /// The paywall still opens on Yearly, whether or not there is a trial
    /// (owner, 2026-12-12).
    @MainActor @Test func thePlanSelectedFirstIsStillYearly() {
        let plans = [(id: "m", isAnnual: false), (id: "y", isAnnual: true)]
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: []) == "y")
        #expect(ProPaywallView.defaultPlanID(plans, eligibleForTrial: ["m"]) == "y")
    }
}
