# App Store screenshots

Owner, 2026-12-04: "Yes go ahead" (release checklist, App Review preparation). Plain screenshots, with no frames or captions; captions are the owner's call (proposed below).

## What they are
- **iPhone 6.9-inch** (`iphone-6.9/`): iPhone 17 Pro Max simulator, iOS 26.5, 1320 × 2868 px. Apple's required iPhone size; App Store Connect scales it down for smaller iPhones.
- **iPad 13-inch** (`ipad-13/`): iPad Pro 13-inch (M5) simulator, iOS 27.0, 2064 × 2752 px. Apple's required iPad size.
- **Mac:** not made yet (see TEST_MATRIX). The size to use is 2880 × 1800 px (16:10), from a window of 1440 × 900 points on a Retina display.
- **Sizes:** checked against Apple's [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/) on 2026-12-04.

## The six screens, in each language

| File | Screen | Proposed caption (en) |
|---|---|---|
| `01-home.png` | Home: recent documents, folders, quick actions | Your documents, one tap away |
| `02-library.png` | All Documents as a grid, with folders | Every PDF and scan in one library |
| `03-markup.png` | A document highlighted, circled and annotated in ink | Mark up with ink and highlighter |
| `04-notebook.png` | A notebook written by hand | Take notes by hand |
| `05-document-tools.png` | Document Tools beside the document | Pages, PDF tools and export in one panel |
| `06-reading.png` | Reading View: the document's text, set for reading | Read in a clean, adjustable view |

## How they were made
- **Content:** synthetic only. Three throwaway libraries were seeded from `Samples/` by `papertack-seed`, with names in each language ("Welcome Letter" / "Lettre de bienvenue" / "Carta de bienvenida", and so on). `AppStoreScreenshotsUITests` then adds a notebook of synthetic handwriting (`SyntheticHandwriting`) and synthetic markup on the letter.
- **No ads:** a development build with no ad units, so there is no ad and no Free/Pro gate.
- **Look:** light mode. The status bar is overridden to 9:41 with full Wi-Fi, signal and battery (`xcrun simctl status_bar`). On the iPad it reads "9:41 PM, Tue Jan 13", evening to match Home's greeting, which follows the clock.
- **Regenerate:** seed the libraries `/tmp/pt-appstore-lib-{en,fr,es}`, set the status bar, then run:
  ```
  TEST_RUNNER_PAPERTACK_SHOTS_OUT=<dir> TEST_RUNNER_PAPERTACK_SHOTS_LIBRARY=/tmp/pt-appstore-lib- \
  scripts/ui-test-one.sh --device <udid> AppStoreScreenshotsUITests
  ```
  The PNGs here were re-saved losslessly with Pillow's optimiser.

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
| `ipad-13/en/01-home.png` | 2064 × 2752 | 195 KB |
| `ipad-13/en/02-library.png` | 2064 × 2752 | 382 KB |
| `ipad-13/en/03-markup.png` | 2064 × 2752 | 396 KB |
| `ipad-13/en/04-notebook.png` | 2064 × 2752 | 436 KB |
| `ipad-13/en/05-document-tools.png` | 2064 × 2752 | 445 KB |
| `ipad-13/en/06-reading.png` | 2064 × 2752 | 97 KB |
| `ipad-13/es/01-home.png` | 2064 × 2752 | 217 KB |
| `ipad-13/es/02-library.png` | 2064 × 2752 | 425 KB |
| `ipad-13/es/03-markup.png` | 2064 × 2752 | 413 KB |
| `ipad-13/es/04-notebook.png` | 2064 × 2752 | 464 KB |
| `ipad-13/es/05-document-tools.png` | 2064 × 2752 | 464 KB |
| `ipad-13/es/06-reading.png` | 2064 × 2752 | 99 KB |
| `ipad-13/fr/01-home.png` | 2064 × 2752 | 212 KB |
| `ipad-13/fr/02-library.png` | 2064 × 2752 | 419 KB |
| `ipad-13/fr/03-markup.png` | 2064 × 2752 | 406 KB |
| `ipad-13/fr/04-notebook.png` | 2064 × 2752 | 470 KB |
| `ipad-13/fr/05-document-tools.png` | 2064 × 2752 | 460 KB |
| `ipad-13/fr/06-reading.png` | 2064 × 2752 | 110 KB |
| `iphone-6.9/en/01-home.png` | 1320 × 2868 | 196 KB |
| `iphone-6.9/en/02-library.png` | 1320 × 2868 | 459 KB |
| `iphone-6.9/en/03-markup.png` | 1320 × 2868 | 383 KB |
| `iphone-6.9/en/04-notebook.png` | 1320 × 2868 | 432 KB |
| `iphone-6.9/en/05-document-tools.png` | 1320 × 2868 | 362 KB |
| `iphone-6.9/en/06-reading.png` | 1320 × 2868 | 123 KB |
| `iphone-6.9/es/01-home.png` | 1320 × 2868 | 204 KB |
| `iphone-6.9/es/02-library.png` | 1320 × 2868 | 469 KB |
| `iphone-6.9/es/03-markup.png` | 1320 × 2868 | 387 KB |
| `iphone-6.9/es/04-notebook.png` | 1320 × 2868 | 449 KB |
| `iphone-6.9/es/05-document-tools.png` | 1320 × 2868 | 368 KB |
| `iphone-6.9/es/06-reading.png` | 1320 × 2868 | 124 KB |
| `iphone-6.9/fr/01-home.png` | 1320 × 2868 | 194 KB |
| `iphone-6.9/fr/02-library.png` | 1320 × 2868 | 460 KB |
| `iphone-6.9/fr/03-markup.png` | 1320 × 2868 | 382 KB |
| `iphone-6.9/fr/04-notebook.png` | 1320 × 2868 | 455 KB |
| `iphone-6.9/fr/05-document-tools.png` | 1320 × 2868 | 369 KB |
| `iphone-6.9/fr/06-reading.png` | 1320 × 2868 | 122 KB |