# Templates gallery: pictures (2026-12-08)

The twelve ready-made documents and the gallery that offers them. The first six were reviewed by the owner on 2026-12-08 ("Yes, build the rest"); the second six follow the same style. The page pictures are drawn by the app's own renderer (`PageRenderer.templatePreview`), the same code that draws the page on screen and into an exported PDF; the screenshots are from the iOS Simulator.

## The pages

| Picture | What it is |
|---|---|
| `page-meeting-notes-en.png` | Meeting Notes, English, A4 |
| `page-project-plan-en.png` | Project Plan, English, A4 |
| `page-invoice-en.png` | Invoice, English, A4 |
| `page-report-cover-en.png`, `page-report-body-en.png` | Report: its cover and its page, English, A4 |
| `page-checklist-en.png` | Checklist, English, A4 |
| `page-letter-en.png` | Letter, English, A4 |
| `page-invoice-fr.png` | Invoice, French, A4 |
| `page-weekly-planner-en.png` | Weekly Planner, English, A4 (the week starts where the reader's region starts it) |
| `page-monthly-budget-en.png`, `page-monthly-budget-fr.png` | Monthly Budget, English and French, A4 |
| `page-class-notes-en.png` | Class Notes, English, A4 |
| `page-study-planner-en.png` | Study Planner, English, A4 |
| `page-assignment-tracker-en.png` | Assignment Tracker, English, A4 |
| `page-agreement-en.png` | Agreement, English, A4: headings only, no legal wording |
| `page-study-planner-es-us-letter.png` | Study Planner, Spanish ("Planificador de estudio"), on US Letter |
| `page-agreement-fr.png` | Agreement, French ("Entente"), A4 |
| `page-assignment-tracker-es.png` | Assignment Tracker, Spanish ("Seguimiento de trabajos"), A4 |
| `page-meeting-notes-es-us-letter.png` | Meeting Notes, Spanish, on US Letter (notebooks are A4 today; this shows the layout is ready for Letter) |

Regenerate all of them, in en, fr and es, on A4 and Letter: `PAPERTACK_TEMPLATE_SHOTS=<folder> ./scripts/test.sh --filter writesThePagesAsPictures`.

## The app

| Picture | What it is |
|---|---|
| `home-iphone.png` | Home on an iPhone, with the Templates card in the quick actions |
| `gallery-iphone.png`, `gallery-iphone-all-six.png` | The gallery on an iPhone 17 Pro with the first six templates: its head, and scrolled to its end |
| `gallery-iphone-twelve.png`, `gallery-iphone-twelve-end.png` | The gallery with all twelve and its five chips: its head, and scrolled to its end |
| `gallery-ipad-twelve.png` | The gallery with all twelve on an iPad Pro 13 |
| `preview-invoice-iphone.png` | The invoice's preview, with Use Template |
| `notebook-invoice-iphone.png` | The notebook Use Template made, open in the editor |
| `gallery-ipad.png` | The gallery on an iPad Pro 13, first six |
| `preview-report-ipad.png` | The report's preview on the iPad |
| `notebook-invoice-ipad.png` | The invoice notebook open on the iPad |
