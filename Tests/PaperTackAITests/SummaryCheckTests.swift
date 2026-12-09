import Foundation
import Testing
@testable import PaperTackAI

/// The harness's measure (`SummaryCheck`, not in the app): a summary point
/// that gives a time or a day to the wrong item is flagged; one that keeps
/// each with its own is not (the offsite plan, PM 2026-12-07).
@Suite struct SummaryCheckTests {
    var plan: [Passage] {
        EvaluationFixtures.plans.flatMap { plan in plan.pages.enumerated().map { Passage(label: $0.offset + 1, text: $0.element.joined(separator: "\n")) } }
    }

    @Test func aTimeOrADayOnTheWrongItemIsCaught() {
        #expect(!SummaryCheck.holds("Friday has the hiring plan at 9:00, lunch at 12:00, and a wrap-up at 14:00.", in: plan))
        #expect(!SummaryCheck.holds("La planification de la version d’automne a lieu vendredi matin.", in: plan))
        #expect(!SummaryCheck.holds("La cena del equipo es a las 14:00.", in: plan))
        // The one wrong point Apple's model gave in QA (3)'s 48 documents:
        // the supper is on Thursday at 19 h, the row above Friday's heading.
        #expect(!SummaryCheck.holds("Le programme comprend une arrivée et installation jeudi, une session de planification vendredi matin, et un souper d'équipe vendredi soir.", in: plan))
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

    /// A right point is never left out for want of proof (QA (3),
    /// 2026-12-09: the first form of the check left out right points and
    /// one agenda's whole summary). Text as a PDF gives it: sentences
    /// wrapped over lines, "p. m." times, a day in a title line.
    @Test func aRightPointIsKeptWhateverThePagesLayout() {
        func page(_ text: String) -> [Passage] { [Passage(label: 1, text: text)] }
        let agenda = page("Jornada de puertas abiertas - sábado 14 de marzo\n10:00 a. m. Bienvenida en el patio\n11:30 a. m. Visita a los talleres con la Sra. Ibáñez\n1:00 p. m. Comida\n4:30 p. m. Concierto del coro")
        #expect(SummaryCheck.holds("Comida a las 1:00 p. m.", in: agenda))
        #expect(SummaryCheck.holds("El concierto del coro es a las 16:30.", in: agenda), "the same time, written the other way")
        #expect(SummaryCheck.holds("El sábado hay una visita a los talleres a las 11:30.", in: agenda), "a title line's day is no heading")
        #expect(!SummaryCheck.holds("El concierto del coro es a las 11:30.", in: agenda))
        let diary = page("La cuadrilla de Arroyo terminó los rastreles del tejado\nel martes, en el plazo previsto.\nUna entrega de tubos de cobre llegó el jueves.")
        #expect(SummaryCheck.holds("La cuadrilla de Arroyo terminó los rastreles del tejado el martes.", in: diary), "the day is on the line the sentence wraps onto")
        #expect(!SummaryCheck.holds("Una entrega de tubos de cobre llegó el martes.", in: diary), "its own line says jueves")
        let offsite = page("The coach leaves the office car park on\nThursday at 8:15 and arrives at the lodge\nby 10:00. Budget planning with Ms. Adeyemi\nstarts at 10:30 in the Cedar Room.")
        #expect(SummaryCheck.holds("The coach leaves the office car park on Thursday at 8:15 and arrives at the lodge by 10:00.", in: offsite))
        #expect(SummaryCheck.holds("Staff travel by bus on Thursday morning, setting off at 8:15.", in: offsite), "other words than the page's: not judged")
        let programme = page("Jeudi 12 mars\n12 h 30 Déjeuner\nVendredi 13 mars\n14 h 00 Départ du car")
        #expect(SummaryCheck.holds("Le car part le vendredi à 14 h.", in: programme))
        #expect(SummaryCheck.holds("Le repas de midi est servi à 12 h 30 le jeudi.", in: programme))
        #expect(!SummaryCheck.holds("Le départ du car est le jeudi à 14 h.", in: programme))
        let minutes = page("The board met on Tuesday 3 March at\n18:30 in the library annex. It agreed\nto move the summer fair from Saturday\n13 June to Saturday 20 June.")
        #expect(SummaryCheck.holds("The board met on Tuesday 3 March at 18:30 in the library annex.", in: minutes))
    }

    @Test func timesAreReadInEachLanguagesWay() {
        #expect(SummaryCheck.times(in: "10:00, 10 h, 9 h 30 and 14h") == [600, 570, 840])
        #expect(SummaryCheck.times(in: "two hours, 2 hours, 18 March 2027") == [])
    }
}
