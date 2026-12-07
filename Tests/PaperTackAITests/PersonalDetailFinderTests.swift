import Foundation
import NaturalLanguage
import Testing
import PaperTackCore
@testable import PaperTackAI

/// People's names, places and organisations for Find & Redact, measured on
/// synthetic sentences in English, French and Spanish whose entities are
/// known. Invented people and businesses; real cities.
@Suite struct PersonalDetailFinderTests {
    struct Sentence {
        let text: String
        let truth: [(String, PersonalDetailKind)]
    }

    static let sentences: [String: [Sentence]] = [
        "en": [
            Sentence(text: "Maya Okafor met Daniel Brooks in Portsmouth to discuss the new library.",
                     truth: [("Maya Okafor", .personalName), ("Daniel Brooks", .personalName), ("Portsmouth", .place)]),
            Sentence(text: "The contract with Fieldstone Design was signed in Bristol on Monday.",
                     truth: [("Fieldstone Design", .organization), ("Bristol", .place)]),
            Sentence(text: "Please send the slides to Tom Ellis before the meeting in Leeds.",
                     truth: [("Tom Ellis", .personalName), ("Leeds", .place)]),
            Sentence(text: "Ruth Hale, chair of the Riverside Garden Club, thanked the volunteers.",
                     truth: [("Ruth Hale", .personalName), ("Riverside Garden Club", .organization)]),
            Sentence(text: "Our accountant at Northwind Joinery will call you from Manchester.",
                     truth: [("Northwind Joinery", .organization), ("Manchester", .place)]),
        ],
        "fr": [
            Sentence(text: "Camille Durand a rencontré Julien Moreau à Lyon pour parler du projet.",
                     truth: [("Camille Durand", .personalName), ("Julien Moreau", .personalName), ("Lyon", .place)]),
            Sentence(text: "Le contrat avec l’Atelier Vernier a été signé à Nantes lundi.",
                     truth: [("Atelier Vernier", .organization), ("Nantes", .place)]),
            Sentence(text: "Merci d’envoyer les diapositives à Thomas Ellis avant la réunion de Bordeaux.",
                     truth: [("Thomas Ellis", .personalName), ("Bordeaux", .place)]),
            Sentence(text: "Ruth Hale, présidente de l’association Jardins du Fleuve, a remercié les bénévoles.",
                     truth: [("Ruth Hale", .personalName), ("Jardins du Fleuve", .organization)]),
            Sentence(text: "Notre comptable chez Éditions du Phare vous appellera depuis Marseille.",
                     truth: [("Éditions du Phare", .organization), ("Marseille", .place)]),
        ],
        "es": [
            Sentence(text: "Lucía Fernández se reunió con Javier Núñez en Sevilla para hablar del proyecto.",
                     truth: [("Lucía Fernández", .personalName), ("Javier Núñez", .personalName), ("Sevilla", .place)]),
            Sentence(text: "El contrato con Carpintería Robles se firmó en Valencia el lunes.",
                     truth: [("Carpintería Robles", .organization), ("Valencia", .place)]),
            Sentence(text: "Envíe las diapositivas a Tomás Ellis antes de la reunión de Bilbao.",
                     truth: [("Tomás Ellis", .personalName), ("Bilbao", .place)]),
            Sentence(text: "Ruth Hale, presidenta de la asociación Jardines del Río, dio las gracias a los voluntarios.",
                     truth: [("Ruth Hale", .personalName), ("Jardines del Río", .organization)]),
            Sentence(text: "Nuestro contable de Grupo Alameda le llamará desde Málaga.",
                     truth: [("Grupo Alameda", .organization), ("Málaga", .place)]),
        ],
    ]

    static let all = Set(PersonalDetailKind.allCases)

    /// As find reads a page: accents and width folded away, capitals kept.
    static func cased(_ text: String) -> String {
        PageSearchText(pageString: text).cased
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    struct Score: CustomStringConvertible {
        var truth = 0, found = 0, foundRight = 0, truthFound = 0
        var perKind: [PersonalDetailKind: (truth: Int, found: Int)] = [:]
        var recall: Double { Double(truthFound) / Double(max(truth, 1)) }
        var precision: Double { Double(foundRight) / Double(max(found, 1)) }
        var description: String {
            let kinds = PersonalDetailKind.allCases.map { kind in
                let k = perKind[kind] ?? (0, 0)
                return "\(kind.rawValue) \(k.found)/\(k.truth)"
            }.joined(separator: ", ")
            return String(format: "recall %.0f%% (%d/%d) | precision %.0f%% (%d/%d) | as the right kind: %@",
                          recall * 100, truthFound, truth, precision * 100, foundRight, found, kinds)
        }
    }

    /// Recall and precision over a language's sentences: a truth entity is
    /// found when some detail has exactly its words (accents aside); a
    /// detail is right when it is exactly some truth entity's words.
    static func score(_ code: String, _ read: (String) -> [PersonalDetail]) -> Score {
        var score = Score()
        for sentence in sentences[code] ?? [] {
            let found = read(cased(sentence.text))
            let truth = sentence.truth.map { (fold($0.0), $0.1) }
            score.truth += truth.count
            score.found += found.count
            score.foundRight += found.filter { detail in truth.contains { $0.0 == detail.text } }.count
            score.truthFound += truth.filter { entity in found.contains { $0.text == entity.0 } }.count
            for (text, kind) in truth {
                var k = score.perKind[kind] ?? (0, 0)
                k.truth += 1
                if found.contains(where: { $0.text == text && $0.kind == kind }) { k.found += 1 }
                score.perKind[kind] = k
            }
        }
        return score
    }

    /// What this system's tagger can read, for the record; English always.
    /// iOS 27.0 lists name tagging only once its assets have been asked for
    /// (probed 2026-12-07), so they are asked for first, as Find & Redact
    /// does; then English name tagging must be listed wherever names are read.
    @Test func whatTheTaggerReadsOnThisSystem() async {
        let listedBefore = PersonalDetailFinder.tagsNames(in: .english)
        let reads = await PersonalDetailFinder.prepare()
        for (code, language) in [("en", NLLanguage.english), ("fr", .french), ("es", .spanish)] {
            print("NAMES | \(code): name tagging \(PersonalDetailFinder.tagsNames(in: language) ? "available" : "not available")")
        }
        print("NAMES | English listed before the assets were asked for: \(listedBefore); reads names: \(reads)")
        #expect(!reads || PersonalDetailFinder.tagsNames(in: .english))
    }

    /// The finder in each language, against each reading alone, printed.
    /// What it must keep: most people's names found in every language, the
    /// English reading included for Spanish, which has no reading of its own
    /// here.
    @Test(.enabled(if: PersonalDetailFinder.readsNames(), "this system's tagger reads no names (iOS 27.0)"),
          arguments: ["en", "fr", "es"])
    func namesAreFoundInEachLanguage(_ code: String) {
        let language = NLLanguage(rawValue: code)
        let joined = Self.score(code) { PersonalDetailFinder.details(in: $0, kinds: Self.all) }
        let english = Self.score(code) { PersonalDetailFinder.tagged($0, as: .english, kinds: Self.all) }
        print("NAMES | \(code) | joined  | \(joined)")
        print("NAMES | \(code) | English | \(english)")
        if code != "en", PersonalDetailFinder.tagsNames(in: language) {
            let own = Self.score(code) { PersonalDetailFinder.tagged($0, as: language, kinds: Self.all) }
            print("NAMES | \(code) | own     | \(own)")
            #expect(joined.truthFound >= own.truthFound, "joining lost what the language's own reading found")
        }
        #expect(joined.truthFound >= english.truthFound)
        let people = joined.perKind[.personalName] ?? (0, 0)
        #expect(Double(people.found) / Double(max(people.truth, 1)) >= 0.75, "people's names: \(people.found) of \(people.truth)")
    }

    /// A span is cut to its runs of capitalised words: one the tagger runs on
    /// into the next word is cut back, and two names it joins over the small
    /// word between them come apart (QA, 2026-12-04). A run of one word that
    /// opens sentences is no name.
    @Test func spansAreCutToTheirRunsOfCapitalisedWords() {
        func pieces(_ words: String, in text: String) -> [String] {
            guard let range = text.range(of: words) else { return ["<absent>"] }
            return PersonalDetailFinder.pieces(range, in: text).map { String(text[$0]) }
        }
        let text = "Javier Nunez en Sevilla para hablar"
        #expect(pieces("Sevilla para", in: text) == ["Sevilla"])
        #expect(pieces("en Sevilla para", in: text) == ["Sevilla"])
        #expect(pieces("Javier Nunez en Sevilla", in: text) == ["Javier Nunez", "Sevilla"])
        #expect(pieces("para hablar", in: text) == [])
        #expect(pieces("Banco Santander de Sevilla", in: "en el Banco Santander de Sevilla.") == ["Banco Santander", "Sevilla"])
        #expect(pieces("Bilbao con Iberia", in: "Volamos de Bilbao con Iberia.") == ["Bilbao", "Iberia"])
        for opener in ["Nuestro", "Notre", "Our", "El", "Manana"] {
            #expect(pieces(opener, in: "\(opener) contable") == [], "\(opener)")
        }
        #expect(pieces("La Paz", in: "La Paz es alta.") == ["La Paz"], "a name that starts with an article stays whole")
    }

    /// What the tagger finds never paints a small word or a sentence's
    /// opening word, whatever it tags.
    @Test func noSmallWordOrSentenceOpenerIsOffered() {
        let sentences = ["Abrimos una cuenta en el Banco Santander de Sevilla.", "Volamos de Bilbao con Iberia.",
                         "Nuestro contable de Grupo Alameda le llamará desde Málaga.",
                         "Notre comptable chez Éditions du Phare vous appellera."]
        for sentence in sentences {
            for detail in PersonalDetailFinder.details(in: Self.cased(sentence), kinds: Self.all) {
                let words = detail.text.split(separator: " ")
                #expect(words.allSatisfy { $0.first(where: \.isLetter)?.isUppercase ?? false }, "\(detail.text)")
                #expect(!(words.count == 1 && PersonalDetailFinder.commonOpeners.contains(detail.text.lowercased())), "\(detail.text)")
            }
        }
    }

    /// The check of whether this system's tagger reads names agrees with
    /// what it reads; recorded, since iOS 27.0's reads none (QA).
    @Test func theTaggerCheckAgreesWithTheTagger() {
        let found = PersonalDetailFinder.details(in: "Maria Thompson met David Chen in Chicago.", kinds: [.personalName])
        print("NAMES | this system's tagger reads names: \(PersonalDetailFinder.readsNames()); found \(found.map(\.text))")
        #expect(PersonalDetailFinder.readsNames() == !found.isEmpty)
    }

    /// Only the kinds asked for.
    @Test(.enabled(if: PersonalDetailFinder.readsNames(), "this system's tagger reads no names (iOS 27.0)"))
    func onlyTheKindsAskedFor() {
        let text = Self.cased("Maya Okafor met Daniel Brooks in Portsmouth to discuss the new library.")
        let places = PersonalDetailFinder.details(in: text, kinds: [.place])
        #expect(!places.isEmpty)
        #expect(places.allSatisfy { $0.kind == .place })
        #expect(PersonalDetailFinder.details(in: text, kinds: []).isEmpty)
    }

    /// On a page's search text, the ranges are of its folded text, where
    /// find paints: they cover exactly the name, accents and case folded.
    @Test(.enabled(if: PersonalDetailFinder.readsNames(), "this system's tagger reads no names (iOS 27.0)"))
    func rangesAreOfTheFoldedTextFindPaints() {
        let search = PageSearchText(pageString: "Lucía Fernández se reunió con Javier Núñez en Sevilla.")
        let ranges = PersonalDetailFinder.ranges(in: search, kinds: [.personalName])
        let folded = search.folded as NSString
        let words = ranges.map { folded.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) }
        #expect(words.contains("javier nunez"), "\(words)")
        #expect(words.contains("lucia fernandez"), "\(words)")
    }
}
