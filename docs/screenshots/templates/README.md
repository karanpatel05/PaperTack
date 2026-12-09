# Templates gallery: pictures for review (slice 1, 2026-12-08)

The six ready-made documents of the first slice, and the gallery that offers them. The page pictures are drawn by the app's own renderer (`PageRenderer.templatePreview`), the same code that draws the page on screen and into an exported PDF; the screenshots are from the iOS Simulator.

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
| `page-meeting-notes-es-us-letter.png` | Meeting Notes, Spanish, on US Letter (notebooks are A4 today; this shows the layout is ready for Letter) |

Regenerate all of them, in en, fr and es, on A4 and Letter: `PAPERTACK_TEMPLATE_SHOTS=<folder> ./scripts/test.sh --filter writesThePagesAsPictures`.

## The app

| Picture | What it is |
|---|---|
| `home-iphone.png` | Home on an iPhone, with the Templates card in the quick actions |
| `gallery-iphone.png`, `gallery-iphone-all-six.png` | The gallery on an iPhone 17 Pro: its head, and scrolled to its end |
| `preview-invoice-iphone.png` | The invoice's preview, with Use Template |
| `notebook-invoice-iphone.png` | The notebook Use Template made, open in the editor |
| `gallery-ipad.png` | The gallery on an iPad Pro 13 |
| `preview-report-ipad.png` | The report's preview on the iPad |
| `notebook-invoice-ipad.png` | The invoice notebook open on the iPad |
