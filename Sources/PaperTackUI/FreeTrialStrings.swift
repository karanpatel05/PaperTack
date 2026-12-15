import Foundation

/// The words for a free trial (`FreeTrial`), in the reader's language, at
/// whatever length the App Store offers (core engineer 2, 2026-12-15). The
/// plurals are in `Localizable.stringsdict`, one entry per unit. `bundle`
/// and `locale` are for tests that read another language.
extension L10n {
    /// The trial's length: "3 days", "1 week", "2 weeks", "1 month".
    static func proTrialLength(_ trial: FreeTrial, bundle: Bundle = ResourceBundle.ui, locale: Locale = .current) -> String {
        switch trial.unit {
        case .day: plural("pro.trial.length.day", trial.count, bundle: bundle, locale: locale)
        case .week: plural("pro.trial.length.week", trial.count, bundle: bundle, locale: locale)
        case .month: plural("pro.trial.length.month", trial.count, bundle: bundle, locale: locale)
        case .year: plural("pro.trial.length.year", trial.count, bundle: bundle, locale: locale)
        }
    }

    /// The paywall's button: "Start 3-day free trial".
    static func proTrialCTA(_ trial: FreeTrial, bundle: Bundle = ResourceBundle.ui, locale: Locale = .current) -> String {
        switch trial.unit {
        case .day: plural("pro.trial.cta.day", trial.count, bundle: bundle, locale: locale)
        case .week: plural("pro.trial.cta.week", trial.count, bundle: bundle, locale: locale)
        case .month: plural("pro.trial.cta.month", trial.count, bundle: bundle, locale: locale)
        case .year: plural("pro.trial.cta.year", trial.count, bundle: bundle, locale: locale)
        }
    }

    /// The paywall's billing line: "3 days free, then $7.99/year."
    static func proTrialBilling(_ trial: FreeTrial, _ price: String, bundle: Bundle = ResourceBundle.ui,
                                locale: Locale = .current) -> String {
        tr("pro.proTrialBilling", bundle: bundle, locale: locale, proTrialLength(trial, bundle: bundle, locale: locale), price)
    }

    /// Profile's trial line: "Trial ends Dec 18, 2026 · 1 day remaining".
    static func proTrialEnds(_ date: String, remaining days: Int, bundle: Bundle = ResourceBundle.ui,
                             locale: Locale = .current) -> String {
        tr("pro.proTrialEnds", bundle: bundle, locale: locale, date, proTrialRemaining(days, bundle: bundle, locale: locale))
    }

    /// The days a trial has left: "1 day remaining", "3 days remaining".
    static func proTrialRemaining(_ days: Int, bundle: Bundle = ResourceBundle.ui, locale: Locale = .current) -> String {
        plural("pro.trial.remaining", days, bundle: bundle, locale: locale)
    }
}
