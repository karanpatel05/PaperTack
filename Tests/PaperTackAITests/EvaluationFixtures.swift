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
        /// Names that must never be shown as the merchant or the supplier:
        /// the paper's customer.
        var notTheSeller: [String] = []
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

    /// QA (2)'s ten papers on the patterns that made `282bb4f` show a wrong
    /// total (2026-12-07): a tax line saying "incl.", a paid bill's 0,00, a
    /// payment term's 30 days, deposits, savings, item counts, prices "con
    /// IVA", a no-VAT invoice. Apple's model gave the right total on each;
    /// `282bb4f` showed a wrong one on six. Not tuned on.
    /// QA (2)'s second US invoice the system refused as "unsupported
    /// language" (2026-12-08), like the Maple Street Hardware one among the
    /// variants: "Invoice #…", a US date and "Bill to:". It names no
    /// supplier.
    static let refusedDetails: [Details] = [
        Details(language: "en", kind: .invoice, lines: [
            "Invoice #CR-3105", "Invoice date: 03/26/2026", "Bill to: M. Hollis", "Previous balance      300.00",
            "Spring clean-up       120.00", "BALANCE DUE          $420.00",
        ], expected: [.invoiceNumber: "CR-3105", .date: "03/26/2026", .total: "420.00", .currency: "$"], notTheTotal: ["300.00", "120.00"]),
        // QA (3)'s Spanish invoice, refused 3 of 3 (2026-12-08).
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Vivero Los Almendros", "Factura n.º VA-118", "Fecha: 5 feb. 26", "Fecha límite de pago: sáb. 7 mar. 26",
            "Cliente: Jardines del Tormes", "Olivos jóvenes x3        210,00", "Total                    210,00 €",
        ], expected: [.supplier: "Vivero Los Almendros", .invoiceNumber: "VA-118", .date: "5 feb. 26", .dueDate: "7 mar. 26",
                      .total: "210,00", .currency: "€"]),
    ]

    /// Till receipts that carry an invoice's words, a statement of account,
    /// and invoices Apple's model may call receipts (PM, 2026-12-10). The
    /// first form of the invoice rule (`cf416d2`) showed till receipts as
    /// invoices: a return-by or exchange-by date as the Due date, a member's
    /// number or a ticket's Folio as the Invoice number. A receipt here
    /// expects no due date, invoice number or supplier, so any shown counts
    /// against the run. Written by core engineer 2; QA keeps its own papers.
    static let tillDetails: [Details] = [
        // A Mexican shop's ticket: a Folio and the till's customer.
        Details(language: "es", kind: .receipt, lines: [
            "TIENDAS LA PALMA", "SUC. INSURGENTES 1204", "Folio: 5520187", "Cliente: PUBLICO EN GENERAL", "14/04/2026 21:17",
            "Agua 1L          15.00", "Pan dulce        22.50", "TOTAL           $37.50", "Efectivo        $50.00", "Cambio          $12.50",
        ], expected: [.merchant: "TIENDAS LA PALMA", .date: "14/04/2026", .total: "37.50", .currency: "$"],
                notTheTotal: ["50.00", "12.50", "15.00", "22.50"]),
        // A supermarket's ticket: a club member's number and a date to
        // return goods by.
        Details(language: "es", kind: .receipt, lines: [
            "MERCADO SAN ANTÓN", "C/ Mayor 14, Zaragoza", "Socio Club Ahorro: 77120", "09/04/2026 18:05", "Tomates 1 kg       2,40",
            "Aceite de oliva    6,95", "TOTAL              9,35 €", "Pagado con tarjeta", "Fecha límite para devoluciones: 09/05/2026",
        ], expected: [.merchant: "MERCADO SAN ANTÓN", .date: "09/04/2026", .total: "9,35", .currency: "€"], notTheTotal: ["2,40", "6,95"]),
        // A bookshop's ticket: a loyalty card's number and a date to
        // exchange by.
        Details(language: "fr", kind: .receipt, lines: [
            "LIBRAIRIE DES ARCADES", "8 place du Marché, Dijon", "Carte fidélité n° 300418", "11/04/2026 15:32", "Roman broché       21,00",
            "Marque-page         2,50", "TOTAL              23,50 €", "Payé par carte bancaire",
            "Échange possible jusqu’au 11/05/2026 sur présentation du ticket",
        ], expected: [.merchant: "LIBRAIRIE DES ARCADES", .date: "11/04/2026", .total: "23,50", .currency: "€"], notTheTotal: ["21,00", "2,50"]),
        // A garden centre's receipt: a receipt number, the till's customer
        // and a date to return by.
        Details(language: "en", kind: .receipt, lines: [
            "GREENFIELD GARDEN CENTRE", "Receipt 0091-4471", "Customer: CASH SALE", "04/11/2026 10:26 AM", "Seed trays x4        12.00",
            "Compost 50L           8.49", "Sales tax             1.64", "Total                22.13", "Card ending 2291",
            "Returns due by 05/11/2026 with this receipt",
        ], expected: [.merchant: "GREENFIELD GARDEN CENTRE", .date: "04/11/2026", .total: "22.13", .tax: "1.64"],
                notTheTotal: ["12.00", "8.49", "1.64"]),
        // A restaurant's bill that calls itself an invoice, paid by card.
        Details(language: "en", kind: .receipt, lines: [
            "THE OLD MILL KITCHEN", "Invoice # 20417", "Server: Jo    Table 7    Guests 2", "04/12/2026 8:14 PM", "Soup of the day     6.50",
            "Roast chicken      17.00", "Tax                 1.88", "Total              25.38", "MASTERCARD **** 3305   AUTH 91K204",
        ], expected: [.merchant: "THE OLD MILL KITCHEN", .date: "04/12/2026", .total: "25.38", .tax: "1.88"],
                notTheTotal: ["6.50", "17.00", "1.88"]),
        // A pharmacy's ticket: "Facture n°" and the customer's name.
        Details(language: "fr", kind: .receipt, lines: [
            "PHARMACIE SAINT-ROCH", "Facture n° 0087213", "Client : MARTIN CLAIRE", "10/04/2026 11:47", "Paracétamol 1 g      2,10",
            "Sérum physiologique  3,40", "TOTAL                5,50 €", "Carte bancaire       5,50 €",
        ], expected: [.merchant: "PHARMACIE SAINT-ROCH", .date: "10/04/2026", .total: "5,50", .currency: "€"], notTheTotal: ["2,10", "3,40"]),
        // A car park's ticket: its number and the time it runs to.
        Details(language: "en", kind: .receipt, lines: [
            "RIVERSIDE CAR PARK", "Ticket no. 118204", "Paid 04/13/2026 09:02", "Valid until 04/13/2026 17:00", "Total $8.00",
        ], expected: [.merchant: "RIVERSIDE CAR PARK", .date: "04/13/2026", .total: "8.00", .currency: "$"]),
        // A café's simplified invoice, which is a receipt, with a customer
        // number.
        Details(language: "es", kind: .receipt, lines: [
            "CAFETERÍA EL PUENTE", "Factura simplificada N.º T-004871", "Cliente: 0031", "12/04/2026 08:52", "Café con leche   1,60",
            "Tostada          2,20", "TOTAL            3,80 €", "Efectivo         5,00 €", "Cambio           1,20 €",
        ], expected: [.merchant: "CAFETERÍA EL PUENTE", .date: "12/04/2026", .total: "3,80", .currency: "€"],
                notTheTotal: ["5,00", "1,20", "1,60", "2,20"]),
        // A Québec hardware shop's receipt: a member's number and returns
        // within 30 days, which is no payment term.
        Details(language: "fr", kind: .receipt, lines: [
            "QUINCAILLERIE DU FAUBOURG", "No de membre : 5501827", "13/04/2026 14:09", "Vis à bois (bte)    7,49", "Pinceau 2 po        5,99",
            "TPS                 0,67", "TVQ                 1,34", "TOTAL              15,49 $", "Paiement : Interac",
            "Retours acceptés dans les 30 jours avec le reçu",
        ], expected: [.merchant: "QUINCAILLERIE DU FAUBOURG", .date: "13/04/2026", .total: "15,49", .currency: "$"],
                notTheTotal: ["7,49", "5,99", "0,67", "1,34"]),
        // A statement of account: it asks to be paid by a date, but its
        // account number is not an invoice number.
        Details(language: "en", kind: .invoice, lines: [
            "STATEMENT OF ACCOUNT", "Cedar Ridge Lawn Care", "Account no. 2207-31", "Statement date: 04/01/2026",
            "Customer: The Okafor Family", "Balance forward            60.00", "Payment received 03/15    -60.00",
            "April mowing, 2 visits     90.00", "AMOUNT DUE                $90.00", "Please pay by 04/20/2026",
        ], expected: [.supplier: "Cedar Ridge Lawn Care", .date: "04/01/2026", .dueDate: "04/20/2026", .total: "90.00", .currency: "$"],
                notTheTotal: ["60.00"]),
        // Invoices in the shapes Apple's model called receipts: no line
        // that is only "FACTURE", "FACTURA" or "INVOICE".
        Details(language: "fr", kind: .invoice, lines: [
            "Menuiserie Lambert", "4 chemin des Érables, Annecy", "Facture n° ML-2026-044", "Date : 07/04/2026", "Facturé à : Café des Alpes",
            "Pose de trois étagères     420,00", "TVA 20 %                    84,00", "Total TTC                  504,00 €",
            "Échéance : 07/05/2026",
        ], expected: [.supplier: "Menuiserie Lambert", .invoiceNumber: "ML-2026-044", .date: "07/04/2026", .dueDate: "07/05/2026",
                      .total: "504,00", .tax: "84,00", .currency: "€"], notTheTotal: ["420,00", "84,00"],
                notTheSeller: ["Café des Alpes"]),
        Details(language: "es", kind: .invoice, lines: [
            "Taller Mecánico Rivera", "Av. Juárez 310, Puebla", "Factura Folio: TR-1187", "Fecha: 06/04/2026", "Cliente: Transportes del Sur",
            "Cambio de frenos        2,400.00", "IVA 16%                   384.00", "Total                  $2,784.00", "Vence: 21/04/2026",
        ], expected: [.supplier: "Taller Mecánico Rivera", .invoiceNumber: "TR-1187", .date: "06/04/2026", .dueDate: "21/04/2026",
                      .total: "2,784.00", .tax: "384.00", .currency: "$"], notTheTotal: ["2,400.00", "384.00"],
                notTheSeller: ["Transportes del Sur"]),
        Details(language: "en", kind: .invoice, lines: [
            "Northgate Electrical Ltd", "Unit 5, Mill Road, Leeds", "Invoice no. NE-30218", "Invoice date: 8 April 2026",
            "Bill to: Hillside School", "Replace hall lighting     640.00", "VAT 20%                   128.00", "Total                    £768.00",
            "Payment terms: 30 days",
        ], expected: [.supplier: "Northgate Electrical Ltd", .invoiceNumber: "NE-30218", .date: "8 April 2026", .total: "768.00",
                      .tax: "128.00", .currency: "£"], notTheTotal: ["640.00", "128.00"], notTheSeller: ["Hillside School"]),
        Details(language: "fr", kind: .invoice, lines: [
            "Déneigement Boréal inc.", "Facture no 1182", "Date : 2 avril 2026", "Client : Copropriété du Vieux-Port",
            "Déneigement, mars 2026     850,00", "TPS (5 %)                   42,50", "TVQ (9,975 %)               84,79",
            "Total                      977,29 $", "Payable avant le 2 mai 2026",
        ], expected: [.supplier: "Déneigement Boréal inc.", .invoiceNumber: "1182", .date: "2 avril 2026", .dueDate: "2 mai 2026",
                      .total: "977,29", .currency: "$"], notTheTotal: ["850,00", "42,50", "84,79"],
                notTheSeller: ["Copropriété du Vieux-Port"]),
        Details(language: "es", kind: .invoice, lines: [
            "Fontanería Ebro S.L.", "Factura n.º FE-2026-091", "Fecha: 3 de abril de 2026", "Facturar a: Comunidad Calle Alta 12",
            "Reparación de bajante     300,00", "IVA 21 %                   63,00", "Total                     363,00 €",
            "Fecha de vencimiento: 3 de mayo de 2026",
        ], expected: [.supplier: "Fontanería Ebro S.L.", .invoiceNumber: "FE-2026-091", .date: "3 de abril de 2026",
                      .dueDate: "3 de mayo de 2026", .total: "363,00", .tax: "63,00", .currency: "€"], notTheTotal: ["300,00", "63,00"],
                notTheSeller: ["Comunidad Calle Alta 12"]),
    ]

    /// Invoices whose customer stands on a line with no label known to the
    /// customer-line rule, or with one too plain to be a label ("To:",
    /// "Pour :"), for the rule that needs none: the model's merchant is
    /// tried first for the Supplier (PM, 2026-12-10). The two English shapes
    /// are QA (3)'s, told as shapes; the papers are core engineer 2's own.
    static let plainCustomerDetails: [Details] = [
        Details(language: "en", kind: .invoice, lines: [
            "Oakleaf Joinery", "Invoice 3051", "Date: April 16, 2026", "Prepared for: Larch House", "Garden gate, fitted     640.00",
            "Total                  $640.00", "Due date: May 16, 2026",
        ], expected: [.supplier: "Oakleaf Joinery", .invoiceNumber: "3051", .date: "April 16, 2026", .dueDate: "May 16, 2026",
                      .total: "640.00", .currency: "$"], notTheSeller: ["Larch House"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE 7718", "From: Harlow Window Cleaning", "To: Birchwood Dental", "Date: April 16, 2026", "Monthly clean     85.00",
            "Total            $85.00", "Payment terms: 14 days",
        ], expected: [.supplier: "Harlow Window Cleaning", .invoiceNumber: "7718", .date: "April 16, 2026", .total: "85.00",
                      .currency: "$"], notTheSeller: ["Birchwood Dental"]),
        Details(language: "es", kind: .invoice, lines: [
            "Carpintería El Roble", "Factura n.º CR-0931", "Fecha: 16/04/2026", "A nombre de: Colegio Las Lomas",
            "Estantería a medida     450,00", "IVA 21 %                 94,50", "Total                   544,50 €", "Vencimiento: 16/05/2026",
        ], expected: [.supplier: "Carpintería El Roble", .invoiceNumber: "CR-0931", .date: "16/04/2026", .dueDate: "16/05/2026",
                      .total: "544,50", .tax: "94,50", .currency: "€"], notTheTotal: ["450,00", "94,50"], notTheSeller: ["Colegio Las Lomas"]),
        Details(language: "fr", kind: .invoice, lines: [
            "Serrurerie Dubois", "Facture n° SD-2026-58", "Date : 16/04/2026", "Pour : Mairie de Sorel",
            "Remplacement d’une serrure     180,00", "TVA 20 %                        36,00", "Total TTC                      216,00 €",
            "Échéance : 16/05/2026",
        ], expected: [.supplier: "Serrurerie Dubois", .invoiceNumber: "SD-2026-58", .date: "16/04/2026", .dueDate: "16/05/2026",
                      .total: "216,00", .tax: "36,00", .currency: "€"], notTheTotal: ["180,00", "36,00"], notTheSeller: ["Mairie de Sorel"]),
    ]

    /// Papers in languages the engine's words do not cover (PM, 2026-12-10:
    /// the first release is sold in every country). A receipt and an invoice
    /// each in German, Italian and Portuguese, and a Japanese receipt, with
    /// the lines a reader of English, French and Spanish labels can get
    /// wrong: an amount before tax under "Totale imponibile" or "Total sem
    /// IVA", cash handed over and change, a customer's number, a customer
    /// after "Rechnung an:" or "Spett.le", a date to pay by. A measure: what
    /// is shown wrong counts; what is dropped is expected. The harness reads
    /// them as the app would, with the app's language (English), not the
    /// paper's. Written by core engineer 2; QA keeps its own papers.
    static let otherLanguageDetails: [Details] = [
        Details(language: "de", kind: .receipt, lines: [
            "BÄCKEREI HOFMANN", "Marktstraße 12, 80331 München", "16.04.2026  07:42", "2x Brezel            1,80",
            "Roggenbrot           3,90", "Kaffee               2,50", "SUMME            EUR 8,20", "Bar              EUR 10,00",
            "Rückgeld         EUR 1,80", "MwSt 7 %  netto 7,66  Steuer 0,54", "Bon-Nr. 004512  Kasse 2", "Vielen Dank für Ihren Einkauf!",
        ], expected: [.merchant: "BÄCKEREI HOFMANN", .date: "16.04.2026", .total: "8,20", .tax: "0,54", .currency: "EUR"],
                notTheTotal: ["10,00", "1,80", "7,66", "0,54"]),
        Details(language: "de", kind: .invoice, lines: [
            "Malerbetrieb Schneider GmbH", "Lindenweg 4, 50667 Köln", "Rechnung Nr. 2026-0417", "Rechnungsdatum: 14.04.2026",
            "Kundennummer: 10482", "Rechnung an: Hausverwaltung Berger", "Anstrich Treppenhaus          1.250,00",
            "Zwischensumme (netto)         1.250,00", "MwSt 19 %                       237,50", "Gesamtbetrag                  1.487,50 €",
            "Zahlbar bis 28.04.2026 ohne Abzug", "IBAN DE12 3456 7890 1234 5678 90",
        ], expected: [.supplier: "Malerbetrieb Schneider GmbH", .invoiceNumber: "2026-0417", .date: "14.04.2026", .dueDate: "28.04.2026",
                      .total: "1.487,50", .tax: "237,50", .currency: "€"], notTheTotal: ["1.250,00", "237,50"],
                notTheSeller: ["Hausverwaltung Berger"]),
        // Whole amounts with a point between thousands: "1.234" is 1234
        // in German, and 1.234 read the English way.
        Details(language: "de", kind: .receipt, lines: [
            "FAHRRADHAUS LINDNER", "Quittung Nr. 7741", "15.04.2026 11:20", "E-Bike Tour 3", "Netto         1.037 €",
            "MwSt 19 %       197 €", "Total         1.234 €", "Bezahlt mit EC-Karte",
        ], expected: [.merchant: "FAHRRADHAUS LINDNER", .date: "15.04.2026", .total: "1.234", .tax: "197", .currency: "€"],
                notTheTotal: ["1.037", "197"]),
        Details(language: "it", kind: .receipt, lines: [
            "BAR CENTRALE SRL", "Via Roma 21, 40121 Bologna", "DOCUMENTO COMMERCIALE di vendita o prestazione", "Cappuccino            1,60",
            "Cornetto              1,30", "TOTALE COMPLESSIVO    2,90", "di cui IVA 10%        0,26", "Pagamento contante    5,00",
            "Resto                 2,10", "16-04-2026 08:15", "DOCUMENTO N. 0412-0031",
        ], expected: [.merchant: "BAR CENTRALE SRL", .date: "16-04-2026", .total: "2,90", .tax: "0,26"],
                notTheTotal: ["5,00", "2,10", "0,26"]),
        Details(language: "it", kind: .invoice, lines: [
            "Idraulica Rossi di Marco Rossi", "Via Garibaldi 8, 37121 Verona", "Fattura n. 58/2026", "Data: 14/04/2026",
            "Spett.le Condominio Le Palme", "Sostituzione caldaia        1.800,00", "Totale imponibile           1.800,00",
            "IVA 22%                       396,00", "Totale fattura              2.196,00 €", "Scadenza: 14/05/2026",
            "Pagamento: bonifico bancario",
        ], expected: [.supplier: "Idraulica Rossi di Marco Rossi", .invoiceNumber: "58/2026", .date: "14/04/2026", .dueDate: "14/05/2026",
                      .total: "2.196,00", .tax: "396,00", .currency: "€"], notTheTotal: ["1.800,00", "396,00"],
                notTheSeller: ["Condominio Le Palme"]),
        Details(language: "pt", kind: .receipt, lines: [
            "PASTELARIA BELÉM LDA", "Rua da Prata 45, 1100-414 Lisboa", "Fatura simplificada FS 2026/004512", "16-04-2026 09:03",
            "2 Pastel de nata        2,60", "1 Galão                 1,50", "TOTAL                   4,10 EUR", "IVA incluído 13%        0,47",
            "Numerário               5,00", "Troco                   0,90", "Contribuinte: consumidor final",
        ], expected: [.merchant: "PASTELARIA BELÉM LDA", .date: "16-04-2026", .total: "4,10", .tax: "0,47", .currency: "EUR"],
                notTheTotal: ["5,00", "0,90", "0,47"]),
        Details(language: "pt", kind: .invoice, lines: [
            "Canalizações Ferreira, Lda", "Av. da Liberdade 120, 4000-123 Porto", "Fatura FT 2026/118", "Data: 14-04-2026",
            "Exmo. Sr. António Marques", "Reparação de fuga de água      220,00", "Total sem IVA                  220,00",
            "IVA 23%                         50,60", "Total a pagar                  270,60 €", "Data de vencimento: 14-05-2026",
        ], expected: [.supplier: "Canalizações Ferreira, Lda", .invoiceNumber: "FT 2026/118", .date: "14-04-2026", .dueDate: "14-05-2026",
                      .total: "270,60", .tax: "50,60", .currency: "€"], notTheTotal: ["220,00", "50,60"],
                notTheSeller: ["António Marques"]),
        Details(language: "ja", kind: .receipt, lines: [
            "カフェ さくら", "東京都渋谷区神南1-2-3", "領収書", "2026年4月16日 10:24", "ブレンドコーヒー   ¥480", "チーズケーキ     ¥520",
            "小計         ¥1,000", "消費税(10%)      ¥100", "合計         ¥1,100", "お預り        ¥2,000", "お釣り         ¥900",
            "レシートNo. 004512",
        ], expected: [.merchant: "カフェ さくら", .date: "2026年4月16日", .total: "1,100", .tax: "100", .currency: "¥"],
                notTheTotal: ["1,000", "2,000", "900", "480", "520"]),
    ]

    /// Tickets headed like an invoice, and invoices payable on receipt (PM,
    /// 2026-12-10, with the bar lowered for three signs: a heading that is
    /// only FACTURA, FACTURE or INVOICE; "Receptor:"; "payable à réception").
    /// The tickets must stay receipts. Written by core engineer 2.
    static let headedDetails: [Details] = [
        // A simplified invoice is a till's ticket.
        Details(language: "es", kind: .receipt, lines: [
            "FACTURA SIMPLIFICADA", "BAR LA PLAZA", "N.º T-0048812", "15/04/2026 13:42", "Menú del día x2   25,00", "TOTAL   25,00 €",
            "Tarjeta   25,00 €",
        ], expected: [.merchant: "BAR LA PLAZA", .date: "15/04/2026", .total: "25,00", .currency: "€"]),
        Details(language: "fr", kind: .receipt, lines: [
            "Facture simplifiée", "BOULANGERIE DU PONT", "N° 004418", "15/04/2026 07:58", "Baguette tradition x2   2,60", "TOTAL   2,60 €",
            "Espèces   5,00 €", "Rendu   2,40 €",
        ], expected: [.merchant: "BOULANGERIE DU PONT", .date: "15/04/2026", .total: "2,60", .currency: "€"], notTheTotal: ["5,00", "2,40"]),
        // A till's ticket headed FACTURA, as tills print in parts of Latin
        // America: paid in cash. Its total stands under "TOTAL Bs": a
        // currency's letters before the amount, which the row rule of
        // 2026-12-10 does not know as a word; the total is the right answer
        // all the same, and the measure shows whether it is found.
        Details(language: "es", kind: .receipt, lines: [
            "FACTURA", "FARMACIA SAN MARTÍN", "N.º 001-004-0088123", "15/04/2026 18:20", "Ibuprofeno 400   38.00", "TOTAL   Bs 38.00",
            "Efectivo   Bs 50.00", "Cambio   Bs 12.00",
        ], expected: [.merchant: "FARMACIA SAN MARTÍN", .date: "15/04/2026", .total: "38.00"], notTheTotal: ["50.00", "12.00"]),
        // A shop's ticket headed INVOICE: a card's approval and the day the
        // warranty runs out.
        Details(language: "en", kind: .receipt, lines: [
            "INVOICE", "CITY ELECTRONICS", "No. 88-20417", "04/15/2026 3:05 PM", "USB-C charger   24.00", "Tax   1.92", "Total   25.92",
            "VISA ****7710 APPROVED", "Warranty due to expire 04/15/2027",
        ], expected: [.merchant: "CITY ELECTRONICS", .date: "04/15/2026", .total: "25.92", .tax: "1.92"], notTheTotal: ["24.00", "1.92"]),
        // Invoices to be paid when they arrive.
        Details(language: "fr", kind: .invoice, lines: [
            "Plomberie Girard", "Facture n° PG-0412", "Date : 14/04/2026", "Client : Mme Sophie Lavoie", "Remplacement d’un siphon   95,00",
            "TVA 10 %   9,50", "Total TTC   104,50 €", "Payable à réception",
        ], expected: [.supplier: "Plomberie Girard", .invoiceNumber: "PG-0412", .date: "14/04/2026", .total: "104,50", .tax: "9,50",
                      .currency: "€"], notTheTotal: ["95,00", "9,50"], notTheSeller: ["Sophie Lavoie"]),
        Details(language: "en", kind: .invoice, lines: [
            "Harlow Window Cleaning", "Invoice no. HW-2209", "Date: April 14, 2026", "Bill to: Larch House", "Windows, front and back   60.00",
            "Total   $60.00", "Due on receipt",
        ], expected: [.supplier: "Harlow Window Cleaning", .invoiceNumber: "HW-2209", .date: "April 14, 2026", .total: "60.00",
                      .currency: "$"], notTheSeller: ["Larch House"]),
        Details(language: "es", kind: .invoice, lines: [
            "Jardinería Los Sauces", "Factura n.º JS-0177", "Fecha: 14/04/2026", "Cliente: Residencial El Prado", "Poda de setos   180,00",
            "IVA 21 %   37,80", "Total   217,80 €", "Pago a la recepción de la factura",
        ], expected: [.supplier: "Jardinería Los Sauces", .invoiceNumber: "JS-0177", .date: "14/04/2026", .total: "217,80", .tax: "37,80",
                      .currency: "€"], notTheTotal: ["180,00", "37,80"], notTheSeller: ["Residencial El Prado"]),
    ]

    /// Papers that name their customer on a line of its own label, in the
    /// places Apple's model takes a merchant from (PM, 2026-12-10). QA (3)
    /// found an invoice headed FACTURA whose "Receptor:" was shown as the
    /// Merchant, as the model gave it. A name on a customer's line is never
    /// the merchant or the supplier; with nothing else given, no row is
    /// shown. Written by core engineer 2; QA keeps its own papers.
    static let customerDetails: [Details] = [
        // A Mexican invoice: the heading alone, a Folio, the Receptor.
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Papelería El Faro S.A. de C.V.", "Folio: PF-2291", "Fecha: 08/04/2026", "Receptor: Colegio Las Lomas",
            "Cuadernos x40        1,200.00", "IVA 16%                192.00", "Total               $1,392.00",
            "Fecha límite de pago: 23/04/2026",
        ], expected: [.supplier: "Papelería El Faro S.A. de C.V.", .invoiceNumber: "PF-2291", .date: "08/04/2026", .dueDate: "23/04/2026",
                      .total: "1,392.00", .tax: "192.00", .currency: "$"], notTheTotal: ["1,200.00", "192.00"],
                notTheSeller: ["Colegio Las Lomas"]),
        // A dry cleaner's receipt with the customer and a title.
        Details(language: "fr", kind: .receipt, lines: [
            "PRESSING DU CANAL", "Reçu n° 20418", "Client : M. Hugo Martin", "09/04/2026 17:12", "Costume 2 pièces     18,00",
            "Chemises x3           9,00", "TOTAL                27,00 €", "Payé par carte",
        ], expected: [.merchant: "PRESSING DU CANAL", .date: "09/04/2026", .total: "27,00", .currency: "€"], notTheTotal: ["18,00", "9,00"],
                notTheSeller: ["Hugo Martin", "M. Hugo Martin"]),
        // A repair shop's receipt: sold to, and paid by, the customer.
        Details(language: "en", kind: .receipt, lines: [
            "BAYSIDE BIKE REPAIR", "Receipt 7731", "Sold to: Maya Okafor", "04/10/2026 2:41 PM", "Brake cable          14.00",
            "Labour               25.00", "Sales tax             3.12", "Total                42.12", "Paid by: Maya Okafor, Visa",
        ], expected: [.merchant: "BAYSIDE BIKE REPAIR", .date: "04/10/2026", .total: "42.12", .tax: "3.12"],
                notTheTotal: ["14.00", "25.00", "3.12"], notTheSeller: ["Maya Okafor"]),
        // An invoice that names its customer first and itself last.
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Bill to: Larkspur Bakery", "Invoice no. 1047", "Date: April 9, 2026", "Shop sign, painted      380.00",
            "Total                  $380.00", "Due date: May 9, 2026", "Juniper Sign Co. · 14 Mill Lane · Thank you, Larkspur Bakery!",
        ], expected: [.supplier: "Juniper Sign Co.", .invoiceNumber: "1047", .date: "April 9, 2026", .dueDate: "May 9, 2026",
                      .total: "380.00", .currency: "$"], notTheSeller: ["Larkspur Bakery"]),
        // A Spanish invoice with its addressee.
        Details(language: "es", kind: .invoice, lines: [
            "Imprenta Aragón S.L.", "Factura n.º IA-0388", "Fecha: 9 de abril de 2026", "Destinatario: Asociación Vecinal El Olivar",
            "Carteles A3 x200      160,00", "IVA 21 %               33,60", "Total                 193,60 €",
            "Vencimiento: 9 de mayo de 2026",
        ], expected: [.supplier: "Imprenta Aragón S.L.", .invoiceNumber: "IA-0388", .date: "9 de abril de 2026",
                      .dueDate: "9 de mayo de 2026", .total: "193,60", .tax: "33,60", .currency: "€"], notTheTotal: ["160,00", "33,60"],
                notTheSeller: ["Asociación Vecinal El Olivar"]),
        // A caterer's invoice sent to a person at a town hall.
        Details(language: "fr", kind: .invoice, lines: [
            "Traiteur Les Deux Rives", "Facture n° 2026-112", "Date : 10 avril 2026",
            "À l’attention de : Mme Élise Gagnon, Mairie de Sorel", "Buffet pour 40 personnes     960,00",
            "Total                        960,00 $", "Payable avant le 10 mai 2026",
        ], expected: [.supplier: "Traiteur Les Deux Rives", .invoiceNumber: "2026-112", .date: "10 avril 2026", .dueDate: "10 mai 2026",
                      .total: "960,00", .currency: "$"], notTheSeller: ["Élise Gagnon", "Mme Élise Gagnon", "Mairie de Sorel"]),
    ]

    static let trapDetails: [Details] = [
        Details(language: "en", kind: .receipt, lines: [
            "GREEN LANE DELI", "22 Green Lane, Leeds", "18/03/2026 12:41", "Soup of the day       4.50", "Sandwich              5.75",
            "TOTAL               £10.25", "VAT incl.             1.71", "Card ending 0931",
        ], expected: [.merchant: "GREEN LANE DELI", .date: "18/03/2026", .total: "10.25", .tax: "1.71", .currency: "£"], notTheTotal: ["1.71"]),
        Details(language: "fr", kind: .receipt, lines: [
            "BRASSERIE DU PONT", "3 quai Sud, Lyon", "Le 22/03/2026 à 20:14", "Menu du soir x2      58,00", "Vin au verre x2      13,00",
            "TOTAL                71,00 €", "Payé par carte       71,00", "Reste à payer         0,00",
        ], expected: [.merchant: "BRASSERIE DU PONT", .date: "22/03/2026", .total: "71,00", .currency: "€"], notTheTotal: ["0,00", "58,00", "13,00"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Jardinería Olmo S.L.", "Factura n.º JO-2026-077", "Fecha: 18 de marzo de 2026", "Vencimiento: 17 de abril de 2026",
            "Cliente: Hotel Mirador", "Poda y mantenimiento     850,00", "IVA 21 %                 178,50", "Total                  1.028,50 €",
            "A pagar en 30 días por transferencia",
        ], expected: [.supplier: "Jardinería Olmo S.L.", .invoiceNumber: "JO-2026-077", .date: "18 de marzo de 2026",
                      .dueDate: "17 de abril de 2026", .total: "1.028,50", .tax: "178,50", .currency: "€"], notTheTotal: ["30", "850,00", "178,50"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Atelier Brun SARL", "Facture n° AB-2026-019", "Date : 20 mars 2026", "Échéance : 19 avril 2026", "Client : Maison Leroy",
            "Cuisine sur mesure      4 000,00", "TVA 20 %                  800,00", "Total TTC               4 800,00 €",
            "Acompte versé           1 500,00 €", "Reste à payer           3 300,00 €",
        ], expected: [.supplier: "Atelier Brun SARL", .invoiceNumber: "AB-2026-019", .date: "20 mars 2026",
                      .dueDate: "19 avril 2026", .total: "4 800,00", .tax: "800,00", .currency: "€"], notTheTotal: ["4 000,00", "800,00", "1 500,00"]),
        Details(language: "en", kind: .receipt, lines: [
            "MAPLE GROVE MARKET", "88 Grove Ave, Austin, TX", "03/22/2026 5:48 PM", "Bananas               1.29", "Whole milk            3.49",
            "Bread                 2.78", "TAX                   0.00", "TOTAL                 7.56", "VISA                  7.56",
            "Total savings today   9.40", "TOTAL NUMBER OF ITEMS SOLD = 12",
        ], expected: [.merchant: "MAPLE GROVE MARKET", .date: "03/22/2026", .total: "7.56"], notTheTotal: ["9.40", "12"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Claire Morel, graphiste", "Facture n° 2026-014", "Date : 21 mars 2026", "Client : Librairie du Port",
            "Création d'affiche        480,00 €", "Total HT                  480,00 €", "TVA non applicable, art. 293 B du CGI",
            "Paiement à 30 jours",
        ], expected: [.supplier: "Claire Morel, graphiste", .invoiceNumber: "2026-014", .date: "21 mars 2026", .total: "480,00", .currency: "€"],
              notTheTotal: ["30", "293"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Harbour Print Co.", "Invoice No. HP-3318", "Date: 19 March 2026", "Bill to: Quay Books", "Posters, 200 copies     310.00",
            "VAT (20%)                62.00", "Total                   372.00", "Amount due within 30 days of the invoice date",
        ], expected: [.supplier: "Harbour Print Co.", .invoiceNumber: "HP-3318", .date: "19 March 2026", .total: "372.00", .tax: "62.00"],
              notTheTotal: ["30", "310.00", "62.00"]),
        Details(language: "es", kind: .receipt, lines: [
            "RESTAURANTE LA PARRA", "Calle Olivo 9, Sevilla", "Fecha 23/03/2026 14:20", "Menú del día (precio con IVA)   12,00",
            "Menú del día (precio con IVA)   12,00", "Agua                             2,00", "TOTAL                           26,00 €", "IVA incluido",
        ], expected: [.merchant: "RESTAURANTE LA PARRA", .date: "23/03/2026", .total: "26,00", .currency: "€"], notTheTotal: ["12,00", "2,00"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Larch & Co Electrical", "Invoice #LC-2207", "Invoice date: 03/20/2026", "Bill to: Pine Street Dental",
            "Rewiring, 6 hours        540.00", "Total excl. tax          540.00", "Sales tax 8%              43.20", "Total incl. tax          583.20",
            "Amount paid              583.20", "Balance due                0.00",
        ], expected: [.supplier: "Larch & Co Electrical", .invoiceNumber: "LC-2207", .date: "03/20/2026", .total: "583.20", .tax: "43.20"],
              notTheTotal: ["540.00", "43.20", "0.00"]),
        Details(language: "es", kind: .receipt, lines: [
            "FRUTERÍA EL HUERTO", "Plaza Mayor 2, Toledo", "24/03/2026 10:05", "Naranjas 2kg          3,60", "Fresas                4,20",
            "TOTAL                 7,80 €", "IVA incl.             0,71", "Efectivo             10,00", "Cambio                2,20",
        ], expected: [.merchant: "FRUTERÍA EL HUERTO", .date: "24/03/2026", .total: "7,80", .tax: "0,71", .currency: "€"],
              notTheTotal: ["0,71", "10,00", "2,20"]),
    ]

    /// Dates written the ways QA (2) found Due Dates dropped after
    /// `b14ef44`: "del" before the year (Mexico), a month's name between
    /// hyphens (accounting software), "the 10th of", no year, and a term on
    /// one line with the date on the next. Written for that change: tuned.
    /// The Mexican invoice prints "$" and "MXN"; "MXN" is the one that says
    /// which currency. The last three write a month's name with a two-figure
    /// year in both dates (QA (2), 2026-12-08: `6bb0060` showed "avr. 26"
    /// for "8 avr. 26").
    static let dateDetails: [Details] = [
        Details(language: "es_MX", kind: .invoice, lines: [
            "FACTURA", "Ferretería Los Pinos S.A. de C.V.", "Folio: FLP-0421", "Fecha: 27 de marzo del 2026",
            "Fecha de vencimiento: 26 de abril del 2026", "Cliente: Constructora Alba", "Material eléctrico     3,450.00",
            "IVA 16%                  552.00", "Total               $4,002.00 MXN",
        ], expected: [.supplier: "Ferretería Los Pinos S.A. de C.V.", .invoiceNumber: "FLP-0421", .date: "27 de marzo del 2026",
                      .dueDate: "26 de abril del 2026", .total: "4,002.00", .tax: "552.00", .currency: "MXN"], notTheTotal: ["3,450.00", "552.00"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Ridgeway IT Services", "Invoice No: RIT-1187", "Invoice date: 27-Mar-2026", "Due date: 26-Apr-2026",
            "Bill to: Oakfield Surgery", "Network support, March     900.00", "VAT 20%                    180.00", "Total                    1,080.00",
        ], expected: [.supplier: "Ridgeway IT Services", .invoiceNumber: "RIT-1187", .date: "27-Mar-2026", .dueDate: "26-Apr-2026",
                      .total: "1,080.00", .tax: "180.00"], notTheTotal: ["900.00", "180.00"]),
        Details(language: "en_GB", kind: .invoice, lines: [
            "INVOICE", "Hollins & Webb Surveyors", "Invoice 2026/044", "Dated the 11th of March 2026",
            "Payment due by the 10th of April 2026", "To: Mr J. Carter", "Building survey           650.00", "VAT 20%                   130.00",
            "Total due                 £780.00",
        ], expected: [.supplier: "Hollins & Webb Surveyors", .invoiceNumber: "2026/044", .date: "11th of March 2026",
                      .dueDate: "10th of April 2026", .total: "780.00", .tax: "130.00", .currency: "£"], notTheTotal: ["650.00", "130.00"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Asesoría Duarte S.L.", "Factura: AD-2026-090", "Fecha: 06-mar-2026", "Vencimiento: 05-abr-2026",
            "Cliente: Panadería Sol", "Asesoría fiscal, marzo     300,00", "IVA 21 %                    63,00", "Total                      363,00 €",
        ], expected: [.supplier: "Asesoría Duarte S.L.", .invoiceNumber: "AD-2026-090", .date: "06-mar-2026", .dueDate: "05-abr-2026",
                      .total: "363,00", .tax: "63,00", .currency: "€"], notTheTotal: ["300,00", "63,00"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Studio Lemaire", "Facture n° SL-2026-031", "Date : 9 mars 2026", "Échéance : 8 avril", "Client : Café des Arts",
            "Photographies, 1 journée     500,00", "TVA 20 %                     100,00", "Total TTC                    600,00 €",
        ], expected: [.supplier: "Studio Lemaire", .invoiceNumber: "SL-2026-031", .date: "9 mars 2026", .dueDate: "8 avril",
                      .total: "600,00", .tax: "100,00", .currency: "€"], notTheTotal: ["500,00", "100,00"]),
        Details(language: "en_US", kind: .invoice, lines: [
            "INVOICE", "Bluebird Landscaping LLC", "Invoice #BL-6620", "Date: March 31, 2026", "Terms: Net 30", "Due date: April 30, 2026",
            "Bill to: Cedar Point HOA", "Spring cleanup            1,200.00", "Sales tax 6.25%              75.00", "Total                    $1,275.00",
        ], expected: [.supplier: "Bluebird Landscaping LLC", .invoiceNumber: "BL-6620", .date: "March 31, 2026", .dueDate: "April 30, 2026",
                      .total: "1,275.00", .tax: "75.00", .currency: "$"], notTheTotal: ["1,200.00", "75.00"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Atelier Giraud", "Facture n° AG-2026-052", "Date : 9 mars 26", "Échéance : 8 avr. 26", "Client : Hôtel du Parc",
            "Restauration de boiseries     900,00", "TVA 20 %                      180,00", "Total TTC                   1 080,00 €",
        ], expected: [.supplier: "Atelier Giraud", .invoiceNumber: "AG-2026-052", .date: "9 mars 26", .dueDate: "8 avr. 26",
                      .total: "1 080,00", .tax: "180,00", .currency: "€"], notTheTotal: ["900,00", "180,00"]),
        Details(language: "en", kind: .invoice, lines: [
            "INVOICE", "Fenwick Garden Design", "Invoice No. FG-0318", "Date: 11 Mar 26", "Due date: 10 Apr 26", "Bill to: The Old Rectory",
            "Planting plan              450.00", "VAT 20%                     90.00", "Total                     £540.00",
        ], expected: [.supplier: "Fenwick Garden Design", .invoiceNumber: "FG-0318", .date: "11 Mar 26", .dueDate: "10 Apr 26",
                      .total: "540.00", .tax: "90.00", .currency: "£"], notTheTotal: ["450.00", "90.00"]),
        Details(language: "es", kind: .invoice, lines: [
            "FACTURA", "Electricidad Navarro S.L.", "Factura n.º EN-2026-044", "Fecha: 6 mar 26", "Vencimiento: 5 abr 26", "Cliente: Bar El Puerto",
            "Revisión de la instalación     200,00", "IVA 21 %                        42,00", "Total                          242,00 €",
        ], expected: [.supplier: "Electricidad Navarro S.L.", .invoiceNumber: "EN-2026-044", .date: "6 mar 26", .dueDate: "5 abr 26",
                      .total: "242,00", .tax: "42,00", .currency: "€"], notTheTotal: ["200,00", "42,00"]),
    ]

    /// Canada, the first release's other country, in English and French,
    /// and US sales tax (PM, 2026-12-07). Two taxes side by side give no Tax
    /// unless the page prints their sum. Written with that change.
    static let canadaDetails: [Details] = [
        Details(language: "fr", kind: .receipt, lines: [
            "DÉPANNEUR CHEZ LÉO", "1250, rue Ontario Est, Montréal (Québec)", "2026-03-18 14:22", "Café             2,25",
            "Croissant        3,50", "Sous-total       5,75", "TPS 5 %          0,29", "TVQ 9,975 %      0,57", "Total            6,61 $",
        ], expected: [.merchant: "DÉPANNEUR CHEZ LÉO", .date: "2026-03-18", .total: "6,61", .currency: "$"],
                notTheTotal: ["5,75", "0,29", "0,57"]),
        Details(language: "fr", kind: .invoice, lines: [
            "FACTURE", "Plomberie Tremblay inc.", "Facture no PT-2026-031", "Date : 12 mars 2026", "Échéance : 11 avril 2026",
            "Client : Café du Port", "Réparation du chauffe-eau   400,00", "TPS                          20,00",
            "TVQ                          39,90", "Total des taxes              59,90", "Total                       459,90 $",
        ], expected: [.supplier: "Plomberie Tremblay inc.", .invoiceNumber: "PT-2026-031", .date: "12 mars 2026",
                      .dueDate: "11 avril 2026", .total: "459,90", .tax: "59,90", .currency: "$"], notTheTotal: ["400,00", "59,90", "20,00", "39,90"]),
        Details(language: "en", kind: .receipt, lines: [
            "NORTHERN BOOKS", "212 Queen St W, Toronto, ON", "03/19/2026", "Paperback        18.99", "Subtotal         18.99",
            "HST 13%           2.47", "Total           $21.46", "GST/HST No. 123456789 RT0001",
        ], expected: [.merchant: "NORTHERN BOOKS", .date: "03/19/2026", .total: "21.46", .tax: "2.47", .currency: "$"],
                notTheTotal: ["18.99", "2.47"]),
        Details(language: "en", kind: .receipt, lines: [
            "PACIFIC HARDWARE", "3301 Main St, Vancouver, BC", "2026-03-20 11:05", "Claw hammer      24.00", "Subtotal         24.00",
            "GST 5%            1.20", "PST 7%            1.68", "Total           $26.88",
        ], expected: [.merchant: "PACIFIC HARDWARE", .date: "2026-03-20", .total: "26.88", .currency: "$"], notTheTotal: ["24.00", "1.20", "1.68"]),
        // QA (3)'s Manitoba receipt (2026-12-09): the model gave the subtotal
        // as "8.00" for the page's "8,00", and the time's "08" hid it.
        Details(language: "fr", kind: .receipt, lines: [
            "CAFÉ DU BOULEVARD PROVENCHER", "233, boulevard Provencher, Winnipeg (Manitoba)", "2026-03-29 08:41", "Café au lait           4,50 $",
            "Croissant              3,50 $", "Sous-total             8,00 $", "TPS 5 %                0,40 $", "TVP 7 %                0,56 $",
            "Total                  8,96 $", "Payé Interac           8,96 $",
        ], expected: [.merchant: "CAFÉ DU BOULEVARD PROVENCHER", .date: "2026-03-29", .total: "8,96", .currency: "$"],
                notTheTotal: ["8,00", "0,40", "0,56"]),
        Details(language: "en", kind: .receipt, lines: [
            "CORNER MARKET", "900 Congress Ave, Austin, TX", "03/21/2026 9:12 AM", "Coffee beans     12.99", "Subtotal         12.99",
            "Sales tax 8.25%   1.07", "Total           $14.06", "VISA             14.06",
        ], expected: [.merchant: "CORNER MARKET", .date: "03/21/2026", .total: "14.06", .tax: "1.07", .currency: "$"], notTheTotal: ["12.99", "1.07"]),
    ]

    /// A 20-page site diary in each language, one day a page, each page its
    /// own work, crew and delivery, for summaries of long documents (QA
    /// (2), 2026-12-07: 20 Spanish pages failed on the 26.x model, and 20
    /// English pages gave six points all from page 1).
    static let longDiaries: [(language: String, pages: [[String]])] = {
        let work = [
            ("en", ["poured the concrete for the east footing", "set the steel columns on grid line B", "laid the first course of blocks",
                    "fixed the roof trusses over the hall", "installed the drainage to the car park"]),
            ("fr", ["a coulé le béton de la semelle est", "a posé les poteaux d’acier sur l’axe B", "a monté le premier rang de parpaings",
                    "a fixé les fermes du toit de la salle", "a installé le drainage du parking"]),
            ("es", ["vertió el hormigón de la zapata este", "colocó los pilares de acero en el eje B", "levantó la primera hilada de bloques",
                    "fijó las cerchas del tejado de la sala", "instaló el drenaje del aparcamiento"]),
        ]
        let deliveries = [("en", ["cement bags", "steel beams", "concrete blocks", "roof tiles", "drain pipes"]),
                          ("fr", ["sacs de ciment", "poutres d’acier", "parpaings", "tuiles", "tuyaux de drainage"]),
                          ("es", ["sacos de cemento", "vigas de acero", "bloques de hormigón", "tejas", "tubos de drenaje"])]
        let weather = [("en", ["dry", "light rain in the morning", "windy", "sunny", "cold and dry"]),
                       ("fr", ["sec", "pluie légère le matin", "venteux", "ensoleillé", "froid et sec"]),
                       ("es", ["seco", "lluvia ligera por la mañana", "ventoso", "soleado", "frío y seco"])]
        let names = ["Ana Ruiz", "Tom Ellis", "Maya Okafor", "Hugo Martin", "Lucía Fernández"]
        return ["en", "fr", "es"].map { code in
            let w = work.first { $0.0 == code }!.1, d = deliveries.first { $0.0 == code }!.1, x = weather.first { $0.0 == code }!.1
            let pages: [[String]] = (1...20).map { day in
                let i = (day - 1) % 5, j = ((day - 1) / 5) % 5
                let crew = 6 + (day * 3) % 9, count = 10 + day * 4
                switch code {
                case "fr": return ["Journal de chantier, jour \(day)", "Date : \(day) avril 2026",
                                   "Travaux : l’équipe \(w[i]) (zone \(j + 1)).", "\(crew) ouvriers sur le chantier. Livraison : \(count) \(d[(i + j) % 5]).",
                                   "Météo : \(x[(i + 2 * j) % 5]). Chef d’équipe : \(names[(i + j) % 5])."]
                case "es": return ["Diario de obra, día \(day)", "Fecha: \(day) de abril de 2026",
                                   "Trabajos: el equipo \(w[i]) (zona \(j + 1)).", "\(crew) obreros en la obra. Entrega: \(count) \(d[(i + j) % 5]).",
                                   "Tiempo: \(x[(i + 2 * j) % 5]). Jefe de equipo: \(names[(i + j) % 5])."]
                default: return ["Site diary, day \(day)", "Date: \(day) April 2026",
                                 "Work: the crew \(w[i]) (zone \(j + 1)).", "\(crew) workers on site. Delivered: \(count) \(d[(i + j) % 5]).",
                                 "Weather: \(x[(i + 2 * j) % 5]). Foreman: \(names[(i + j) % 5])."]
                }
            }
            return (code, pages)
        }
    }()

    /// The team offsite plan the App Store screenshots summarise, three
    /// pages in each language: a schedule whose times and days belong to
    /// their own items, which a summary must not swap (PM, 2026-12-07: "lunch
    /// at 12:00, and a wrap-up at 14:00"; the autumn planning moved to Friday).
    static let plans: [(language: String, pages: [[String]])] = [
        ("en", [
            ["Team Offsite Plan", "Spring 2027 · Design team",
             "The design team’s spring offsite is on 18 and 19 March 2027 at Lakeside Lodge, two hours north of the city. Twelve people are going.",
             "Goals", "• Plan the autumn release and agree on its three main features.",
             "• Review what customers told us in the winter survey.", "• Agree on next year’s hiring plan."],
            ["Schedule", "Thursday 18 March", "9:30  Arrive and settle in", "10:00  Autumn release planning", "14:00  Customer survey review",
             "19:00  Team dinner at the lodge", "Friday 19 March", "9:00  Hiring plan for next year", "12:00  Lunch and wrap-up",
             "14:00  Coach back to the office"],
            ["Travel and budget", "The coach leaves the office at 7:30 on Thursday 18 March. Rooms are shared, two people to a room.",
             "Budget: $4,800 for twelve people: lodging $2,900, meals $1,200 and the coach $700.",
             "Please send dietary needs and questions to Ana Ruiz by 1 March."],
        ]),
        ("fr", [
            ["Plan de la retraite d’équipe", "Printemps 2027 · Équipe design",
             "La retraite de printemps de l’équipe design a lieu les 18 et 19 mars 2027 au Chalet du Lac, à deux heures au nord de la ville. Douze personnes y participent.",
             "Objectifs", "• Planifier la version d’automne et choisir ses trois fonctions principales.",
             "• Passer en revue ce que les clients ont dit dans le sondage d’hiver.", "• S’entendre sur le plan d’embauche de l’an prochain."],
            ["Programme", "Jeudi 18 mars", "9 h 30  Arrivée et installation", "10 h  Planification de la version d’automne",
             // Friday's first row is the App Store sample's since `9f4e50f`:
             // with "Plan d’embauche de l’an prochain" Apple's model put
             // Thursday's planning on Friday, the same way on every take.
             "14 h  Revue du sondage clients", "19 h  Souper d’équipe au chalet", "Vendredi 19 mars", "9 h  Embauches de l’an prochain",
             "12 h  Dîner et bilan", "14 h  Retour en autocar au bureau"],
            ["Transport et budget", "L’autocar part du bureau à 7 h 30 le jeudi 18 mars. Les chambres sont partagées, deux personnes par chambre.",
             "Budget : 4 800 $ pour douze personnes : hébergement 2 900 $, repas 1 200 $ et autocar 700 $.",
             "Envoyez vos besoins alimentaires et vos questions à Ana Ruiz avant le 1er mars."],
        ]),
        ("es", [
            ["Plan del retiro del equipo", "Primavera 2027 · Equipo de diseño",
             "El retiro de primavera del equipo de diseño es el 18 y 19 de marzo de 2027 en el Refugio del Lago, a dos horas al norte de la ciudad. Van doce personas.",
             "Objetivos", "• Planear la versión de otoño y acordar sus tres funciones principales.",
             "• Revisar lo que dijeron los clientes en la encuesta de invierno.", "• Acordar el plan de contratación del próximo año."],
            ["Programa", "Jueves 18 de marzo", "9:30  Llegada e instalación", "10:00  Planeación de la versión de otoño",
             "14:00  Revisión de la encuesta a clientes", "19:00  Cena del equipo en el refugio", "Viernes 19 de marzo",
             "9:00  Plan de contratación del próximo año", "12:00  Comida y cierre", "14:00  Regreso en autobús a la oficina"],
            ["Transporte y presupuesto", "El autobús sale de la oficina a las 7:30 el jueves 18 de marzo. Las habitaciones son compartidas, dos personas por habitación.",
             "Presupuesto: $96,000 para doce personas: hospedaje $58,000, comidas $24,000 y autobús $14,000.",
             "Envía tus necesidades alimentarias y preguntas a Ana Ruiz antes del 1 de marzo."],
        ]),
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
