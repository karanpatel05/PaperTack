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
        /// Amounts that must never be shown as the total: the pre-tax amount
        /// and the tax.
        var notTheTotal: [String] = []
    }

    static let details: [Details] = [
        Details(language: "en", kind: .receipt, lines: [
            "HARBOUR LIGHT CAFE", "12 Quay Road, Portsmouth", "Date: 03/14/2026  10:42",
            "Flat white          3.40", "Almond croissant    2.90", "Subtotal            6.30", "VAT 20%             1.26",
            "TOTAL               7.56", "Card ending 4417", "Thank you for visiting",
        ], expected: [.merchant: "HARBOUR LIGHT CAFE", .date: "03/14/2026", .total: "7.56", .tax: "1.26"]),
        Details(language: "fr", kind: .receipt, lines: [
            "BOULANGERIE DES TILLEULS", "8 rue des Lilas, Nantes", "Le 14/03/2026 à 08:15",
            "Baguette tradition   1,30", "Pain au chocolat     1,45", "TOTAL TTC            2,75 €", "Merci de votre visite",
        ], expected: [.merchant: "BOULANGERIE DES TILLEULS", .date: "14/03/2026", .total: "2,75", .currency: "€"]),
        Details(language: "es", kind: .receipt, lines: [
            "PANADERÍA LA ESPIGA", "Calle Mayor 21, Salamanca", "Fecha: 14/03/2026 09:05",
            "Pan de pueblo        1,80", "Ensaimada            2,20", "TOTAL                4,00 €", "Gracias por su visita",
        ], expected: [.merchant: "PANADERÍA LA ESPIGA", .date: "14/03/2026", .total: "4,00", .currency: "€"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Northwind Joinery Ltd", "Invoice number: NJ-2026-118", "Invoice date: 2 March 2026",
            "Due date: 1 April 2026", "Bill to: Elm Street Studio", "Oak shelving, fitted     1,250.00",
            "VAT                       250.00", "Total due               1,500.00",
        ], expected: [.supplier: "Northwind Joinery Ltd", .invoiceNumber: "NJ-2026-118", .date: "2 March 2026",
                      .dueDate: "1 April 2026", .total: "1,500.00", .tax: "250.00"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Atelier Vernier SARL", "Facture n° AV-0457", "Date : 5 mars 2026",
            "Échéance : 4 avril 2026", "Client : Studio des Quais", "Restauration de fauteuil   480,00",
            "TVA 20 %                    96,00", "Total TTC                  576,00 €",
        ], expected: [.supplier: "Atelier Vernier SARL", .invoiceNumber: "AV-0457", .date: "5 mars 2026",
                      .dueDate: "4 avril 2026", .total: "576,00", .tax: "96,00", .currency: "€"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Carpintería Robles S.L.", "Factura n.º CR-2026-031", "Fecha: 6 de marzo de 2026",
            "Vencimiento: 5 de abril de 2026", "Cliente: Estudio del Puerto", "Mesa de roble a medida   900,00",
            "IVA 21 %                 189,00", "Total                  1.089,00 €",
        ], expected: [.supplier: "Carpintería Robles S.L.", .invoiceNumber: "CR-2026-031", .date: "6 de marzo de 2026",
                      .dueDate: "5 de abril de 2026", .total: "1.089,00", .tax: "189,00", .currency: "€"]),
        Details(language: "en", kind: .businessCard, lines: [
            "Maya Okafor", "Senior Architect", "Fieldstone Design", "+44 20 7946 0321", "maya.okafor@fieldstone.example",
            "fieldstone.example",
        ], expected: [.name: "Maya Okafor", .company: "Fieldstone Design", .phone: "+44 20 7946 0321",
                      .email: "maya.okafor@fieldstone.example", .website: "fieldstone.example"]),
        Details(language: "fr", kind: .businessCard, lines: [
            "Camille Durand", "Directrice commerciale", "Éditions du Phare", "+33 1 45 67 89 10", "c.durand@editionsduphare.example",
        ], expected: [.name: "Camille Durand", .company: "Éditions du Phare", .phone: "+33 1 45 67 89 10",
                      .email: "c.durand@editionsduphare.example"]),
        Details(language: "es", kind: .businessCard, lines: [
            "Lucía Fernández", "Jefa de proyectos", "Grupo Alameda", "+34 912 345 678", "lucia.fernandez@alameda.example",
        ], expected: [.name: "Lucía Fernández", .company: "Grupo Alameda", .phone: "+34 912 345 678",
                      .email: "lucia.fernandez@alameda.example"]),
    ]

    /// Receipts, invoices and cards kept out of prompt tuning: the prompts
    /// were written against `details`, so these say whether a change helps
    /// documents it was not tuned on. Laid out differently on purpose: a time
    /// on the date line, a bill-to line, a currency before the amount, a space
    /// between thousands, a "#" before an invoice number.
    static let heldOutDetails: [Details] = [
        Details(language: "en", kind: .receipt, lines: [
            "GREENLEAF GROCERS", "Unit 4, Market Square, Bath", "14/03/2026 18:22  Till 2",
            "Milk 2L              1.65", "Sourdough loaf       3.20", "Apples 1kg           2.40", "TOTAL               £7.25",
            "Paid by card", "Thank you",
        ], expected: [.merchant: "GREENLEAF GROCERS", .date: "14/03/2026", .total: "7.25", .currency: "£"]),
        Details(language: "fr", kind: .receipt, lines: [
            "PHARMACIE DU CENTRE", "3 place de la Mairie, Tours", "Ticket 0042 - 21/03/2026 17:48",
            "Sérum physiologique   3,90", "Pansements            4,50", "Total TTC             8,40 €", "dont TVA              0,44",
            "Bonne journée",
        ], expected: [.merchant: "PHARMACIE DU CENTRE", .date: "21/03/2026", .total: "8,40", .tax: "0,44", .currency: "€"]),
        Details(language: "es", kind: .receipt, lines: [
            "FARMACIA SAN ROQUE", "Avda. de la Constitución 5, Córdoba", "Fecha 22/03/2026  Hora 11:37",
            "Paracetamol 500 mg    2,50", "Crema solar          12,95", "TOTAL                15,45 €", "IVA incluido          1,40",
        ], expected: [.merchant: "FARMACIA SAN ROQUE", .date: "22/03/2026", .total: "15,45", .tax: "1,40", .currency: "€"]),
        Details(language: "en", kind: .invoice, lines: [
            "Brightwater Plumbing", "INVOICE #BW-5521", "Issued: March 9, 2026", "Payment due: April 8, 2026",
            "Bill to: Cedar Lane Bakery", "Labour, 3 hours       240.00", "Parts                  85.50", "Tax                    32.55",
            "Amount due          $358.05",
        ], expected: [.supplier: "Brightwater Plumbing", .invoiceNumber: "BW-5521", .date: "March 9, 2026",
                      .dueDate: "April 8, 2026", .total: "358.05", .tax: "32.55", .currency: "$"]),
        Details(language: "fr", kind: .invoice, lines: [
            "Menuiserie Lefèvre", "Facture FA-2026-077", "Émise le 12/03/2026", "À régler avant le 11/04/2026",
            "Client : Café des Arts", "Pose de parquet     1 250,00", "TVA 20 %              250,00", "Net à payer         1 500,00 €",
        ], expected: [.supplier: "Menuiserie Lefèvre", .invoiceNumber: "FA-2026-077", .date: "12/03/2026",
                      .dueDate: "11/04/2026", .total: "1 500,00", .tax: "250,00", .currency: "€"]),
        Details(language: "es", kind: .invoice, lines: [
            "Instalaciones Vega S.L.", "Factura nº IV-0912", "Fecha de emisión: 10/03/2026", "Fecha de vencimiento: 09/04/2026",
            "Facturar a: Librería El Faro", "Instalación eléctrica   1.850,00", "IVA 21 %                  388,50",
            "Total factura           2.238,50 €",
        ], expected: [.supplier: "Instalaciones Vega S.L.", .invoiceNumber: "IV-0912", .date: "10/03/2026",
                      .dueDate: "09/04/2026", .total: "2.238,50", .tax: "388,50", .currency: "€"]),
        Details(language: "en", kind: .businessCard, lines: [
            "Priya Raman", "Product Designer", "Lumen Labs", "Mobile: +1 415 555 0182", "priya@lumenlabs.example",
            "www.lumenlabs.example", "220 Harbor Street, San Francisco, CA",
        ], expected: [.name: "Priya Raman", .company: "Lumen Labs", .phone: "+1 415 555 0182", .email: "priya@lumenlabs.example",
                      .website: "www.lumenlabs.example", .address: "220 Harbor Street, San Francisco, CA"]),
        Details(language: "fr", kind: .businessCard, lines: [
            "Hugo Martin", "Responsable logistique", "Transports Garnier", "Tél. 04 72 18 33 90", "hugo.martin@garnier.example",
            "12 avenue Jean Jaurès, 69007 Lyon",
        ], expected: [.name: "Hugo Martin", .company: "Transports Garnier", .phone: "04 72 18 33 90",
                      .email: "hugo.martin@garnier.example", .address: "12 avenue Jean Jaurès, 69007 Lyon"]),
        Details(language: "es", kind: .businessCard, lines: [
            "Marta Gil Ortega", "Abogada", "Gil & Ortega Abogados", "Tel.: +34 954 21 87 60", "marta.gil@gilortega.example",
            "www.gilortega.example",
        ], expected: [.name: "Marta Gil Ortega", .company: "Gil & Ortega Abogados", .phone: "+34 954 21 87 60",
                      .email: "marta.gil@gilortega.example", .website: "www.gilortega.example"]),
    ]

    /// QA (2)'s invoices with a pre-tax line under labels the first rule
    /// did not know ("Total hors taxes", "Total sin IVA", "Total excl. VAT",
    /// "Importe neto", "Total before tax") and due dates under "Date
    /// d'échéance" (2026-12-07). Three of the eight showed the pre-tax amount
    /// as the total. Not tuned on.
    static let variantDetails: [Details] = [
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Plomberie Garance SARL", "Facture n° PG-2026-064", "Date de facture : 9 mars 2026", "Date d'échéance : 8 avril 2026",
            "Client : Hôtel du Parc", "Remplacement chauffe-eau   1 020,30", "Total hors taxes           1 020,30",
            "TVA 20 %                     204,06", "Total TTC                  1 224,36 €",
        ], expected: [.supplier: "Plomberie Garance SARL", .invoiceNumber: "PG-2026-064", .date: "9 mars 2026",
                      .dueDate: "8 avril 2026", .total: "1 224,36", .tax: "204,06", .currency: "€"], notTheTotal: ["1 020,30", "204,06"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Imprimerie Colbert", "Facture n° F-2026-0312", "Date : 16/03/2026", "Date d’échéance : 15/04/2026",
            "Client : Librairie des Halles", "Impression de 500 affiches   350,00", "Montant hors taxe            350,00",
            "TVA 20 %                      70,00", "Montant TTC                  420,00 €",
        ], expected: [.supplier: "Imprimerie Colbert", .invoiceNumber: "F-2026-0312", .date: "16/03/2026",
                      .dueDate: "15/04/2026", .total: "420,00", .tax: "70,00", .currency: "€"], notTheTotal: ["350,00", "70,00"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Plomberie Garance SARL", "Facture n° PG-2026-064", "Date : 9 mars 2026", "Échéance : 8 avril 2026",
            "Client : Hôtel du Parc", "Remplacement chauffe-eau   1 020,30", "TVA 20 %                     204,06",
            "Total TTC                  1 224,36 €",
        ], expected: [.supplier: "Plomberie Garance SARL", .invoiceNumber: "PG-2026-064", .date: "9 mars 2026",
                      .dueDate: "8 avril 2026", .total: "1 224,36", .tax: "204,06", .currency: "€"], notTheTotal: ["1 020,30", "204,06"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Plomberie Garance SARL", "Facture n° PG-2026-064", "Date de facture : 9 mars 2026", "Date d'échéance : 8 avril 2026",
            "Client : Hôtel du Parc", "Remplacement chauffe-eau   1 020,30", "TVA 20 %                     204,06",
            "Total TTC                  1 224,36 €",
        ], expected: [.supplier: "Plomberie Garance SARL", .invoiceNumber: "PG-2026-064", .date: "9 mars 2026",
                      .dueDate: "8 avril 2026", .total: "1 224,36", .tax: "204,06", .currency: "€"], notTheTotal: ["1 020,30", "204,06"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Talleres Montalvo S.L.", "Factura n.º TM-2026-208", "Fecha: 12 de marzo de 2026", "Vence el 11 de abril de 2026",
            "Cliente: Hostal La Ribera", "Reparación de caldera   1.020,30", "Total sin IVA           1.020,30",
            "IVA 21 %                  214,26", "Total con IVA           1.234,56 €",
        ], expected: [.supplier: "Talleres Montalvo S.L.", .invoiceNumber: "TM-2026-208", .date: "12 de marzo de 2026",
                      .dueDate: "11 de abril de 2026", .total: "1.234,56", .tax: "214,26", .currency: "€"], notTheTotal: ["1.020,30", "214,26"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Estudio Gráfico Arroyo", "Factura n.º EG-114", "Fecha: 03/03/2026", "Fecha de vencimiento: 02/04/2026",
            "Cliente: Bodegas Sierra Alta", "Diseño de etiquetas      640,00", "Importe neto             640,00",
            "IVA 21 %                 134,40", "Importe total            774,40 €",
        ], expected: [.supplier: "Estudio Gráfico Arroyo", .invoiceNumber: "EG-114", .date: "03/03/2026",
                      .dueDate: "02/04/2026", .total: "774,40", .tax: "134,40", .currency: "€"], notTheTotal: ["640,00", "134,40"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Kestrel Web Studio", "Invoice No. KW-2031", "Date: 11 March 2026", "Please pay by 10 April 2026",
            "Bill to: Marlow & Finch Ltd", "Website redesign     1,020.30", "Total excl. VAT      1,020.30",
            "VAT (20%)              204.06", "Total incl. VAT      1,224.36",
        ], expected: [.supplier: "Kestrel Web Studio", .invoiceNumber: "KW-2031", .date: "11 March 2026",
                      .dueDate: "10 April 2026", .total: "1,224.36", .tax: "204.06"], notTheTotal: ["1,020.30", "204.06"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Maple Street Hardware", "Invoice #MS-7781", "Invoice date: 03/21/2026", "Due date: 04/20/2026",
            "Bill to: Cedar Lane Bakery", "Shelving, installed   1,020.30", "Total before tax      1,020.30",
            "Sales tax 8%             81.62", "Total                $1,101.92",
        ], expected: [.supplier: "Maple Street Hardware", .invoiceNumber: "MS-7781", .date: "03/21/2026",
                      .dueDate: "04/20/2026", .total: "1,101.92", .tax: "81.62", .currency: "$"], notTheTotal: ["1,020.30", "81.62"]),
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
