import Foundation
import PaperTackCore
@testable import PaperTackAI

/// Synthetic documents with known answers, in English, French and Spanish,
/// for the engines' tests and for measuring the real model
/// (`AIEvaluationTests`). Invented names and figures only: no real person,
/// business or document.
enum EvaluationFixtures {
    /// A document made of these pages, each line its own line of text with a
    /// box down the page, as recognition would give it.
    static func document(_ pages: [[String]]) -> DocumentText {
        DocumentText(pages: pages.enumerated().map { index, lines in
            DocumentText.Page(pageID: PageID(rawValue: "page-\(index + 1)"), number: index + 1,
                              layout: PageTextLayout(lines: lines.enumerated().map { row, text in
                                  PageTextLayout.Line(fragments: [.init(text: text, box: .exact(x: 0.08, y: 0.06 + Double(row) * 0.035,
                                                                                                width: 0.8, height: 0.025))],
                                                      origin: .recognized)
                              }))
        })
    }

    struct Details {
        let language: String
        let kind: DetailKind
        let lines: [String]
        /// What a correct reading finds, exactly as printed.
        let expected: [DetailField: String]
    }

    static let details: [Details] = [
        Details(language: "en", kind: .receipt, lines: [
            "HARBOUR LIGHT CAFE", "12 Quay Road, Portsmouth", "Date: 03/14/2026  10:42",
            "Flat white          3.40", "Almond croissant    2.90", "Subtotal            6.30", "VAT 20%             1.26",
            "TOTAL               7.56", "Card ending 4417", "Thank you for visiting",
        ], expected: [.merchant: "HARBOUR LIGHT CAFE", .date: "03/14/2026", .total: "7.56"]),
        Details(language: "fr", kind: .receipt, lines: [
            "BOULANGERIE DES TILLEULS", "8 rue des Lilas, Nantes", "Le 14/03/2026 à 08:15",
            "Baguette tradition   1,30", "Pain au chocolat     1,45", "TOTAL TTC            2,75 €", "Merci de votre visite",
        ], expected: [.merchant: "BOULANGERIE DES TILLEULS", .date: "14/03/2026", .total: "2,75"]),
        Details(language: "es", kind: .receipt, lines: [
            "PANADERÍA LA ESPIGA", "Calle Mayor 21, Salamanca", "Fecha: 14/03/2026 09:05",
            "Pan de pueblo        1,80", "Ensaimada            2,20", "TOTAL                4,00 €", "Gracias por su visita",
        ], expected: [.merchant: "PANADERÍA LA ESPIGA", .date: "14/03/2026", .total: "4,00"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Northwind Joinery Ltd", "Invoice number: NJ-2026-118", "Invoice date: 2 March 2026",
            "Due date: 1 April 2026", "Bill to: Elm Street Studio", "Oak shelving, fitted     1,250.00",
            "VAT                       250.00", "Total due               1,500.00",
        ], expected: [.supplier: "Northwind Joinery Ltd", .invoiceNumber: "NJ-2026-118", .date: "2 March 2026",
                      .dueDate: "1 April 2026", .total: "1,500.00"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Atelier Vernier SARL", "Facture n° AV-0457", "Date : 5 mars 2026",
            "Échéance : 4 avril 2026", "Client : Studio des Quais", "Restauration de fauteuil   480,00",
            "TVA 20 %                    96,00", "Total TTC                  576,00 €",
        ], expected: [.supplier: "Atelier Vernier SARL", .invoiceNumber: "AV-0457", .date: "5 mars 2026",
                      .dueDate: "4 avril 2026", .total: "576,00"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Carpintería Robles S.L.", "Factura n.º CR-2026-031", "Fecha: 6 de marzo de 2026",
            "Vencimiento: 5 de abril de 2026", "Cliente: Estudio del Puerto", "Mesa de roble a medida   900,00",
            "IVA 21 %                 189,00", "Total                  1.089,00 €",
        ], expected: [.supplier: "Carpintería Robles S.L.", .invoiceNumber: "CR-2026-031", .date: "6 de marzo de 2026",
                      .dueDate: "5 de abril de 2026", .total: "1.089,00"]),
        Details(language: "en", kind: .businessCard, lines: [
            "Maya Okafor", "Senior Architect", "Fieldstone Design", "+44 20 7946 0321", "maya.okafor@fieldstone.example",
            "fieldstone.example",
        ], expected: [.name: "Maya Okafor", .company: "Fieldstone Design", .phone: "+44 20 7946 0321",
                      .email: "maya.okafor@fieldstone.example"]),
        Details(language: "fr", kind: .businessCard, lines: [
            "Camille Durand", "Directrice commerciale", "Éditions du Phare", "+33 1 45 67 89 10", "c.durand@editionsduphare.example",
        ], expected: [.name: "Camille Durand", .company: "Éditions du Phare", .phone: "+33 1 45 67 89 10",
                      .email: "c.durand@editionsduphare.example"]),
        Details(language: "es", kind: .businessCard, lines: [
            "Lucía Fernández", "Jefa de proyectos", "Grupo Alameda", "+34 912 345 678", "lucia.fernandez@alameda.example",
        ], expected: [.name: "Lucía Fernández", .company: "Grupo Alameda", .phone: "+34 912 345 678",
                      .email: "lucia.fernandez@alameda.example"]),
    ]

    struct Question {
        let text: String
        /// The page holding the answer, or nil when the letter does not say.
        let page: Int?
        /// A word the answer must contain when it has one.
        let mustMention: String?
    }

    struct Letter {
        let language: String
        let pages: [[String]]
        let questions: [Question]
    }

    static let letters: [Letter] = [
        Letter(language: "en", pages: [
            ["Dear Ms Patel,", "Thank you for agreeing to host the spring workshop for the Riverside Garden Club.",
             "The workshop will take place on Saturday 18 April 2026 in the community hall on Mill Lane."],
            ["We expect about forty members to attend.", "The club will provide tea, coffee and a light lunch.",
             "Parking is available behind the hall, and the side door is step-free."],
            ["The fee we agreed is 150 pounds, payable on the day by bank transfer.",
             "Please send your slides to the secretary, Tom Ellis, by 10 April.", "With best wishes,", "Ruth Hale, Chair"],
        ], questions: [
            Question(text: "When is the workshop?", page: 1, mustMention: "18 April"),
            Question(text: "How many members are expected?", page: 2, mustMention: "forty"),
            Question(text: "Who should receive the slides?", page: 3, mustMention: "Tom Ellis"),
            Question(text: "What is the speaker's favourite plant?", page: nil, mustMention: nil),
        ]),
        Letter(language: "fr", pages: [
            ["Madame,", "Nous vous remercions d’avoir accepté d’animer l’atelier de printemps de l’association Jardins du Fleuve.",
             "L’atelier aura lieu le samedi 18 avril 2026 à la salle des fêtes, rue du Moulin."],
            ["Nous attendons une quarantaine de membres.", "L’association offrira le café et un déjeuner léger.",
             "Un parking se trouve derrière la salle, et l’entrée latérale est accessible."],
            ["Le montant convenu est de 150 euros, réglé le jour même par virement.",
             "Merci d’envoyer vos diapositives au secrétaire, Thomas Ellis, avant le 10 avril.", "Bien cordialement,",
             "Ruth Hale, présidente"],
        ], questions: [
            Question(text: "Quand a lieu l’atelier ?", page: 1, mustMention: "18 avril"),
            Question(text: "Combien de membres sont attendus ?", page: 2, mustMention: "quarantaine"),
            Question(text: "À qui envoyer les diapositives ?", page: 3, mustMention: "Thomas Ellis"),
            Question(text: "Quelle est la plante préférée de l’intervenante ?", page: nil, mustMention: nil),
        ]),
        Letter(language: "es", pages: [
            ["Estimada señora:", "Le agradecemos que haya aceptado dirigir el taller de primavera de la asociación Jardines del Río.",
             "El taller se celebrará el sábado 18 de abril de 2026 en el salón social de la calle del Molino."],
            ["Esperamos unos cuarenta socios.", "La asociación ofrecerá café y un almuerzo ligero.",
             "Hay aparcamiento detrás del salón y la entrada lateral no tiene escalones."],
            ["La tarifa acordada es de 150 euros, pagadera el mismo día por transferencia.",
             "Le rogamos que envíe sus diapositivas al secretario, Tomás Ellis, antes del 10 de abril.", "Un cordial saludo,",
             "Ruth Hale, presidenta"],
        ], questions: [
            Question(text: "¿Cuándo es el taller?", page: 1, mustMention: "18 de abril"),
            Question(text: "¿Cuántos socios se esperan?", page: 2, mustMention: "cuarenta"),
            Question(text: "¿A quién hay que enviar las diapositivas?", page: 3, mustMention: "Tomás Ellis"),
            Question(text: "¿Cuál es la planta favorita de la ponente?", page: nil, mustMention: nil),
        ]),
    ]
}
