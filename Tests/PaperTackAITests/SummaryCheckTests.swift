import Foundation
import Testing
@testable import PaperTackAI

/// A summary point that gives a time or a day to the wrong item is caught;
/// one that keeps each with its own is not (the offsite plan, PM 2026-12-07).
@Suite struct SummaryCheckTests {
    var plan: [Passage] {
        EvaluationFixtures.plans.flatMap { plan in plan.pages.enumerated().map { Passage(label: $0.offset + 1, text: $0.element.joined(separator: "\n")) } }
    }

    @Test func aTimeOrADayOnTheWrongItemIsCaught() {
        #expect(!SummaryCheck.holds("Friday has the hiring plan at 9:00, lunch at 12:00, and a wrap-up at 14:00.", in: plan))
        #expect(!SummaryCheck.holds("La planification de la version d’automne a lieu vendredi matin.", in: plan))
        #expect(!SummaryCheck.holds("La cena del equipo es a las 14:00.", in: plan))
        // The point the App Store screenshots showed (feature engineer 2,
        // 2026-12-09): the autumn planning is on Thursday at 10 h.
        #expect(!SummaryCheck.holds("Le programme comprend l'arrivée et l'installation le jeudi, la planification de l'automne le vendredi matin, et le retour au bureau le vendredi après-midi.", in: plan))
    }

    @Test func eachTimeAndDayWithItsOwnItemHolds() {
        #expect(SummaryCheck.holds("Friday 19 March includes the hiring plan at 9:00, lunch and wrap-up at 12:00, and a coach back to the office at 14:00.", in: plan))
        #expect(SummaryCheck.holds("Thursday 18 March includes arriving at 9:30, planning the autumn release at 10:00, reviewing the customer survey at 14:00, and a team dinner at 19:00.", in: plan))
        #expect(SummaryCheck.holds("The coach leaves the office at 7:30 on Thursday 18 March.", in: plan))
        #expect(SummaryCheck.holds("La planification de la version d’automne a lieu jeudi à 10 h.", in: plan))
        #expect(SummaryCheck.holds("El autobús sale de la oficina a las 7:30 el jueves 18 de marzo.", in: plan))
        #expect(SummaryCheck.holds("Twelve people are going.", in: plan), "no time or day: not judged")
        #expect(SummaryCheck.holds("Le programme comprend l'installation jeudi, la planification d'automne et le dîner vendredi.", in: plan))
    }

    @Test func timesAreReadInEachLanguagesWay() {
        #expect(SummaryCheck.times(in: "10:00, 10 h, 9 h 30 and 14h") == [600, 570, 840])
        #expect(SummaryCheck.times(in: "two hours, 2 hours, 18 March 2027") == [])
    }
}
