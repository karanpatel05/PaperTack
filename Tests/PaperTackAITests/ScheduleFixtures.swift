import Foundation
@testable import PaperTackAI

/// Schedules under two or three day headings, with the truth for each
/// item's day: fifteen synthetic papers in English, French and Spanish, of
/// five everyday kinds (a meeting agenda, a travel itinerary, a class
/// timetable, a shift roster, a conference programme).
///
/// Why: Apple's model summarised the App Store sample plan in French with
/// Thursday's planning on Friday, the same way on every take (2026-12-09).
/// It folds a schedule's days into one sentence and an item changes day.
/// `AIEvaluationTests.scheduleSummaries` counts how often, per paper and per
/// point that names a day or a time; `ScheduleCheck` is the first pass and
/// every point is printed to be read.
extension EvaluationFixtures {
    struct Schedule {
        struct Item {
            /// The row as the page writes it.
            let line: String
            /// What a summary may call the item, as `ScheduleCheck` folds
            /// text (small letters, no accents): the start of a word or of a
            /// few words, any one of them enough.
            let keys: [String]
        }

        struct Day {
            /// The heading as the page writes it.
            let heading: String
            /// What a summary may call the day, folded, as whole words:
            /// "thursday", "18 march". "The first day", "day 2", "the last
            /// day" and their French and Spanish are added by `names(of:)`.
            let names: [String]
            let items: [Item]
        }

        let name: String
        let language: String
        let kind: String
        /// The page before the schedule; empty when the schedule starts the
        /// paper.
        let before: [String]
        /// The lines above the first day heading.
        let title: [String]
        let days: [Day]
        /// The page after the schedule; empty when it ends the paper.
        let after: [String]
        /// A conference programme prints each day on a page of its own.
        var aDayToAPage = false

        /// The paper as written: rows under their day's heading.
        var pages: [[String]] { pages(schedule: days.map { [$0.heading] + $0.items.map(\.line) }) }

        /// An experiment only, not what the engine does: the headings gone
        /// and each row carrying its own day ("Thursday 18 March, 10:00
        /// Autumn release planning").
        var pagesWithTheDayOnEachRow: [[String]] {
            pages(schedule: days.map { day in day.items.map { "\(day.heading), \($0.line)" } })
        }

        private func pages(schedule: [[String]]) -> [[String]] {
            var result: [[String]] = before.isEmpty ? [] : [before]
            if aDayToAPage {
                for (index, day) in schedule.enumerated() { result.append((index == 0 ? title : []) + day) }
            } else {
                result.append(title + schedule.flatMap { $0 })
            }
            if !after.isEmpty { result.append(after) }
            return result
        }

        /// Every name of day `index`: its own, and its place in the run.
        func names(of index: Int) -> [String] {
            let places: [[String]]
            switch language {
            case "fr":
                places = [["premier jour", "premiere journee", "jour 1"], ["deuxieme jour", "deuxieme journee", "jour 2"],
                          ["troisieme jour", "troisieme journee", "jour 3"]]
            case "es":
                places = [["primer dia", "dia 1"], ["segundo dia", "dia 2"], ["tercer dia", "dia 3"]]
            default:
                places = [["first day", "day one", "day 1"], ["second day", "day two", "day 2"],
                          ["third day", "day three", "day 3"]]
            }
            let last = ["fr": ["dernier jour", "derniere journee"], "es": ["ultimo dia"]][language] ?? ["last day", "final day"]
            return days[index].names + (index < places.count ? places[index] : []) + (index == days.count - 1 ? last : [])
        }
    }

    private static func day(_ heading: String, _ names: [String], _ items: [(String, [String])]) -> Schedule.Day {
        Schedule.Day(heading: heading, names: names, items: items.map { Schedule.Item(line: $0.0, keys: $0.1) })
    }

    static let schedules: [Schedule] = [
        // MARK: English
        Schedule(name: "en meeting agenda", language: "en", kind: "meeting agenda", before: [
            "Quarterly Planning Meeting", "Product team · Q3 2027",
            "The product team meets on 14 and 15 June 2027 in the Harbour Room on the fourth floor. Nine people attend; Priya Nair chairs.",
            "Aims", "• Agree the roadmap for the third quarter.", "• Decide the budget for the mobile app.",
            "• Review the support tickets from the spring.",
        ], title: ["Agenda"], days: [
            day("Monday 14 June", ["monday", "14 june", "june 14"], [
                ("9:00  Welcome and second-quarter results", ["results", "welcome"]),
                ("10:30  Roadmap for the third quarter", ["roadmap"]),
                ("13:30  Mobile app budget", ["budget"]),
                ("16:00  Open questions", ["open questions"]),
            ]),
            day("Tuesday 15 June", ["tuesday", "15 june", "june 15"], [
                ("9:30  Support ticket review", ["support ticket", "ticket"]),
                ("11:00  Hiring for the support team", ["hiring"]),
                ("14:00  Actions and close", ["actions"]),
            ]),
        ], after: [
            "Practical details", "Lunch is served in the canteen at 12:15 on both days.",
            "Send changes to the agenda to Priya Nair by 7 June.",
        ]),
        Schedule(name: "en travel itinerary", language: "en", kind: "travel itinerary", before: [
            "Lisbon Trip Itinerary", "Two travellers · September 2027",
            "A long weekend in Lisbon from 3 to 5 September 2027, staying two nights at Hotel Alfama in the old town.",
            "Booking reference: LIS-48213. All times are local.",
        ], title: ["Itinerary"], days: [
            day("Friday 3 September", ["friday", "3 september", "september 3"], [
                ("6:40 am  Flight TP 1351 from London Heathrow to Lisbon", ["tp 1351", "heathrow", "flight from london", "flight to lisbon", "fly to lisbon"]),
                ("11:00 am  Check in at Hotel Alfama", ["check in", "check-in", "checking in"]),
                ("3:00 pm  Walking tour of the old town", ["walking tour"]),
                ("8:00 pm  Dinner at Casa do Fado", ["fado", "dinner"]),
            ]),
            day("Saturday 4 September", ["saturday", "4 september", "september 4"], [
                ("9:15 am  Train to Sintra", ["sintra"]),
                ("1:00 pm  Lunch in the palace gardens", ["palace"]),
                ("6:30 pm  Return train to Lisbon", ["return train"]),
            ]),
            day("Sunday 5 September", ["sunday", "5 september", "september 5"], [
                ("10:00 am  Tile museum", ["tile museum", "museum"]),
                ("12:00 pm  Check out of the hotel", ["check out", "check-out", "checking out"]),
                ("4:20 pm  Flight TP 1366 to London Heathrow", ["tp 1366", "flight to london", "flight home", "flight back", "return flight", "fly home", "fly back"]),
            ]),
        ], after: [
            "Good to know", "The hotel keeps luggage after check-out until 3:00 pm.",
            "The walking tour meets at the fountain in Rossio square. Wear flat shoes.",
        ]),
        Schedule(name: "en class timetable", language: "en", kind: "class timetable", before: [], title: [
            "Year 9 Revision Week", "Timetable for class 9B · Hillside School", "Each lesson lasts 90 minutes. Bring your own calculator.",
        ], days: [
            day("Monday", ["monday"], [
                ("8:45  Mathematics, Room 12", ["math"]),
                ("10:30  Chemistry, Lab 2", ["chemistry"]),
                ("13:15  History, Room 7", ["history"]),
            ]),
            day("Tuesday", ["tuesday"], [
                ("8:45  English literature, Room 4", ["english", "literature"]),
                ("10:30  Physics, Lab 1", ["physics"]),
                ("13:15  Geography, Room 7", ["geography"]),
            ]),
            day("Wednesday", ["wednesday"], [
                ("8:45  Biology, Lab 2", ["biology"]),
                ("10:30  French, Room 9", ["french"]),
                ("13:15  Music, Hall", ["music"]),
            ]),
        ], after: []),
        Schedule(name: "en shift roster", language: "en", kind: "shift roster", before: [], title: [
            "Harbour Lane Café", "Weekend shift roster", "Swap a shift only with the manager’s agreement. Manager: Ruth Hale.",
        ], days: [
            day("Saturday 12 June", ["saturday", "12 june", "june 12"], [
                ("7:00–15:00  Sam Okafor, till", ["okafor"]),
                ("7:00–15:00  Lena Fischer, kitchen", ["fischer", "lena"]),
                ("15:00–22:00  Marco Ruiz, till", ["ruiz", "marco"]),
            ]),
            day("Sunday 13 June", ["sunday", "13 june", "june 13"], [
                ("8:00–16:00  Dana Whitfield, till", ["whitfield", "dana"]),
                ("8:00–16:00  Tom Ellis, kitchen", ["ellis"]),
                // Lena works both days: either day is right for her.
                ("16:00–21:00  Lena Fischer, till", ["fischer", "lena"]),
            ]),
        ], after: []),
        Schedule(name: "en conference programme", language: "en", kind: "conference programme", before: [
            "Northern Libraries Conference 2027", "6 to 8 October 2027 · Leeds Central Library",
            "Three days for the people who run public libraries in the north: talks, workshops and a visit to the city archive.",
            "Registration costs £180 and includes lunch on each day.",
        ], title: ["Programme"], days: [
            day("Day 1 · Wednesday 6 October", ["wednesday", "6 october", "october 6"], [
                ("9:00  Registration and coffee", ["registration"]),
                ("10:00  Opening keynote: Libraries after the cuts, Dr Amina Yusuf", ["keynote", "yusuf"]),
                ("13:30  Workshop: Digitising local newspapers", ["digitis", "digitiz", "newspaper"]),
                ("18:00  Welcome reception", ["reception"]),
            ]),
            day("Day 2 · Thursday 7 October", ["thursday", "7 october", "october 7"], [
                ("9:30  Panel: Keeping rural branches open", ["panel", "rural"]),
                ("11:15  Workshop: Reading groups for teenagers", ["teenager", "reading group"]),
                ("14:00  Visit to the city archive", ["archive"]),
                ("19:30  Conference dinner", ["dinner"]),
            ]),
            day("Day 3 · Friday 8 October", ["friday", "8 october", "october 8"], [
                ("9:30  Members’ annual meeting", ["annual meeting"]),
                ("11:00  Closing talk: What we learned", ["closing"]),
                ("12:30  Farewell lunch", ["farewell"]),
            ]),
        ], after: [], aDayToAPage: true),

        // MARK: French
        Schedule(name: "fr meeting agenda", language: "fr", kind: "meeting agenda", before: [
            "Réunion de planification", "Équipe marketing · Automne 2027",
            "L’équipe marketing se réunit les 9 et 10 novembre 2027 dans la salle Champlain, au troisième étage. Huit personnes y participent; Élise Gagnon préside.",
            "Objectifs", "• Arrêter le calendrier des campagnes de 2028.", "• Fixer le budget publicitaire.",
            "• Décider de la refonte du site web.",
        ], title: ["Ordre du jour"], days: [
            day("Mardi 9 novembre", ["mardi", "9 novembre"], [
                ("9 h  Accueil et bilan de l’automne", ["bilan", "accueil"]),
                ("10 h 30  Calendrier des campagnes de 2028", ["calendrier", "campagne"]),
                ("13 h 30  Budget publicitaire", ["budget"]),
                ("16 h  Questions diverses", ["questions diverses"]),
            ]),
            day("Mercredi 10 novembre", ["mercredi", "10 novembre"], [
                ("9 h 30  Refonte du site web", ["refonte", "site web"]),
                ("11 h  Embauche d’un graphiste", ["graphiste", "embauch"]),
                ("14 h  Plan d’action et clôture", ["plan d'action", "cloture"]),
            ]),
        ], after: [
            "Détails pratiques", "Le dîner est servi à la cafétéria à 12 h les deux jours.",
            "Envoyez vos changements à l’ordre du jour à Élise Gagnon avant le 2 novembre.",
        ]),
        Schedule(name: "fr travel itinerary", language: "fr", kind: "travel itinerary", before: [
            "Voyage à Québec", "Deux voyageurs · Juillet 2027",
            "Une longue fin de semaine à Québec du 2 au 4 juillet 2027, avec deux nuits à l’Auberge Saint-Louis, dans le Vieux-Québec.",
            "Numéro de réservation : QC-48213.",
        ], title: ["Itinéraire"], days: [
            day("Vendredi 2 juillet", ["vendredi", "2 juillet"], [
                ("7 h 15  Train de Montréal à Québec", ["train de montreal", "depart de montreal", "train pour quebec", "train vers quebec"]),
                ("11 h  Installation à l’Auberge Saint-Louis", ["installation"]),
                ("14 h  Visite guidée du Vieux-Québec", ["visite guidee"]),
                ("19 h 30  Souper au restaurant Le Lapin Sauté", ["souper", "lapin"]),
            ]),
            day("Samedi 3 juillet", ["samedi", "3 juillet"], [
                ("9 h  Excursion à l’île d’Orléans", ["orleans", "excursion"]),
                ("13 h  Dîner à la cidrerie", ["cidrerie"]),
                ("17 h  Musée de la civilisation", ["musee"]),
            ]),
            day("Dimanche 4 juillet", ["dimanche", "4 juillet"], [
                ("10 h  Promenade sur les plaines d’Abraham", ["abraham", "promenade"]),
                ("12 h  Départ de l’auberge", ["depart de l'auberge", "quitter l'auberge"]),
                ("15 h 40  Train de retour vers Montréal", ["train de retour", "retour vers montreal", "retour a montreal"]),
            ]),
        ], after: [
            "À savoir", "L’auberge garde les bagages après le départ jusqu’à 15 h.",
            "La visite guidée part de la place d’Armes. Prévoyez de bonnes chaussures.",
        ]),
        Schedule(name: "fr class timetable", language: "fr", kind: "class timetable", before: [], title: [
            "Semaine de révision", "Horaire du groupe 32 · École secondaire des Érables",
            "Chaque cours dure 75 minutes. Apportez votre calculatrice.",
        ], days: [
            day("Lundi 7 juin", ["lundi", "7 juin"], [
                ("8 h 30  Mathématiques, local 204", ["math"]),
                ("10 h 15  Chimie, laboratoire 2", ["chimie"]),
                ("13 h  Histoire, local 110", ["histoire"]),
            ]),
            day("Mardi 8 juin", ["mardi", "8 juin"], [
                ("8 h 30  Français, local 115", ["francais"]),
                ("10 h 15  Physique, laboratoire 1", ["physique"]),
                ("13 h  Géographie, local 110", ["geographie"]),
            ]),
            day("Mercredi 9 juin", ["mercredi", "9 juin"], [
                ("8 h 30  Biologie, laboratoire 2", ["biologie"]),
                ("10 h 15  Anglais, local 208", ["anglais"]),
                ("13 h  Musique, auditorium", ["musique"]),
            ]),
        ], after: []),
        Schedule(name: "fr shift roster", language: "fr", kind: "shift roster", before: [], title: [
            "Boulangerie du Marché", "Horaire de la fin de semaine",
            "Un échange de quart se fait seulement avec l’accord de la gérante, Ruth Hallé.",
        ], days: [
            day("Samedi 12 juin", ["samedi", "12 juin"], [
                ("6 h – 14 h  Chloé Bergeron, caisse", ["bergeron", "chloe"]),
                ("6 h – 14 h  Karim Haddad, fournil", ["haddad", "karim"]),
                ("14 h – 19 h  Julien Roy, caisse", ["julien"]),
            ]),
            day("Dimanche 13 juin", ["dimanche", "13 juin"], [
                ("7 h – 13 h  Maude Tremblay, caisse", ["tremblay", "maude"]),
                // Karim works both days: either day is right for him.
                ("7 h – 13 h  Karim Haddad, fournil", ["haddad", "karim"]),
                ("13 h – 17 h  Sophie Lavoie, caisse", ["lavoie", "sophie"]),
            ]),
        ], after: []),
        Schedule(name: "fr conference programme", language: "fr", kind: "conference programme", before: [
            "Colloque des bibliothèques du Nord 2027", "Du 6 au 8 octobre 2027 · Bibliothèque centrale de Lille",
            "Trois jours pour celles et ceux qui font vivre les bibliothèques publiques du Nord : conférences, ateliers et une visite des archives de la ville.",
            "L’inscription coûte 180 € et comprend le déjeuner de chaque jour.",
        ], title: ["Programme"], days: [
            day("Mercredi 6 octobre", ["mercredi", "6 octobre"], [
                ("9 h  Accueil et inscription", ["accueil"]),
                // Not "ouverture" alone: the model wrote Thursday's round table as
                // "une table ronde sur l'ouverture des bibliothèques rurales".
                ("10 h  Conférence d’ouverture : Lire à l’ère numérique, Amina Diallo", ["conference d'ouverture", "diallo"]),
                ("13 h 30  Atelier : numériser les journaux locaux", ["numeris", "journaux"]),
                ("18 h  Cocktail de bienvenue", ["cocktail"]),
            ]),
            day("Jeudi 7 octobre", ["jeudi", "7 octobre"], [
                ("9 h 30  Table ronde : garder les bibliothèques rurales ouvertes", ["table ronde", "rurales"]),
                ("11 h 15  Atelier : clubs de lecture pour adolescents", ["adolescent", "clubs de lecture", "club de lecture"]),
                ("14 h  Visite des archives de la ville", ["visite des archives", "visite aux archives"]),
                ("19 h 30  Banquet du colloque", ["banquet"]),
            ]),
            day("Vendredi 8 octobre", ["vendredi", "8 octobre"], [
                ("9 h 30  Assemblée générale des membres", ["assemblee"]),
                ("11 h  Conférence de clôture : ce que nous avons appris", ["cloture"]),
                ("12 h 30  Déjeuner d’au revoir", ["au revoir"]),
            ]),
        ], after: []),

        // MARK: Spanish
        Schedule(name: "es meeting agenda", language: "es", kind: "meeting agenda", before: [
            "Reunión de planeación", "Equipo de ventas · Otoño de 2027",
            "El equipo de ventas se reúne el 9 y 10 de noviembre de 2027 en la sala Reforma, en el tercer piso. Asisten ocho personas; preside Lucía Herrera.",
            "Objetivos", "• Fijar las metas de ventas de 2028.", "• Definir el presupuesto de publicidad.",
            "• Elegir el nuevo sistema de pedidos.",
        ], title: ["Orden del día"], days: [
            day("Martes 9 de noviembre", ["martes", "9 de noviembre"], [
                ("9:00  Bienvenida y resultados del otoño", ["resultados", "bienvenida"]),
                ("10:30  Metas de ventas de 2028", ["metas"]),
                ("13:30  Presupuesto de publicidad", ["presupuesto"]),
                ("16:00  Asuntos varios", ["asuntos varios"]),
            ]),
            day("Miércoles 10 de noviembre", ["miercoles", "10 de noviembre"], [
                ("9:30  Nuevo sistema de pedidos", ["sistema de pedidos", "pedidos"]),
                ("11:00  Contratación de dos vendedores", ["contratacion", "vendedores"]),
                ("14:00  Plan de acción y cierre", ["plan de accion", "cierre"]),
            ]),
        ], after: [
            "Detalles prácticos", "La comida se sirve en el comedor a las 14:30 los dos días.",
            "Envía tus cambios al orden del día a Lucía Herrera antes del 2 de noviembre.",
        ]),
        Schedule(name: "es travel itinerary", language: "es", kind: "travel itinerary", before: [
            "Viaje a Oaxaca", "Dos viajeros · Julio de 2027",
            "Un fin de semana largo en Oaxaca del 2 al 4 de julio de 2027, con dos noches en el Hotel Casa Antigua, en el centro histórico.",
            "Clave de reservación: OAX-48213.",
        ], title: ["Itinerario"], days: [
            day("Viernes 2 de julio", ["viernes", "2 de julio"], [
                ("6:50  Vuelo AM 2046 de Ciudad de México a Oaxaca", ["am 2046", "vuelo de ida", "vuelo a oaxaca", "vuelo de ciudad de mexico"]),
                ("10:30  Registro en el Hotel Casa Antigua", ["registro"]),
                ("13:00  Recorrido a pie por el centro histórico", ["recorrido"]),
                ("20:00  Cena en el restaurante Los Danzantes", ["cena", "danzantes"]),
            ]),
            day("Sábado 3 de julio", ["sabado", "3 de julio"], [
                ("8:30  Excursión a Monte Albán", ["monte alban", "excursion"]),
                ("14:00  Comida en el mercado 20 de Noviembre", ["mercado"]),
                ("17:30  Taller de textiles en Teotitlán del Valle", ["textiles", "teotitlan"]),
            ]),
            day("Domingo 4 de julio", ["domingo", "4 de julio"], [
                ("10:00  Museo de las Culturas de Oaxaca", ["museo"]),
                ("12:00  Salida del hotel", ["salida del hotel", "dejar el hotel"]),
                ("16:15  Vuelo AM 2051 a Ciudad de México", ["am 2051", "vuelo de regreso", "vuelo a ciudad de mexico", "regreso a ciudad de mexico"]),
            ]),
        ], after: [
            "Para tener en cuenta", "El hotel guarda el equipaje después de la salida hasta las 15:00.",
            "El recorrido a pie sale del zócalo. Lleva zapatos cómodos.",
        ]),
        Schedule(name: "es class timetable", language: "es", kind: "class timetable", before: [], title: [
            "Semana de repaso", "Horario del grupo 3.º B · Secundaria Benito Juárez", "Cada clase dura 90 minutos. Trae tu calculadora.",
        ], days: [
            day("Lunes", ["lunes"], [
                ("8:00  Matemáticas, aula 12", ["matematicas"]),
                ("9:45  Química, laboratorio 2", ["quimica"]),
                ("12:00  Historia, aula 7", ["historia"]),
            ]),
            day("Martes", ["martes"], [
                ("8:00  Español, aula 4", ["espanol"]),
                ("9:45  Física, laboratorio 1", ["fisica"]),
                ("12:00  Geografía, aula 7", ["geografia"]),
            ]),
            day("Miércoles", ["miercoles"], [
                ("8:00  Biología, laboratorio 2", ["biologia"]),
                ("9:45  Inglés, aula 9", ["ingles"]),
                ("12:00  Música, auditorio", ["musica"]),
            ]),
        ], after: []),
        Schedule(name: "es shift roster", language: "es", kind: "shift roster", before: [], title: [
            "Cafetería La Esquina", "Turnos del fin de semana",
            "Los cambios de turno se hacen solo con el visto bueno de la gerente, Ruth Salas.",
        ], days: [
            day("Sábado 12 de junio", ["sabado", "12 de junio"], [
                ("7:00–15:00  Sofía Mendoza, caja", ["mendoza", "sofia"]),
                ("7:00–15:00  Diego Castillo, cocina", ["castillo", "diego"]),
                ("15:00–22:00  Valeria Núñez, caja", ["nunez", "valeria"]),
            ]),
            day("Domingo 13 de junio", ["domingo", "13 de junio"], [
                ("8:00–16:00  Andrés Paredes, caja", ["paredes", "andres"]),
                // Diego works both days: either day is right for him.
                ("8:00–16:00  Diego Castillo, cocina", ["castillo", "diego"]),
                ("16:00–21:00  Mariana Soto, caja", ["soto", "mariana"]),
            ]),
        ], after: []),
        Schedule(name: "es conference programme", language: "es", kind: "conference programme", before: [
            "Congreso de Bibliotecas del Norte 2027", "Del 6 al 8 de octubre de 2027 · Biblioteca Central de Monterrey",
            "Tres días para quienes sostienen las bibliotecas públicas del norte: conferencias, talleres y una visita al archivo municipal.",
            "La inscripción cuesta $1,800 e incluye la comida de cada día.",
        ], title: ["Programa"], days: [
            day("Día 1 · Miércoles 6 de octubre", ["miercoles", "6 de octubre"], [
                ("9:00  Registro y café", ["registro"]),
                ("10:00  Conferencia inaugural: Leer en la era digital, Amina Salas", ["inaugural", "salas"]),
                ("13:30  Taller: digitalizar los periódicos locales", ["digitaliz", "periodicos"]),
                ("18:00  Recepción de bienvenida", ["recepcion"]),
            ]),
            day("Día 2 · Jueves 7 de octubre", ["jueves", "7 de octubre"], [
                ("9:30  Mesa redonda: mantener abiertas las bibliotecas rurales", ["mesa redonda", "rurales"]),
                ("11:15  Taller: clubes de lectura para adolescentes", ["adolescentes", "clubes de lectura"]),
                ("14:00  Visita al archivo municipal", ["visita al archivo"]),
                ("19:30  Cena del congreso", ["cena"]),
            ]),
            day("Día 3 · Viernes 8 de octubre", ["viernes", "8 de octubre"], [
                ("9:30  Asamblea anual de socios", ["asamblea"]),
                ("11:00  Conferencia de clausura: lo que aprendimos", ["clausura"]),
                ("12:30  Comida de despedida", ["despedida"]),
            ]),
        ], after: [], aDayToAPage: true),
    ]
}
