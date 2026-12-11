# PaperTack version 2: candidate features

Written by the PM on 2026-12-10 at the owner's request ("make a document of it, like version 2 features"). The owner asked what could be added from GoodNotes and Adobe's PDF reader; this is that list, kept for after the first release.

**Status: proposals.** Nothing here is approved, scheduled or started. Version 1 stays as it is; none of these is added before the first release. The owner chooses which ones become version 2.

**How the list was made.** Each idea was checked against the app's own screens and text on 2026-12-10, so the list holds only what PaperTack does not have. What GoodNotes and Acrobat offer is from general knowledge of those apps, not from a fresh look at their current versions; check an idea against the current app before building it.

## What version 1 already covers

These are features those two apps are known for, and PaperTack has them, so they are not on the list:

- **Notes:** tape to hide answers, presenting with a laser pointer, audio recording that replays with the notes, handwriting search and conversion to text, hold to straighten a shape, the zoom window, stickers, ready-made templates.
- **PDFs:** reading view, editing PDF text, fill and sign, redact and Find & Redact, compare, compress, merge and split, passwords, Bates numbers, headers and footers, watermarks, stamps, comments with replies, measuring, attachments, checking digital signatures, OCR, export to Word and plain text.
- **On-device AI:** summaries, Ask This Document, key details from receipts, invoices and business cards, smart names, page translation.

## Rules any version 2 feature has to keep

1. **Nothing leaves the device without the reader choosing it.** No PaperTack account and no PaperTack server. A feature that needs our own server is out unless the owner changes this rule.
2. **Flashcards and study sets do not come back.** The owner removed them on 2026-12-04.
3. **An AI feature shows nothing it cannot stand behind.** A wrong value shown is a blocker; a right value left out is acceptable. Each one is measured with Apple's model on papers the engineer has never seen before it ships.
4. **Three platforms, three languages.** iPhone, iPad and Mac together, in English, French and Spanish, sold in every country except the European Economic Area, the UK and Switzerland for now (owner, 2026-12-10).
5. **Free or Pro is the owner's call** for each feature. The suggestions below follow the split already in place: on-device AI that reads a whole document is Pro; everyday tools are Free.

## The candidates

Size is a rough guess: **small** is days, **medium** is a week or two, **large** is several weeks. All of them need their own tests and a QA pass on top.

### From GoodNotes

| # | Feature | What the reader gets | Size | Suggested tier | Notes |
|---|---|---|---|---|---|
| 1 | Your own templates | Turn any page or PDF into a reusable notebook template, beside the ready-made gallery. | Small | Free | Extends the template gallery. |
| 2 | Ruler and pen gestures | A ruler to draw along; scribble over ink to erase it; circle something to select it. | Small | Free | Gestures must not fire by accident while writing; needs care with Apple Pencil. |
| 3 | Handwriting spellcheck | Misspelt handwritten words are underlined, and the fix is offered in the reader's own handwriting. | Medium | Free or Pro | Builds on the handwriting reading already in the app. Three languages. |
| 4 | Maths help | Reads handwritten sums and checks or completes them. | Medium | Pro | New recognition work. A wrong answer shown is a blocker, as with key details. |
| 5 | Tags | Tag documents and filter the library by tag, beyond folders and colour labels. | Medium | Free | Touches the library, search, sync and backups; needs a store migration. |
| 6 | Widgets, Shortcuts and Quick Note | Home-screen widgets for recent documents, Siri and Shortcuts actions such as "scan a document", a new note from the Lock Screen or Control Center. | Medium | Free | Makes the app feel native. Widgets must respect the app lock. |
| 7 | Shared notebooks | Several people writing in one notebook through a link. | Large | To decide | Possible through iCloud sharing, so still no PaperTack account. Needs conflict handling and a clear statement of who can see what. |

### From Adobe Acrobat and Adobe Scan

| # | Feature | What the reader gets | Size | Suggested tier | Notes |
|---|---|---|---|---|---|
| 8 | Make fillable forms | Add text boxes, checkboxes, choices and signature fields to a PDF, for someone else to fill in. | Medium | Pro | Today the app fills forms but cannot make them. |
| 9 | ID and book scanning | Both sides of an ID card on one page; a two-page book scan split into two pages. | Small | Free | Extends the scanner. |
| 10 | Sign with a digital ID | Certificate-based signatures that other apps can verify. | Medium | Pro | The app can check such signatures today but not create them. Matters to business readers. |
| 11 | Ask across documents | One question asked of a whole folder, with the answer citing the documents and pages. | Medium | Pro | Depends on how much the on-device model can read at once. Same measuring rule as Ask This Document. |
| 12 | Contract details | Key Details for contracts: the parties, start and end dates, renewal, notice period, amounts. | Medium | Pro | Needs the same careful measuring as receipts and invoices, in three languages. |
| 13 | Excel and PowerPoint | Export a table to Excel; open Word, Excel and PowerPoint files as PDFs. | Medium | To decide | Check first what the system can convert on each platform without a server. |
| 14 | Tagged, accessible PDFs | Exports that carry reading order and descriptions, so screen readers can read them. | Medium | Free | Not from a competitor's headline list, but Acrobat checks for it and some readers need it. |

## Left out, and why

- **Flashcards and study sets** (GoodNotes): removed by the owner on purpose.
- **Requesting signatures from other people** (Acrobat): needs our own server and accounts to send, track and store documents.
- **A marketplace for templates and stickers** (GoodNotes): needs a store, payments and content review.
- **Google Drive, Dropbox and OneDrive connectors** (Acrobat): the system's Files picker already reaches those services on iPhone, iPad and Mac.
- **Android, Windows and web versions** (GoodNotes): a different product decision, not a feature.

## A suggested first update

If the owner wants a small, visible first update after release, these four give the most for the least work, and none needs a server:

1. Your own templates (1)
2. Make fillable forms (8)
3. Widgets, Shortcuts and Quick Note (6)
4. ID and book scanning (9)

The two AI candidates (11 and 12) are the strongest reasons to buy Pro, but each needs a measuring round like the one key details went through for version 1, so they suit a second update.

## Not decided

- Which of the fourteen the owner wants at all.
- Free or Pro for each.
- Whether shared notebooks through iCloud are wanted, given the "nothing leaves your device" promise.
- The order after the first update.
