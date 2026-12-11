# App Store screenshots

Owner, 2026-12-04: "Yes go ahead" (release checklist, App Review preparation). Plain screenshots, with no frames or captions; captions are the owner's call (proposed below).

## What they are
- **iPhone 6.9-inch** (`iphone-6.9/`): iPhone 17 Pro Max simulator, iOS 26.5, 1320 × 2868 px. Apple's required iPhone size; App Store Connect scales it down for smaller iPhones. Screens 01–06 were retaken on 2026-12-07 on the current build. 03–06 came out byte for byte the same as on 2026-12-04. 01 and 02 changed: Home's recent documents and the library now show the new synthetic documents. Screen 11 was added in French and Spanish.
- **iPad 13-inch** (`ipad-13/`): iPad Pro 13-inch (M5) simulator, iOS 27.0, 2064 × 2752 px. Apple's required iPad size. Retaken on 2026-12-07 (01–09 and 11); the status bar reads "9:41 AM Thu Jan 13", morning to match Home's greeting.
- **Mac** (`mac/`, 2026-12-07): the debug Mac app's window, 1440 × 900 px, one of Apple's accepted Mac sizes (16:10). This Mac's display is 1x (1920 × 1080), so 2880 × 1800 would need a Retina screen. The window's rounded corners are filled with white, so the PNGs have no transparency.
- **Sizes:** checked against Apple's [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/) on 2026-12-04.

## The screens, in each language

| File | Screen | Proposed caption (en) |
|---|---|---|
| `01-home.png` | Home: recent documents, folders, quick actions | Your documents, one tap away |
| `02-library.png` | All Documents as a grid, with folders | Every PDF and scan in one library |
| `03-markup.png` | A document highlighted, circled and annotated in ink | Mark up with ink and highlighter |
| `04-notebook.png` | A notebook written by hand | Take notes by hand |
| `05-document-tools.png` | Document Tools beside the document | Pages, PDF tools and export in one panel |
| `06-reading.png` | Reading View: the document's text, set for reading | Read in a clean, adjustable view |
| `07-summary.png` | Summarize: a team offsite plan's points, each citing its page | Summaries that show their sources |
| `08-ask.png` | Ask This Document: "When does the coach leave?", answered with its page | Ask your documents, get the page |
| `09-key-details.png` | Key Details: a café receipt's total outlined on the receipt | Receipts read for you |
| `10-translate.png` | Translate Page: a host's note, translated on the device (Mac, English and French; not yet in Spanish, nor on iPhone or iPad) | Translate a page, on your device |
| `11-find-redact.png` | Find & Redact: board minutes with the people, places and organizations blacked out (page 1's preview) | Find and black out names in one go |

**What's missing, and why:**
- **Home (01) was retaken on every device on 2026-12-10** (`47a68c1`): it has a Templates card now (five cards on the iPad, four on the iPhone and the Mac), cards of one width, and the phone's bottom bar with its capped text size. The test and the Mac capture pass `-PaperTackDebugGreetingHour 9`, so the greeting reads "Good morning" whenever they run. The documents' "Today at …" still comes from the real clock when the libraries are seeded: 9:35 in English, 9:39 in French and 9:43 in Spanish that morning, the last two minutes past the status bar's 9:41.
- **The iPad's shots with Document Tools open (05, 07 to 09, 11) were retaken on 2026-12-10** (`47a68c1`): held upright, the app's sidebar now folds while the panel is open, so the page is 712 points wide beside it (it was about 464) and both of its bars are whole. 03, 04 and 06 are taken with the panel hidden and are unchanged. The summaries, answers and receipt values are the same words as before.
- **Every iPad shot shows iPadOS's window resize handle,** the small curved mark in the bottom-right corner, since the first set (2026-12-07). The store shots should not have it: the whole iPad set is to be retaken once without it at the final screenshot pass (the simulator's multitasking setting "Full Screen Apps" is to be tried first).
- **07–09 are Apple's real output,** on the iPhone 17 Pro Max (iOS 26.5) and iPad Pro 13-inch (iOS 27.0) simulators with Apple Intelligence on, 2026-12-07. Nothing in them is typed or scripted.
  - **Some takes failed** ("couldn't finish", or still summarising after four minutes) and were run again. Only completed answers are kept.
  - **The English and French summaries (07) were retaken with the engine at `223f7f8`,** after core's `4a970df` changed every prompt's opening. The first takes had a slip in each: English put the wrap-up at 14:00, French put the autumn planning on Friday. The retakes have none.
  - **Spanish 07:** the iPhone and the Mac keep the first take (engine at `aff2805`), which has no slip. The Mac's take at `223f7f8` said "una sesión de planeación el viernes", though the plan's planeación is on Thursday, so it was put back. The iPad's was retaken at `40dffc1`, after core fixed the timeout that stopped it at `223f7f8`; every point matches.
  - **2026-12-09, with the summary code final (`696133b`; the app at `bcc1212`):** the English summary was retaken on every device (six points on the iPhone and the Mac, five on the iPad), and the Spanish one on the iPad (five points). Every point of each matches the plan. The iPhone's and the Mac's Spanish takes came out the same as the shots already here, pixel for pixel.
  - **French 07 was retaken on every device on 2026-12-10, from a reworded sample.** With the final engine the French summary had put the autumn planning on Friday morning (the plan has it on Thursday at 10 h), the same way in every take. Core measured it: Apple's model misreads a French schedule under two day headings. One row of the French sample plan was reworded, Friday's "9 h Embauches de l'an prochain" (it was "9 h Plan d'embauche de l'an prochain"), and the summary is right: five points on the iPad, four on the iPhone and the Mac, every one matching the plan. The other French shots were made from the plan before that row changed; none of them shows its second page.
  - On the Mac, 08–10 were retaken once more after the sheets' footers were set at the leading edge, with Key Details' footer reworded to name no gesture (QA 2). They are forced to light appearance (`-NSRequiresAquaSystemAppearance YES`), since this Mac had switched to dark.
  - Ask (08) on every device and the Mac's Key Details (09) were retaken after `5cf6335`, which added "It can make mistakes, so check the page" to their footers. The answers and values are the same as before.
  - **Key Details (09) was retaken on every device on 2026-12-09,** with the app at `bcc1212` (Key Details at `78ca927`). A total is now shown with the currency sign printed beside it, and the outline takes the sign in: "$12.56", "12,56 $", "$136.88". The other values are as before.
- **10 (Translate)** can only be shown on a device, or on the Mac with the languages downloaded; a simulator says "This device can't translate between these languages." Mac 10 has English (the French note into English) and French (the English note into French), each read against its source and correct. Spanish waits for the Spanish language to download. The French note says "au bord du lac": with "au quai", Apple's translation said "at the dory". The English shot was taken from a library holding only that note, since the screenshot libraries still had the old wording.
- **The Mac set** is 01–09 in all three languages.
  - 03, 04 and 06–09 show the page without Document Tools beside it (`-PaperTackDebugHideTools`), so the AI sheets and the page have the room.
  - Mac 05 shows Document Tools. It came after a fix: the Mac panel broke long tool names in the middle of a word ("Commentai/res", "Attachment/s"). It now lays out four tiles across, or three with narrower padding, from the widest word among the tools' names, so today it shows three across in all three languages.
  - Mac 06 (Reading View) came after its text-size control was fixed: it was squeezed to one "A" in the sheet's bottom bar.
  - 07–09 are the Mac's own Apple Intelligence (switched on 2026-12-07), real output. The summaries match the iPhone's word for word, including the slips above.
  - Key Details on the Mac shows its sheet of values rather than the outline on the receipt.
## How they were made
- **Content:** synthetic only. Three throwaway libraries are seeded from `Samples/` by `scripts/appstore-screenshots-seed.sh`, with names in each language ("Welcome Letter" / "Lettre de bienvenue" / "Carta de bienvenida", and so on). `AppStoreScreenshotsUITests` then adds:
  - a notebook of synthetic handwriting (`SyntheticHandwriting`);
  - synthetic markup on the letter;
  - made-up PDFs for screens 07–11: a café receipt, a team offsite plan, a host's welcome note and board minutes. The names and businesses in them are invented.
- **No ads:** a development build with no ad units, so there is no ad and no Free/Pro gate.
- **Look:** light mode. The status bar is overridden to 9:41 with full Wi-Fi, signal and battery (`xcrun simctl status_bar`). On the iPad it reads "9:41 AM Thu Jan 13" (`simctl` takes an ISO time with milliseconds, `2026-01-13T09:41:00.000-06:00`), morning to match Home's greeting, which follows the clock.
- **Regenerate the iPhone and iPad shots:** run `scripts/appstore-screenshots-seed.sh`, which writes `/tmp/pt-appstore-lib-{en,fr,es}`. Set the status bar, then run:
  ```
  TEST_RUNNER_PAPERTACK_SHOTS_OUT=<dir> TEST_RUNNER_PAPERTACK_SHOTS_LIBRARY=/tmp/pt-appstore-lib- \
  scripts/ui-test-one.sh --device <udid> AppStoreScreenshotsUITests
  ```
  - `TEST_RUNNER_PAPERTACK_SHOTS_SCREENS` (for example `07-summary,08-ask`) and `TEST_RUNNER_PAPERTACK_SHOTS_LANGUAGES` make only some of them.
  - The AI screens (07–10) and Find & Redact (11) open through DEBUG launch arguments (`-PaperTackDebugShowAI`), with no taps. On an iPad, so do All Documents (`-PaperTackDebugShowAllDocuments`) and Reading View (`-PaperTackDebugShowReadingView`).
  - On the iOS 26.5 iPad, whose taps land about 46 points right, add `TEST_RUNNER_PAPERTACK_SHOTS_TAP_DX=-46`.
  - Each AI screen writes its words beside its PNG (`<name>.txt`): the model used, the text shown, and the pages cited.
  - `TEST_RUNNER_PAPERTACK_SHOTS_AI=fake` only checks the steps on the test model. Its words are canned and never for the App Store.
  - Check that Apple's model answers a plain request before taking 07–09.
- **Regenerate the Mac shots:**
  1. Run the iPhone shots first, so the libraries hold the notebook, the markup and the AI documents.
  2. Launch the debug Mac app with `-PaperTackLibraryPath <library> -PaperTackDebugSkipWelcome YES -AppleLanguages "(<lang>)" -AppleLocale <locale> -ApplePersistenceIgnoreState YES "-NSWindow Frame library-AppWindow-1" "240 75 1440 900 0 0 1920 1050 "`, plus one of:
     - `-PaperTackDebugShowAllDocuments YES -libraryLayout grid` (02);
     - `-PaperTackDebugOpenItem <name> -PaperTackDebugHideTools YES` (03, 04);
     - the same with `-PaperTackDebugShowAI summary|ask|keyDetails` and `-PaperTackDebugAIQuestion <words>` (07–09). Wait for the model before capturing.
  3. Capture with `screencapture -x -o -l <window id>`.
  4. Fill the corners with white.
- The PNGs here were re-saved losslessly with Pillow's optimiser.

## Languages and App Store Connect

| Folder | Localization | Shown in |
|---|---|---|
| `en` | English (U.S.), the primary language | US, and Canada's English (no English (Canada) needed: it falls back to the primary) |
| `fr` | French (Canada) | Canada |
| `es` | Spanish (Mexico) | Spanish speakers in the US |

The app's French and Spanish are not regional. For the screenshots the region was Canada for French and Mexico for Spanish, so dates follow those formats. **For the owner:** confirm French (Canada) and Spanish (Mexico), or add French (France) and Spanish (Spain) if other storefronts follow.

## Files

| File | Pixels | Size |
|---|---|---|
| `ipad-13/en/01-home.png` | 2064 × 2752 | 209 KB |
| `ipad-13/en/02-library.png` | 2064 × 2752 | 602 KB |
| `ipad-13/en/03-markup.png` | 2064 × 2752 | 397 KB |
| `ipad-13/en/04-notebook.png` | 2064 × 2752 | 436 KB |
| `ipad-13/en/05-document-tools.png` | 2064 × 2752 | 467 KB |
| `ipad-13/en/06-reading.png` | 2064 × 2752 | 98 KB |
| `ipad-13/en/07-summary.png` | 2064 × 2752 | 566 KB |
| `ipad-13/en/08-ask.png` | 2064 × 2752 | 548 KB |
| `ipad-13/en/09-key-details.png` | 2064 × 2752 | 593 KB |
| `ipad-13/en/11-find-redact.png` | 2064 × 2752 | 550 KB |
| `ipad-13/es/01-home.png` | 2064 × 2752 | 229 KB |
| `ipad-13/es/02-library.png` | 2064 × 2752 | 665 KB |
| `ipad-13/es/03-markup.png` | 2064 × 2752 | 414 KB |
| `ipad-13/es/04-notebook.png` | 2064 × 2752 | 465 KB |
| `ipad-13/es/05-document-tools.png` | 2064 × 2752 | 475 KB |
| `ipad-13/es/06-reading.png` | 2064 × 2752 | 100 KB |
| `ipad-13/es/07-summary.png` | 2064 × 2752 | 597 KB |
| `ipad-13/es/08-ask.png` | 2064 × 2752 | 563 KB |
| `ipad-13/es/09-key-details.png` | 2064 × 2752 | 617 KB |
| `ipad-13/es/11-find-redact.png` | 2064 × 2752 | 580 KB |
| `ipad-13/fr/01-home.png` | 2064 × 2752 | 227 KB |
| `ipad-13/fr/02-library.png` | 2064 × 2752 | 654 KB |
| `ipad-13/fr/03-markup.png` | 2064 × 2752 | 406 KB |
| `ipad-13/fr/04-notebook.png` | 2064 × 2752 | 470 KB |
| `ipad-13/fr/05-document-tools.png` | 2064 × 2752 | 474 KB |
| `ipad-13/fr/06-reading.png` | 2064 × 2752 | 97 KB |
| `ipad-13/fr/07-summary.png` | 2064 × 2752 | 606 KB |
| `ipad-13/fr/08-ask.png` | 2064 × 2752 | 563 KB |
| `ipad-13/fr/09-key-details.png` | 2064 × 2752 | 605 KB |
| `ipad-13/fr/11-find-redact.png` | 2064 × 2752 | 582 KB |
| `iphone-6.9/en/01-home.png` | 1320 × 2868 | 208 KB |
| `iphone-6.9/en/02-library.png` | 1320 × 2868 | 543 KB |
| `iphone-6.9/en/03-markup.png` | 1320 × 2868 | 383 KB |
| `iphone-6.9/en/04-notebook.png` | 1320 × 2868 | 432 KB |
| `iphone-6.9/en/05-document-tools.png` | 1320 × 2868 | 362 KB |
| `iphone-6.9/en/06-reading.png` | 1320 × 2868 | 123 KB |
| `iphone-6.9/en/07-summary.png` | 1320 × 2868 | 194 KB |
| `iphone-6.9/en/08-ask.png` | 1320 × 2868 | 130 KB |
| `iphone-6.9/en/09-key-details.png` | 1320 × 2868 | 544 KB |
| `iphone-6.9/en/11-find-redact.png` | 1320 × 2868 | 164 KB |
| `iphone-6.9/es/01-home.png` | 1320 × 2868 | 215 KB |
| `iphone-6.9/es/02-library.png` | 1320 × 2868 | 560 KB |
| `iphone-6.9/es/03-markup.png` | 1320 × 2868 | 387 KB |
| `iphone-6.9/es/04-notebook.png` | 1320 × 2868 | 449 KB |
| `iphone-6.9/es/05-document-tools.png` | 1320 × 2868 | 368 KB |
| `iphone-6.9/es/06-reading.png` | 1320 × 2868 | 124 KB |
| `iphone-6.9/es/07-summary.png` | 1320 × 2868 | 199 KB |
| `iphone-6.9/es/08-ask.png` | 1320 × 2868 | 131 KB |
| `iphone-6.9/es/09-key-details.png` | 1320 × 2868 | 571 KB |
| `iphone-6.9/es/11-find-redact.png` | 1320 × 2868 | 181 KB |
| `iphone-6.9/fr/01-home.png` | 1320 × 2868 | 212 KB |
| `iphone-6.9/fr/02-library.png` | 1320 × 2868 | 545 KB |
| `iphone-6.9/fr/03-markup.png` | 1320 × 2868 | 382 KB |
| `iphone-6.9/fr/04-notebook.png` | 1320 × 2868 | 455 KB |
| `iphone-6.9/fr/05-document-tools.png` | 1320 × 2868 | 369 KB |
| `iphone-6.9/fr/06-reading.png` | 1320 × 2868 | 122 KB |
| `iphone-6.9/fr/07-summary.png` | 1320 × 2868 | 220 KB |
| `iphone-6.9/fr/08-ask.png` | 1320 × 2868 | 123 KB |
| `iphone-6.9/fr/09-key-details.png` | 1320 × 2868 | 550 KB |
| `iphone-6.9/fr/11-find-redact.png` | 1320 × 2868 | 183 KB |
| `mac/en/01-home.png` | 1440 × 900 | 73 KB |
| `mac/en/02-library.png` | 1440 × 900 | 214 KB |
| `mac/en/03-markup.png` | 1440 × 900 | 126 KB |
| `mac/en/04-notebook.png` | 1440 × 900 | 130 KB |
| `mac/en/05-document-tools.png` | 1440 × 900 | 174 KB |
| `mac/en/06-reading.png` | 1440 × 900 | 88 KB |
| `mac/en/07-summary.png` | 1440 × 900 | 123 KB |
| `mac/en/08-ask.png` | 1440 × 900 | 100 KB |
| `mac/en/09-key-details.png` | 1440 × 900 | 108 KB |
| `mac/en/10-translate.png` | 1440 × 900 | 120 KB |
| `mac/es/01-home.png` | 1440 × 900 | 80 KB |
| `mac/es/02-library.png` | 1440 × 900 | 232 KB |
| `mac/es/03-markup.png` | 1440 × 900 | 134 KB |
| `mac/es/04-notebook.png` | 1440 × 900 | 139 KB |
| `mac/es/05-document-tools.png` | 1440 × 900 | 183 KB |
| `mac/es/06-reading.png` | 1440 × 900 | 94 KB |
| `mac/es/07-summary.png` | 1440 × 900 | 134 KB |
| `mac/es/08-ask.png` | 1440 × 900 | 110 KB |
| `mac/es/09-key-details.png` | 1440 × 900 | 116 KB |
| `mac/fr/01-home.png` | 1440 × 900 | 78 KB |
| `mac/fr/02-library.png` | 1440 × 900 | 222 KB |
| `mac/fr/03-markup.png` | 1440 × 900 | 131 KB |
| `mac/fr/04-notebook.png` | 1440 × 900 | 140 KB |
| `mac/fr/05-document-tools.png` | 1440 × 900 | 181 KB |
| `mac/fr/06-reading.png` | 1440 × 900 | 92 KB |
| `mac/fr/07-summary.png` | 1440 × 900 | 140 KB |
| `mac/fr/08-ask.png` | 1440 × 900 | 106 KB |
| `mac/fr/09-key-details.png` | 1440 × 900 | 115 KB |
| `mac/fr/10-translate.png` | 1440 × 900 | 130 KB |

## Listing pictures (`listing/`, 2026-12-11)

Owner, 2026-12-11: listing pictures for iOS, iPadOS and macOS. `scripts/make-listing-pictures.py` composes them from the plain screenshots above: a caption, a note where the screen needs PaperTack Pro or Apple Intelligence, and the screenshot itself. Nothing inside a screenshot is redrawn.

- `listing/iphone-6.9/` 1320 × 2868 (the whole screen in a plain outline), `listing/ipad-13/` 2064 × 2752 and `listing/mac/` 2880 × 1800 (the screen runs off the bottom edge, which also leaves out the iPad's resize handle and the Mac sidebar's sync row). 89 files: 10 per language for the iPhone and the iPad, 9 for the Mac plus Translate in English and French.
- The Mac pictures enlarge the 1440 × 900 captures by 1.64, so they are slightly soft.
- The French and Spanish captions have had no native speaker's read.
- Upload order, the store text and the App Store Connect steps: `docs/APP_STORE_LISTING.md`.
- Regenerate: `python3 scripts/make-listing-pictures.py` (needs Pillow).
