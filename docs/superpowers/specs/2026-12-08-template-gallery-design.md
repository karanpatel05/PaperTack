# Templates gallery: design note

2026-12-08, templates engineer (PM team). Owner: "add pre built modern style template use magic ui, or aceternity UI for design reference", then "Just pick and start". The concept board's Templates tile (`docs/design/mockups/papertack-feature-atlas.png`) is the shape: categories, six ready-made documents.

## What a template is

A template is a **ready-made notebook**: one or more designed pages, made in one transaction, named after the template and opened. Nothing about it is special afterwards. It is an ordinary notebook, so it counts toward the free plan's three, and it is written on, typed into, exported, printed and synced like any other.

- `DocumentTemplate` (`PaperTackCore`, new): an enum of the templates, each with a `category` (business, personal, academic, legal) and its `pages`, a list of `PageTemplate` papers. It is never stored; only the pages it makes are.
- **Each designed page is a new `PageTemplate` paper** (`docMeetingNotes`, `docProjectPlan`, `docInvoice`, `docReportCover`, `docReportBody`, `docChecklist`, `docLetter`, and six more in the second slice), in a fourth picker group, `document`. The raw value goes in the `pages.template` column that every paper already uses: **no schema change**, and sync already refuses a paper it does not know. Raw values are permanent.
- **The paper is the print; the words are text boxes.** Cards, bands, rules and tick boxes come from `PageTemplateLayout` and cannot be erased or dragged by accident. Every heading and placeholder is an ordinary text box written when the page is made, in the reader's language (`TemplateHeadings`, as the meeting and planner papers do). No calculations: an invoice's totals are boxes to write in.
- A page added later from the Add Page sheet gets its headings too. A page appended by scrolling past the end gets them when the last page is a document page (a ruled paper still appends bare, as today).

## What the renderer gains

`PageTemplateLayout` gains three things, all empty for the 18 existing papers, which keep their code path and draw as before (pinned by a test of their geometry):

- `shapes`: rounded rectangles drawn first, in order, each with an optional fill (a solid tint, or one left-to-right gradient of two tints) and an optional hairline. These are the bento cards, the tinted bands and the header's gradient. Tints are opaque, light and print-safe; no transparency, so greyscale and PDF/A are not affected.
- `ruleColor`: the colour of a page's rules, dots and boxes when it is not the historic blue.
- `Heading.color` and `Heading.alignment`: a title in ink, labels in slate, an amount right-aligned. Nil and leading are the existing grey labels.

`PageRenderer.drawTemplate` draws `shapes` before everything else and is otherwise unchanged. One fix came with this: `uprightSourceRaster`, which redaction flattens a page from, drew a paper with no flip, so a redacted notebook page's paper came out upside down. Nobody had seen it on blank or lined paper; a document page's header would have gone to the foot. `PageRenderer.templatePreview` (new) draws a paper with its text boxes into a bitmap with no store: the gallery's thumbnails and preview are the real page, not artwork.

**Type.** Text boxes draw in Helvetica, Times or Courier, and the owner's rule of 2026-11-22 is that page content keeps its own fonts. The templates use Helvetica and get their hierarchy from size, weight and colour. Plus Jakarta Sans on the page would be a new text-box font, embedded in every PDF: a separate slice, raised with the PM.

**Paper size.** Notebook pages are A4 (`LibraryStore.notebookPageSize`); nothing chooses a size. Every layout is computed from the page's size and tested on A4 and US Letter, so the templates are ready if notebooks gain Letter. Adding the size is not part of this.

## Where the gallery sits

`TemplateGalleryView` (`PaperTackUI`, new): category chips (All, Business, Personal, Academic, Legal), a grid of cards with the rendered first page, the name and the page count; a card opens a preview of every page with **Use Template**. Chrome follows `docs/CLEAN_NATIVE_DESIGN.md`: paper-white ground, white cards, hairlines, violet only on the selected chip and the primary button. The colour is on the pages.

- **Home:** a Templates card in the quick actions, after New Note, on iPhone, iPad and Mac. The phone's row has four cards now, with less air between and inside them so that a one-word name stays whole.
- **New Notebook sheet:** a first row, "Start from a Template", which pushes the gallery inside the sheet.
- **Add Page sheet:** the document pages are a fourth group, "Document Pages", so another invoice page or report page can be added to any notebook, with its headings. The New Notebook sheet's list and the Insert panel's row stay papers only: two of the pages share a name with a paper (Checklist, Project Plan), and a row with no headings cannot tell them apart.
- **File menu (Mac, iPad keyboards):** New from Template…, with no key of its own.
- One sheet, presented from `LibraryPresentations` by `LibraryModel.isShowingTemplates`; `-PaperTackDebugShowTemplates YES` opens it for screenshots.
- **Categories:** a chip is shown only for a category that has a template, so the first slice shows All, Business and Personal; Academic and Legal arrive with their templates.

Free. Making a notebook goes through `withNotebookAllowance`, like New Notebook; over the allowance the paywall is shown.

## Proof

Unit: every heading fits its box in en, fr and es on A4 and Letter; shapes and headings stay on the page and headings do not overlap; the 18 papers' geometry is unchanged; a template makes its pages and headings in one transaction and respects the allowance. Export: a template page's PDF has its words as text and its bands where designed. UI tests (iPhone, English): the gallery opens from Home and from New Notebook, filters, previews, makes a notebook that opens and survives relaunch. iPad, French and Spanish are left for QA's batch check.
