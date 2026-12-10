import Foundation
import Testing
@testable import PaperTackAI

/// `ScheduleCheck` on written sentences: the measure itself must be right
/// before a model's summaries are counted with it.
@Suite struct ScheduleCheckTests {
    private func schedule(_ name: String) throws -> EvaluationFixtures.Schedule {
        try #require(EvaluationFixtures.schedules.first(where: { $0.name == name }))
    }

    private func items(_ point: String, _ name: String) throws -> [String] {
        ScheduleCheck.misplaced(point, in: try schedule(name)).map(\.item)
    }

    @Test func theSetIsFifteenPapersOfFiveKindsInThreeLanguages() {
        let all = EvaluationFixtures.schedules
        #expect(all.count == 15)
        #expect(Set(all.map(\.name)).count == 15)
        for language in ["en", "fr", "es"] {
            #expect(Set(all.filter { $0.language == language }.map(\.kind)).count == 5, "\(language)")
        }
        for schedule in all {
            #expect((2...3).contains(schedule.days.count), "\(schedule.name)")
            // Every heading and row is on the page as written, under its
            // day; with the day on each row, no heading is left.
            let lines = schedule.pages.flatMap { $0 }
            var position = 0
            for day in schedule.days {
                for line in [day.heading] + day.items.map(\.line) {
                    let found = lines[position...].firstIndex(of: line)
                    #expect(found != nil, "\(schedule.name): \(line)")
                    position = (found ?? position) + 1
                }
            }
            let carried = schedule.pagesWithTheDayOnEachRow.flatMap { $0 }
            #expect(carried.count == lines.count - schedule.days.count, "\(schedule.name)")
            for day in schedule.days {
                #expect(!carried.contains(day.heading), "\(schedule.name)")
                for item in day.items { #expect(carried.contains("\(day.heading), \(item.line)"), "\(schedule.name): \(item.line)") }
            }
            #expect(schedule.pages.count == schedule.pagesWithTheDayOnEachRow.count, "\(schedule.name)")
        }
    }

    @Test func anItemUnderItsOwnDayIsRight() throws {
        #expect(try items("On Monday the team reviews the second-quarter results, the roadmap and the mobile app budget.",
                          "en meeting agenda").isEmpty)
        #expect(try items("Monday covers results, the roadmap and the budget, while Tuesday covers support tickets, hiring and actions.",
                          "en meeting agenda").isEmpty)
        #expect(try items("Le programme comprend le bilan de l’automne le mardi, le budget publicitaire le mardi après-midi, et la "
                          + "refonte du site web le mercredi.", "fr meeting agenda").isEmpty)
        #expect(try items("El martes se revisan los resultados y las metas de ventas, y el miércoles el sistema de pedidos.",
                          "es meeting agenda").isEmpty)
    }

    @Test func anItemUnderAnotherDayIsMisplaced() throws {
        #expect(try items("On Monday the team reviews results and the roadmap; on Tuesday it sets the mobile app budget and reviews "
                          + "support tickets.", "en meeting agenda") == ["13:30  Mobile app budget"])
        // The shape of the slip in the App Store sample's French summary.
        #expect(try items("Le programme comprend le bilan de l’automne le mardi, le budget publicitaire le mercredi matin, et la "
                          + "clôture le mercredi après-midi.", "fr meeting agenda") == ["13 h 30  Budget publicitaire"])
        #expect(try items("El martes se revisan los resultados y las metas de ventas, y el miércoles el presupuesto de publicidad.",
                          "es meeting agenda") == ["13:30  Presupuesto de publicidad"])
        #expect(try items("The trip starts with the flight from London on Friday 3 September and a walking tour on Saturday.",
                          "en travel itinerary") == ["3:00 pm  Walking tour of the old town"])
        let found = ScheduleCheck.misplaced("Biology is on Monday.", in: try schedule("en class timetable"))
        #expect(found == [ScheduleCheck.Misplaced(item: "8:45  Biology, Lab 2", said: ["Monday"], truth: ["Wednesday"])])
    }

    /// Sentences Apple's model wrote (2026-12-10) that the first keys got
    /// wrong: a word of one item inside another item's own words.
    @Test func anItemsWordInsideAnotherItemIsNotThatItem() throws {
        #expect(try items("Jeudi 7 octobre, une table ronde sur l'ouverture des bibliothèques rurales aura lieu à 9 h 30, suivie d'un "
                          + "atelier sur les clubs de lecture pour adolescents à 11 h 15.", "fr conference programme").isEmpty)
        #expect(try items("Jeudi 7 octobre, la conférence d’ouverture d'Amina Diallo aura lieu à 10 h.", "fr conference programme")
                == ["10 h  Conférence d’ouverture : Lire à l’ère numérique, Amina Diallo"])
    }

    @Test func daysNamedTogetherAreRightForAnyOfThem() throws {
        #expect(try items("The product team meets on 14 and 15 June 2027 to agree the roadmap and review support tickets.",
                          "en meeting agenda").isEmpty)
        #expect(try items("L’équipe se réunit les 9 et 10 novembre 2027 pour fixer le budget publicitaire et décider de la refonte du "
                          + "site web.", "fr meeting agenda").isEmpty)
        #expect(try items("El equipo se reúne el 9 y 10 de noviembre de 2027 para fijar las metas y elegir el sistema de pedidos.",
                          "es meeting agenda").isEmpty)
        // "From … to …" takes in the day between.
        #expect(try items("The conference runs from 6 to 8 October with talks, workshops and a visit to the city archive.",
                          "en conference programme").isEmpty)
        #expect(try items("Du 6 au 8 octobre, le colloque propose des ateliers et une visite des archives de la ville.",
                          "fr conference programme").isEmpty)
        // Someone who works both days is right on either.
        #expect(try items("Lena Fischer works in the kitchen on Saturday and on the till on Sunday.", "en shift roster").isEmpty)
        #expect(try items("Sam Okafor and Lena Fischer open on Sunday.", "en shift roster") == ["7:00–15:00  Sam Okafor, till"])
    }

    @Test func aPointIsCountedWhenItNamesADayOrATime() throws {
        let agenda = try schedule("en meeting agenda")
        #expect(ScheduleCheck.namesADayOrATime("Hiring for the support team is discussed on Tuesday.", in: agenda))
        #expect(ScheduleCheck.namesADayOrATime("The meeting is on 14 and 15 June 2027.", in: agenda))
        #expect(ScheduleCheck.namesADayOrATime("Lunch is served at 12:15.", in: agenda))
        #expect(ScheduleCheck.namesADayOrATime("The second day ends with actions.", in: agenda))
        #expect(!ScheduleCheck.namesADayOrATime("The aims are to agree the roadmap and decide the budget.", in: agenda))
        #expect(try items("The aims are to agree the roadmap and decide the budget.", "en meeting agenda").isEmpty)
    }

    @Test func aRunOfDatesIsWrittenOut() {
        #expect(ScheduleCheck.datesWrittenOut("on 14 and 15 june 2027") == "on 14 june and 15 june 2027")
        #expect(ScheduleCheck.datesWrittenOut("el 9 y 10 de noviembre") == "el 9 de noviembre y 10 de noviembre")
        #expect(ScheduleCheck.datesWrittenOut("du 2 au 4 juillet") == "du 2 juillet au 4 juillet")
        #expect(ScheduleCheck.datesWrittenOut("june 14 and 15") == "june 14 and june 15")
        #expect(ScheduleCheck.datesWrittenOut("at 9:00 and 10:30 the team meets") == "at 9:00 and 10:30 the team meets")
    }
}
