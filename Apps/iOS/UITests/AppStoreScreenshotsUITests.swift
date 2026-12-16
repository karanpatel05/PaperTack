import CoreGraphics
import UIKit
import XCTest
import PaperTackCore
import PaperTackStore

/// Makes the App Store screenshots (owner, 2026-12-04: "Yes go ahead"). Skips
/// unless the runner is given an output folder:
///
///     TEST_RUNNER_PAPERTACK_SHOTS_OUT=<dir> TEST_RUNNER_PAPERTACK_SHOTS_LIBRARY=/tmp/pt-appstore-lib- \
///     scripts/ui-test-one.sh --device <udid> AppStoreScreenshotsUITests
///
/// `TEST_RUNNER_PAPERTACK_SHOTS_LANGUAGES=en,fr` and
/// `TEST_RUNNER_PAPERTACK_SHOTS_SCREENS=07-summary,08-ask` make only some.
///
/// The libraries `<prefix>en`, `<prefix>fr` and `<prefix>es` are seeded first
/// from `Samples/` by `scripts/appstore-screenshots-seed.sh`, with names in
/// each language (see `docs/screenshots/appstore/README.md`). This adds a
/// notebook of synthetic handwriting, synthetic markup on the letter, and the
/// AI screens' synthetic documents: a café receipt, a team offsite plan, a
/// host's welcome note and board minutes, nobody's real hand or papers.
///
/// The AI screens (07–10) use Apple's own on-device model, not the test model,
/// so they show what the app really gives: run them on a simulator whose
/// system runs Apple's model (iOS 26.5; on iOS 27.0 it fails). They open
/// through `-PaperTackDebugShowAI`, with no taps, since the iOS 26.5 iPad's
/// taps land to the right. Each one's words are written beside its PNG
/// (`<name>.txt`) to check the language and the pages cited. Screen 11 is
/// Find & Redact's names on board minutes, read by Apple's language tagger
/// with no model (on iOS 26.5; iOS 27.0 finds none).
@MainActor final class AppStoreScreenshotsUITests: XCTestCase {
    private struct Words {
        let letter, notebook, margin: String
        let notes: String
        let receipt: String
        let receiptRows: [ReceiptRow]
        let plan: String
        let planPages: [DocumentPage]
        let question: String
        let note: String
        let notePage: DocumentPage
        let minutes: String
        let minutesPage: DocumentPage
    }

    private enum ReceiptRow {
        case shop(String), line(String), rule, item(String, String), total(String, String), gap
    }

    private struct DocumentPage {
        let title: String
        let subtitle: String?
        let body: String
    }

    private static let welcomeNoteEnglish = DocumentPage(
        title: "Welcome to the cottage!", subtitle: nil,
        body: "The key is in the small box by the front door. Wi-Fi: Lakeside-Guest.\n\n"
            + "Firewood is in the shed behind the house, and there are kayaks by the dock. Life jackets hang inside the shed door.\n\n"
            + "Please turn off the heating and lock the door when you leave on Sunday. Checkout is at 11 a.m.\n\n"
            + "Enjoy your stay!")

    private let words: [String: Words] = [
        "en": Words(letter: "Welcome Letter", notebook: "Meeting Notes", margin: "important",
                    notes: "notes for monday\nbuy paper\nsend the draft",
                    receipt: "Café Receipt",
                    receiptRows: [.shop("HARBOUR LANE CAFÉ"), .line("14 Quay Street"),
                                  .line("Receipt 0482 · 12 January 2027"), .rule,
                                  .item("Flat white", "$4.20"), .item("Almond croissant", "$3.60"),
                                  .item("Orange juice", "$3.80"), .rule,
                                  .item("Subtotal", "$11.60"), .item("Tax", "$0.96"), .total("Total", "$12.56"),
                                  .gap, .line("Paid by card"), .line("Thank you for visiting!")],
                    plan: "Team Offsite Plan",
                    planPages: [
                        DocumentPage(title: "Team Offsite Plan", subtitle: "Spring 2027 · Design team",
                                     body: "The design team’s spring offsite is on 18 and 19 March 2027 at Lakeside Lodge, two hours north of the city. Twelve people are going.\n\n"
                                         + "Goals\n• Plan the autumn release and agree on its three main features.\n"
                                         + "• Review what customers told us in the winter survey.\n• Agree on next year’s hiring plan."),
                        DocumentPage(title: "Schedule", subtitle: nil,
                                     body: "Thursday 18 March\n9:30  Arrive and settle in\n10:00  Autumn release planning\n14:00  Customer survey review\n19:00  Team dinner at the lodge\n\n"
                                         + "Friday 19 March\n9:00  Hiring plan for next year\n12:00  Lunch and wrap-up\n14:00  Coach back to the office"),
                        DocumentPage(title: "Travel and budget", subtitle: nil,
                                     body: "The coach leaves the office at 7:30 on Thursday 18 March. Rooms are shared, two people to a room.\n\n"
                                         + "Budget: $4,800 for twelve people: lodging $2,900, meals $1,200 and the coach $700.\n\n"
                                         + "Please send dietary needs and questions to Ana Ruiz by 1 March."),
                    ],
                    question: "When does the coach leave?",
                    note: "Note from the Host",
                    notePage: DocumentPage(title: "Bienvenue au chalet !", subtitle: nil,
                                           body: "La clé est dans la petite boîte près de la porte d’entrée. Wi-Fi : Lakeside-Guest.\n\n"
                                               + "Le bois de chauffage est dans la remise derrière la maison, et des kayaks vous attendent au bord du lac. Les gilets de sauvetage sont accrochés derrière la porte de la remise.\n\n"
                                               + "Merci d’éteindre le chauffage et de verrouiller la porte en partant dimanche. Le départ est à 11 h.\n\n"
                                               + "Bon séjour !"),
                    minutes: "Board Minutes",
                    minutesPage: DocumentPage(title: "Board meeting minutes", subtitle: "14 January 2027",
                                              body: "Present: Maya Okafor (chair), Daniel Brooks, Priya Natarajan and Tom Becker.\n\n"
                                                  + "Maya Okafor opened the meeting at Harbour Hall in Portsmouth. Daniel Brooks reported that Fieldstone Design will deliver the new signs in March.\n\n"
                                                  + "Priya Natarajan will write to the City Library about the spring fair. Tom Becker will send the budget to the members before the next meeting.")),
        "fr": Words(letter: "Lettre de bienvenue", notebook: "Notes de réunion", margin: "important",
                    notes: "notes du lundi\nacheter du papier\nenvoyer le brouillon",
                    receipt: "Reçu du café",
                    receiptRows: [.shop("CAFÉ DU QUAI"), .line("14, rue du Port"),
                                  .line("Reçu 0482 · 12 janvier 2027"), .rule,
                                  .item("Café au lait", "4,20 $"), .item("Croissant aux amandes", "3,60 $"),
                                  .item("Jus d’orange", "3,80 $"), .rule,
                                  .item("Sous-total", "11,60 $"), .item("Taxes", "0,96 $"), .total("Total", "12,56 $"),
                                  .gap, .line("Payé par carte"), .line("Merci de votre visite !")],
                    plan: "Plan de la retraite d’équipe",
                    // Friday's first row is "Embauches de l’an prochain", not "Plan
                    // d’embauche…": with that wording Apple's model summarised the
                    // schedule with Thursday's planning on Friday, the same way on every
                    // take (core engineer 2's measurement, 2026-12-09).
                    planPages: [
                        DocumentPage(title: "Plan de la retraite d’équipe", subtitle: "Printemps 2027 · Équipe design",
                                     body: "La retraite de printemps de l’équipe design a lieu les 18 et 19 mars 2027 au Chalet du Lac, à deux heures au nord de la ville. Douze personnes y participent.\n\n"
                                         + "Objectifs\n• Planifier la version d’automne et choisir ses trois fonctions principales.\n"
                                         + "• Passer en revue ce que les clients ont dit dans le sondage d’hiver.\n• S’entendre sur le plan d’embauche de l’an prochain."),
                        DocumentPage(title: "Programme", subtitle: nil,
                                     body: "Jeudi 18 mars\n9 h 30  Arrivée et installation\n10 h  Planification de la version d’automne\n14 h  Revue du sondage clients\n19 h  Souper d’équipe au chalet\n\n"
                                         + "Vendredi 19 mars\n9 h  Embauches de l’an prochain\n12 h  Dîner et bilan\n14 h  Retour en autocar au bureau"),
                        DocumentPage(title: "Transport et budget", subtitle: nil,
                                     body: "L’autocar part du bureau à 7 h 30 le jeudi 18 mars. Les chambres sont partagées, deux personnes par chambre.\n\n"
                                         + "Budget : 4 800 $ pour douze personnes : hébergement 2 900 $, repas 1 200 $ et autocar 700 $.\n\n"
                                         + "Envoyez vos besoins alimentaires et vos questions à Ana Ruiz avant le 1er mars."),
                    ],
                    question: "À quelle heure part l’autocar ?",
                    note: "Welcome Note", notePage: welcomeNoteEnglish,
                    minutes: "Compte rendu du conseil",
                    minutesPage: DocumentPage(title: "Compte rendu de la réunion du conseil", subtitle: "14 janvier 2027",
                                              body: "Présents : Camille Durand (présidente), Julien Moreau, Inès Lefèvre et Marc Girard.\n\n"
                                                  + "Camille Durand ouvre la séance à la salle Harbour, à Lyon. Julien Moreau annonce que l’atelier Fieldstone Design livrera les nouveaux panneaux en mars.\n\n"
                                                  + "Inès Lefèvre écrira à la bibliothèque municipale au sujet de la foire du printemps. Marc Girard enverra le budget aux membres avant la prochaine réunion.")),
        "es": Words(letter: "Carta de bienvenida", notebook: "Notas de reunión", margin: "importante",
                    notes: "notas del lunes\ncomprar papel\nenviar el borrador",
                    receipt: "Recibo del café",
                    receiptRows: [.shop("CAFÉ DEL MUELLE"), .line("Calle del Puerto 14"),
                                  .line("Recibo 0482 · 12 de enero de 2027"), .rule,
                                  .item("Café con leche", "$45.00"), .item("Croissant de almendra", "$38.00"),
                                  .item("Jugo de naranja", "$35.00"), .rule,
                                  .item("Subtotal", "$118.00"), .item("IVA", "$18.88"), .total("Total", "$136.88"),
                                  .gap, .line("Pagado con tarjeta"), .line("¡Gracias por su visita!")],
                    plan: "Plan del retiro del equipo",
                    planPages: [
                        DocumentPage(title: "Plan del retiro del equipo", subtitle: "Primavera 2027 · Equipo de diseño",
                                     body: "El retiro de primavera del equipo de diseño es el 18 y 19 de marzo de 2027 en el Refugio del Lago, a dos horas al norte de la ciudad. Van doce personas.\n\n"
                                         + "Objetivos\n• Planear la versión de otoño y acordar sus tres funciones principales.\n"
                                         + "• Revisar lo que dijeron los clientes en la encuesta de invierno.\n• Acordar el plan de contratación del próximo año."),
                        DocumentPage(title: "Programa", subtitle: nil,
                                     body: "Jueves 18 de marzo\n9:30  Llegada e instalación\n10:00  Planeación de la versión de otoño\n14:00  Revisión de la encuesta a clientes\n19:00  Cena del equipo en el refugio\n\n"
                                         + "Viernes 19 de marzo\n9:00  Plan de contratación del próximo año\n12:00  Comida y cierre\n14:00  Regreso en autobús a la oficina"),
                        DocumentPage(title: "Transporte y presupuesto", subtitle: nil,
                                     body: "El autobús sale de la oficina a las 7:30 el jueves 18 de marzo. Las habitaciones son compartidas, dos personas por habitación.\n\n"
                                         + "Presupuesto: $96,000 para doce personas: hospedaje $58,000, comidas $24,000 y autobús $14,000.\n\n"
                                         + "Envía tus necesidades alimentarias y preguntas a Ana Ruiz antes del 1 de marzo."),
                    ],
                    question: "¿A qué hora sale el autobús?",
                    note: "Nota de bienvenida", notePage: welcomeNoteEnglish,
                    minutes: "Acta del consejo",
                    minutesPage: DocumentPage(title: "Acta de la reunión del consejo", subtitle: "14 de enero de 2027",
                                              body: "Asistentes: Lucía Fernández (presidenta), Javier Núñez, Elena Ortega y Pablo Ruiz.\n\n"
                                                  + "Lucía Fernández abrió la reunión en la sala Harbour, en Sevilla. Javier Núñez informó que el taller Fieldstone Design entregará los nuevos letreros en marzo.\n\n"
                                                  + "Elena Ortega escribirá a la Biblioteca Municipal sobre la feria de primavera. Pablo Ruiz enviará el presupuesto a los miembros antes de la próxima reunión.")),
    ]

    private static let allScreens = ["01-home", "02-library", "03-markup", "04-notebook", "05-document-tools", "06-reading",
                                     "07-summary", "08-ask", "09-key-details", "10-translate", "11-find-redact"]

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// `TEST_RUNNER_PAPERTACK_SHOTS_TAP_DX=-46` makes up for the iOS 26.5
    /// iPad's taps, which land about 46 points to the right (memory
    /// `ipad-26-5-tap-offset`). Used where a tap's place matters.
    private var tapDX: Double { Double(ProcessInfo.processInfo.environment["PAPERTACK_SHOTS_TAP_DX"] ?? "") ?? 0 }

    func testAppStoreScreenshots() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let out = environment["PAPERTACK_SHOTS_OUT"], let prefix = environment["PAPERTACK_SHOTS_LIBRARY"] else {
            throw XCTSkip("Set TEST_RUNNER_PAPERTACK_SHOTS_OUT and TEST_RUNNER_PAPERTACK_SHOTS_LIBRARY to make the screenshots.")
        }
        let languages = environment["PAPERTACK_SHOTS_LANGUAGES"]?.split(separator: ",").map(String.init) ?? ["en", "fr", "es"]
        let screens = environment["PAPERTACK_SHOTS_SCREENS"]?.split(separator: ",").map(String.init) ?? Self.allScreens
        for language in languages {
            let library = URL(fileURLWithPath: prefix + language)
            let words = try XCTUnwrap(self.words[language])
            try await prepare(library, words: words)
            let folder = URL(fileURLWithPath: out).appendingPathComponent(language)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try shoot(library, language: language, words: words, screens: Set(screens), into: folder)
        }
    }

    // MARK: - The library's synthetic additions

    private func ink(_ points: [CGPoint], on page: PageID, z: String, tool: InkStroke.Tool = .pen,
                     color: RGBAColor = .init(red: 0.1, green: 0.16, blue: 0.4), width: Double = 2.6) -> PageObject {
        PageObject(pageID: page, zKey: z,
                   payload: .ink(InkStroke(tool: tool, color: color, width: width, points: points.map { InkPoint(x: $0.x, y: $0.y) })),
                   modifiedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    private func prepare(_ library: URL, words: Words) async throws {
        let store = try LibraryStore(directory: library)
        let items = try await store.items(in: .all)
        // The letter: its total highlighted, a word circled and a note beside it.
        if let letter = items.first(where: { $0.item.name == words.letter })?.item,
           let page = try await store.pages(of: letter.id).first, try await store.objects(on: page.id).isEmpty {
            let yellow = RGBAColor(red: 1, green: 0.82, blue: 0) // the highlighter adds its own translucency
            try await store.saveObject(ink([CGPoint(x: 70, y: 180), CGPoint(x: 250, y: 181)], on: page.id, z: "m000",
                                     tool: .highlighter, color: yellow, width: 16))
            try await store.saveObject(ink([CGPoint(x: 70, y: 158), CGPoint(x: 400, y: 159)], on: page.id, z: "m001",
                                     tool: .highlighter, color: yellow, width: 16))
            let circle = (0...36).map { step -> CGPoint in
                let angle = Double(step) / 36 * 2 * .pi
                return CGPoint(x: 160 + 108 * cos(angle), y: 180 + 20 * sin(angle))
            }
            try await store.saveObject(ink(circle, on: page.id, z: "m002", color: .init(red: 0.85, green: 0.15, blue: 0.2)))
            for (index, path) in try SyntheticHandwriting.strokes(words.margin, origin: CGPoint(x: 330, y: 250), size: 22).enumerated() {
                try await store.saveObject(ink(path, on: page.id, z: String(format: "m1%02d", index),
                                         color: .init(red: 0.85, green: 0.15, blue: 0.2)))
            }
            try await store.saveObject(ink([CGPoint(x: 325, y: 238), CGPoint(x: 275, y: 200)], on: page.id, z: "m200",
                                     color: .init(red: 0.85, green: 0.15, blue: 0.2)))
        }
        // The AI screens' documents, with real PDF text for the model to read.
        // Made before the notebook, so Home's recent documents show the notes,
        // the plan and the receipt.
        let names = Set(items.map(\.item.name))
        let receiptSize = CGSize(width: 300, height: 520)
        let letterSize = CGSize(width: 612, height: 792)
        let documents: [(String, Data, CGSize, Int)] = [
            (words.note, documentPDF([words.notePage], size: letterSize), letterSize, 1),
            (words.minutes, documentPDF([words.minutesPage], size: letterSize), letterSize, 1),
            (words.receipt, receiptPDF(words.receiptRows, size: receiptSize), receiptSize, 1),
            (words.plan, documentPDF(words.planPages, size: letterSize), letterSize, words.planPages.count),
        ]
        for (name, data, size, count) in documents where !names.contains(name) {
            let asset = try store.assets.store(data, kind: .pdf, originalFilename: "\(name).pdf")
            _ = try await store.createItem(kind: .document, name: name, pages: (0..<count).map {
                .init(sourceSize: size, content: .pdfPage(asset.id, index: $0))
            }, assets: [asset])
        }
        // A notebook written by hand.
        if !items.contains(where: { $0.item.name == words.notebook }) {
            let lined: [LibraryStore.NewPage] = [.init(sourceSize: CGSize(width: 612, height: 792), content: .template(.lined))]
            let notebook = try await store.createItem(kind: .notebook, name: words.notebook, pages: lined, assets: [])
            let pages = try await store.pages(of: notebook.id)
            let page = try XCTUnwrap(pages.first)
            for (index, path) in try SyntheticHandwriting.strokes(words.notes, origin: CGPoint(x: 70, y: 150), size: 22).enumerated() {
                try await store.saveObject(ink(path, on: page.id, z: String(format: "h%03d", index)))
            }
        }
    }

    // MARK: - Synthetic PDFs

    private func attributed(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = .black,
                            alignment: NSTextAlignment = .left, spacing: CGFloat = 4) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineSpacing = spacing
        paragraph.paragraphSpacing = spacing
        return NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                             .foregroundColor: color, .paragraphStyle: paragraph])
    }

    /// Draws `text` across `width` from `y`; returns the y below it.
    private func draw(_ text: NSAttributedString, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        let height = ceil(text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
        text.draw(with: CGRect(x: x, y: y, width: width, height: height), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return y + height
    }

    private func documentPDF(_ pages: [DocumentPage], size: CGSize) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { context in
            let margin: CGFloat = 72, width = size.width - 2 * margin
            for page in pages {
                context.beginPage()
                var y = draw(attributed(page.title, size: 26, weight: .bold), x: margin, y: margin, width: width)
                if let subtitle = page.subtitle {
                    y = draw(attributed(subtitle, size: 13, color: .darkGray), x: margin, y: y + 6, width: width)
                }
                _ = draw(attributed(page.body, size: 14, spacing: 6), x: margin, y: y + 24, width: width)
            }
        }
    }

    private func receiptPDF(_ rows: [ReceiptRow], size: CGSize) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { context in
            context.beginPage()
            let margin: CGFloat = 28, width = size.width - 2 * margin
            var y: CGFloat = 36
            for row in rows {
                switch row {
                case .shop(let name):
                    y = draw(attributed(name, size: 18, weight: .bold, alignment: .center), x: margin, y: y, width: width) + 4
                case .line(let words):
                    y = draw(attributed(words, size: 11, color: .darkGray, alignment: .center), x: margin, y: y, width: width) + 2
                case .rule:
                    UIColor.lightGray.setFill()
                    UIRectFill(CGRect(x: margin, y: y + 8, width: width, height: 0.75))
                    y += 18
                case .item(let label, let amount), .total(let label, let amount):
                    let bold: UIFont.Weight
                    let size: CGFloat
                    if case .total = row { (bold, size) = (.bold, 15) } else { (bold, size) = (.regular, 12) }
                    _ = draw(attributed(label, size: size, weight: bold), x: margin, y: y, width: width * 0.7)
                    y = draw(attributed(amount, size: size, weight: bold, alignment: .right), x: margin, y: y, width: width) + 3
                case .gap:
                    y += 14
                }
            }
        }
    }

    // MARK: - The screens

    private func launch(_ library: URL, language: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let locale = ["en": "en_US", "fr": "fr_CA", "es": "es_MX"][language] ?? "en_US"
        // Home's greeting goes by the hour: pinned to the morning, so it
        // reads the same under the 9:41 status bar whenever this runs.
        app.launchArguments = ["-PaperTackDebugGreetingHour", "9",
                               "-PaperTackLibraryPath", library.path, "-PaperTackDebugSkipWelcome", "YES",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + extra
        app.launch()
        return app
    }

    private func save(_ name: String, in folder: URL) throws {
        sleep(2) // animations and thumbnails settle
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    /// The words an AI screen showed, kept beside its PNG.
    private func note(_ lines: [String], as name: String, in folder: URL) throws {
        try (lines.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func elements(_ prefix: String, in app: XCUIApplication) -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).allElementsBoundByIndex
    }

    /// Waits for the first of `ids` to appear; nil when none does in time.
    private func first(of ids: [String], in app: XCUIApplication, timeout: TimeInterval) -> String? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let found = ids.first(where: { element($0, in: app).exists }) { return found }
            usleep(500_000)
        }
        return nil
    }

    private func shoot(_ library: URL, language: String, words: Words, screens: Set<String>, into folder: URL) throws {
        var app: XCUIApplication
        if screens.contains("01-home") || screens.contains("02-library") {
            app = launch(library, language: language)
            XCTAssertTrue(element("home-profile", in: app).waitForExistence(timeout: 30), "\(language): no Home")
            if screens.contains("01-home") { try save("01-home", in: folder) }
            if screens.contains("02-library") && !isPad {
                element("home-files", in: app).tap()
                let documents = app.cells.containing(.any, identifier: "files-documents").firstMatch
                XCTAssertTrue(documents.waitForExistence(timeout: 10), "\(language): no All Documents")
                documents.tap()
                XCTAssertTrue(element("library-filter-recent", in: app).waitForExistence(timeout: 10), "\(language): no library")
                // The grid: the first of the layout control's two segments.
                let layout = element("library-layout", in: app)
                if layout.exists, layout.buttons.count == 2 { layout.buttons.element(boundBy: 0).tap() }
                try save("02-library", in: folder)
            }
            app.terminate()
        }
        // On an iPad, All Documents and its grid come from launch arguments,
        // with no taps: the iOS 26.5 iPad's taps land to the right.
        if screens.contains("02-library") && isPad {
            app = launch(library, language: language, extra: ["-PaperTackDebugShowAllDocuments", "YES", "-libraryLayout", "grid"])
            XCTAssertTrue(element("library-filter-recent", in: app).waitForExistence(timeout: 30), "\(language): no library")
            try save("02-library", in: folder)
            app.terminate()
        }

        for name in ["03-markup", "04-notebook", "05-document-tools", "06-reading"] where screens.contains(name) {
            let item = name == "04-notebook" ? words.notebook : words.letter
            // An iPad opens Reading View by launch argument, with no taps.
            let reading = isPad && name == "06-reading" ? ["-PaperTackDebugShowReadingView", "YES"] : []
            app = launch(library, language: language, extra: ["-PaperTackDebugOpenItem", item] + reading)
            let panels = element("editor-panels", in: app)
            XCTAssertTrue(panels.waitForExistence(timeout: 30), "\(language): \(item) did not open")
            sleep(2) // an iPad opens with Document Tools beside the page
            let tools = element("pdf-tools-list", in: app)
            switch name {
            case "05-document-tools":
                if !tools.exists { panels.tap() }
                XCTAssertTrue(tools.waitForExistence(timeout: 10), "\(language): no Document Tools")
            case "06-reading" where isPad:
                sleep(2)
            case "06-reading":
                let title = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", item)).firstMatch
                XCTAssertTrue(title.waitForExistence(timeout: 10), "\(language): no title menu")
                title.tap()
                // A menu's items lose their identifiers: found by their words.
                let label = ["en": "Reading View", "fr": "Mode lecture", "es": "Vista de lectura"][language] ?? "Reading View"
                let reading = app.buttons[label].firstMatch
                XCTAssertTrue(reading.waitForExistence(timeout: 10), "\(language): no Reading View")
                reading.tap()
                sleep(2)
            default:
                // The page itself, as large as it goes.
                if tools.exists { panels.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: tapDX, dy: 0)).tap() }
            }
            try save(name, in: folder)
            app.terminate()
        }

        try shootAI(library, language: language, words: words, screens: screens, into: folder)
    }

    /// `TEST_RUNNER_PAPERTACK_SHOTS_AI=fake` runs the AI screens on the test
    /// model, to check this test's steps where Apple's model can't run. Never
    /// for the App Store: each note's first line says which model it was.
    private var aiMode: String? { ProcessInfo.processInfo.environment["PAPERTACK_SHOTS_AI"] }
    private var modelLine: String { aiMode.map { "model: \($0) (checking the steps only, not for the App Store)" } ?? "model: Apple's, on the device" }

    /// Scrolls the sheet's form until `element` can be tapped. Up only: a
    /// downward swipe could close the sheet.
    private func scrolledTo(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        var swipes = 0
        while swipes < 8, !(element.exists && element.isHittable) {
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
            swipes += 1
        }
        return element
    }

    /// Find & Redact's People, Places and Organizations on the board minutes,
    /// shown on the page. No model: Apple's language tagger reads the names
    /// (on iOS 26.5; iOS 27.0 finds none, QA 2026-12-04).
    private func shootFindRedact(_ library: URL, language: String, words: Words, into folder: URL) throws {
        let app = openAI("findRedact", item: words.minutes, library: library, language: language)
        XCTAssertTrue(app.textFields["find-redact-query"].waitForExistence(timeout: 15), "\(language): no Find & Redact")
        let names = scrolledTo(app.switches["find-redact-pattern-peoplePlacesOrganizations"], in: app)
        XCTAssertTrue(names.isHittable, "\(language): no names option")
        // On the switch itself: a tap on the row's words doesn't turn it on.
        if names.value as? String != "1" {
            names.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).withOffset(CGVector(dx: tapDX, dy: 0)).tap()
        }
        XCTAssertEqual(names.value as? String, "1", "\(language): the names option didn't turn on")
        scrolledTo(app.buttons["find-redact-search"], in: app).tap()
        // Under load the search took over 30 seconds (2026-12-07).
        let settled = first(of: ["find-redact-summary", "find-redact-none", "find-redact-no-text"], in: app, timeout: 90)
        XCTAssertEqual(settled, "find-redact-summary", "\(language): nothing found (\(settled ?? "still searching"))")
        guard settled == "find-redact-summary" else { app.terminate(); return }
        let page = scrolledTo(app.switches["find-redact-page-1"], in: app)
        try note(["names: Apple's language tagger, on the device", element("find-redact-summary", in: app).label, page.label],
                 as: "11-find-redact", in: folder)
        scrolledTo(app.buttons["find-redact-preview-1"], in: app).tap()
        sleep(2)
        try save("11-find-redact", in: folder)
        app.terminate()
    }

    /// Opens a document straight onto an AI screen (`-PaperTackDebugShowAI`).
    private func openAI(_ screen: String, item: String, library: URL, language: String, extra: [String] = []) -> XCUIApplication {
        let model = aiMode.map { ["-PaperTackDebugAI", $0] } ?? []
        let app = launch(library, language: language,
                         extra: ["-PaperTackDebugOpenItem", item, "-PaperTackDebugShowAI", screen] + model + extra)
        XCTAssertTrue(element("editor-panels", in: app).waitForExistence(timeout: 30), "\(language): \(item) did not open")
        return app
    }

    private func shootAI(_ library: URL, language: String, words: Words, screens: Set<String>, into folder: URL) throws {
        // Apple's model can take a while, the first time above all, and a
        // summary is read in sections since `2ef10f5`: the engine gives a
        // request up to 300 seconds.
        let modelTime: TimeInterval = 330

        if screens.contains("07-summary") {
            let app = openAI("summary", item: words.plan, library: library, language: language)
            let settled = first(of: ["ai-summary-point-0", "ai-summary-empty", "ai-problem"], in: app, timeout: modelTime)
            XCTAssertEqual(settled, "ai-summary-point-0", "\(language): no summary (\(settled ?? "still summarizing"))")
            if let settled, settled != "ai-summary-point-0" {
                try note([modelLine, "no summary: \(settled): \(element(settled, in: app).label)"], as: "07-summary", in: folder)
            }
            if settled == "ai-summary-point-0" {
                sleep(1)
                let points = elements("ai-summary-point-", in: app).map(\.label)
                let pages = elements("ai-citation-", in: app).map(\.identifier)
                try note([modelLine] + points + ["cited: " + pages.joined(separator: " ")], as: "07-summary", in: folder)
                try save("07-summary", in: folder)
            }
            app.terminate()
        }

        if screens.contains("08-ask") {
            // A shot of an answer shows its page. The answer to the question
            // is on one page alone ("The coach leaves the office at 7:30 …",
            // the plan's page 3), so its words find that page; since
            // `c6b94b5` an answer whose words are on no page shows none. One
            // that comes back with no page is asked once more, then fails
            // (PM, 2026-12-16).
            for attempt in 1...2 {
                let app = openAI("ask", item: words.plan, library: library, language: language,
                                 extra: ["-PaperTackDebugAIQuestion", words.question])
                defer { app.terminate() }
                let settled = first(of: ["ai-answer-0", "ai-not-in-document-0", "ai-answer-problem-0"], in: app, timeout: modelTime)
                XCTAssertEqual(settled, "ai-answer-0", "\(language): no answer (\(settled ?? "still asking"))")
                guard settled == "ai-answer-0" else {
                    if let settled {
                        try note([modelLine, words.question, "no answer: \(settled): \(element(settled, in: app).label)"], as: "08-ask", in: folder)
                    }
                    break
                }
                sleep(1)
                let answer = element("ai-answer-0", in: app).label
                let pages = elements("ai-answer-citation-0-", in: app).map(\.identifier)
                if pages.isEmpty, attempt == 1 {
                    try note([modelLine, words.question, answer, "cited: no page, so asked once more"], as: "08-ask-first-try", in: folder)
                    continue
                }
                XCTAssertFalse(pages.isEmpty, "\(language): the answer \"\(answer)\" had no page on both tries: neither its words nor the "
                               + "question's were found on a page of \"\(words.plan)\"")
                try note([modelLine, words.question, answer, "cited: " + (pages.isEmpty ? "no page" : pages.joined(separator: " "))],
                         as: "08-ask", in: folder)
                if !pages.isEmpty { try save("08-ask", in: folder) }
                break
            }
        }

        if screens.contains("09-key-details") {
            let app = openAI("keyDetails", item: words.receipt, library: library, language: language)
            let settled = first(of: ["key-detail-total", "key-details-none", "key-details-failed", "key-details-refused",
                                     "key-details-unsupported-language", "key-details-no-text"], in: app, timeout: modelTime)
            XCTAssertEqual(settled, "key-detail-total", "\(language): no total (\(settled ?? "still reading"))")
            if let settled, settled != "key-detail-total" {
                try note([modelLine, "no total: \(settled): \(element(settled, in: app).label)"], as: "09-key-details", in: folder)
            }
            if settled == "key-detail-total" {
                sleep(1)
                let found = elements("key-detail-", in: app).filter { !$0.identifier.hasPrefix("key-detail-bar") }.map(\.label)
                // The total, outlined on the receipt: the tap is on a full-width row.
                element("key-detail-total", in: app).tap()
                XCTAssertTrue(element("key-detail-highlight", in: app).waitForExistence(timeout: 10), "\(language): the total isn't outlined")
                try note([modelLine] + found + ["shown: " + element("key-detail-bar-value", in: app).label], as: "09-key-details", in: folder)
                try save("09-key-details", in: folder)
            }
            app.terminate()
        }

        if screens.contains("10-translate") {
            let app = openAI("translate", item: words.note, library: library, language: language)
            let settled = first(of: ["translate-result", "translate-needs-download", "translate-unsupported", "translate-failed",
                                     "translate-choose-source"], in: app, timeout: 60)
            if settled == "translate-result" {
                sleep(1)
                try note([element("translate-source", in: app).value as? String ?? "",
                          element("translate-target", in: app).value as? String ?? "",
                          element("translate-result", in: app).label], as: "10-translate", in: folder)
                try save("10-translate", in: folder)
            } else {
                // A simulator may not have the languages, or may not translate at all.
                try note(["not translated: \(settled ?? "still checking")"], as: "10-translate", in: folder)
            }
            app.terminate()
        }

        if screens.contains("11-find-redact") {
            try shootFindRedact(library, language: language, words: words, into: folder)
        }
    }
}
