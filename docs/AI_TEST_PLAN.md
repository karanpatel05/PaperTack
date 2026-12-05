# AI test plan: on-device AI in version 1

Owner, 2026-12-04: version 1 ships with Apple's on-device Foundation Models:
- summarise, and Ask with page citations;
- smart names after a scan;
- key details from receipts, invoices and cards, with every value verified against the source text;
- names, places and organisations in Find & Redact;
- Translate a page.

The core engineer builds the engine, with a fake model for tests and an evaluation harness for the real one. The feature engineer builds the screens. QA checks each slice against this plan as it lands, and records a QA row in the slice's `docs/TEST_MATRIX.md` entry.

## What runs where

- **The fake model (deterministic):**
  - unit tests on the Mac (`./scripts/test.sh`) and in the iOS `PaperTack-Canvas` bundle;
  - UI tests on QA's iPad (`6528AE8B`, iOS 27.0) and the shared iPhone (`63992C10`, iOS 26.5).
  - The UI tests use one debug launch option from the engine (DEBUG only; PM, 2026-12-04): `-PaperTackDebugAI fake|available|notEligible|aiOff|notReady`. `fake` runs the test model behind the real UI; the others force each availability state.
- **The real model:**
  - the evaluation harness on the Mac;
  - spot checks on the simulators, which run Apple's model through the host Mac.
  - **Blocked until the owner turns on Apple Intelligence on this Mac** (today `appleIntelligenceNotEnabled`). Until then no real output is judged: tests against the fake prove the plumbing, not the answers.
- **Fixtures:** synthetic only (`Tests/Support/SyntheticDocuments.swift`): receipts, invoices, business cards and letters in English, French and Spanish, each with known ground truth. No real documents.
- **Not covered here:** physical devices and Neural Engine speed. Device script steps go in `docs/DEVICE_TEST_SCRIPTS.md`.

## 1. Availability

Three engines, with different availability. The Foundation Models features (summarise, Ask, smart names, key details) need iOS or macOS 26 and Apple Intelligence; they are what the gate rows below cover. Names, places and organisations in Find & Redact use `NLTagger`, which works on every OS the app supports (iOS 17, macOS 14). Translate Page runs fully on the device (owner, 2026-12-04): Apple's programmatic Translation API (`TranslationSession`) behind PaperTack's own screen, on iOS 18+ and macOS 15+ only. It needs its languages downloaded, not Apple Intelligence, and never uses Apple's system translation sheet, which can send text to Apple.

| Case | How | Expected |
|---|---|---|
| Below iOS 26 / macOS 26 (Foundation Models features) | The app targets iOS 17 and macOS 14. No simulator runtime below 26 is installed (26.5, 27.0, 27.1), and this Mac runs macOS 26. So: a unit test of the gate with an injected availability, and a build check that every FoundationModels use sits behind `#available`. Enough for version 1 (PM, 2026-12-04): no older runtime is downloaded. Recorded as "covered by unit test and build check; not seen on an older OS". | No AI entry point is shown; nothing else changes. |
| Device not eligible; Apple Intelligence off; model not ready | `-PaperTackDebugAI notEligible`, `aiOff` and `notReady`, on the iPad and the iPhone, in en, fr and es | The Foundation Models entry points are hidden, or disabled with the system's reason. No crash, no empty sheet. "Not ready" says it is preparing, and the feature appears once ready. Find & Redact's entities and Translate are unaffected. |
| Below iOS 18 / macOS 15 (Translate) | As for OS 26: no runtime below 18 is installed and this Mac runs macOS 26. A unit test of the gate, and a build check that the Translation API sits behind `#available(iOS 18, macOS 15, *)`. Recorded as "covered by unit test and build check; not seen on an older OS". | No Translate Page menu item. |
| No system sheet (Translate) | A build check: `translationPresentation` appears nowhere in `Sources`. A UI test on the iPad and the iPhone: Translate Page opens PaperTack's own screen. | Never Apple's sheet, on any screen. |
| Translate's language-download state | A pair already installed, a pair that needs a download, and a pair the API does not support (`LanguageAvailability`), on the iPad and the iPhone | The screen says which: ready, a download needed (with its progress once asked for), or not available. Translation starts only once the languages are installed. An empty or untranslated page is never shown as done. |
| Apple Intelligence turned off while the app runs | By hand on the Mac, once the owner has turned it on | The features go away at the latest by the next screen, with no relaunch. The exact behaviour is to agree. |
| Pro gating | Free and Pro (`-PaperTackDebugProProducts`) | **Pro** (PM's call, told to the owner, 2026-12-04): Summarise, Ask this document, and Key details with Add to Contacts and Calendar. Names, places and organisations in Find & Redact come with Redact, which is Pro already. **Free:** smart names after a scan or import, and Translate a page. Each Pro feature goes through `SubscriptionStore.allows(_:)` with a `ProFeature`: Free sees the paywall naming it, Pro sees the feature. Each Free feature works without Pro and shows no paywall. |
| Read Only | A document left read only | AI that changes the document (a smart name renames it, Translate adds a page, Redact applies) is refused, as Rename is today. Reading AI stays: summarise, Ask, key details shown. |
| Privacy | Network off, and the requests watched | No network request during any AI feature, Translate included once its languages are downloaded. No new collected data in `PrivacyInfo.xcprivacy`. |

## 2. No fabrication

- **Key details:** every value shown must be in the document's text (its PDF text or recognised text).
  - Fake model: it returns a value that is not in the text, such as a made-up total, a date that isn't there or a wrong card number. That value is not shown.
  - Real model: synthetic receipts, invoices and cards with ground truth. Precision must be 100%, since verification makes it so; recall is measured and reported.
- **Ask:**
  - A question whose answer is not in the document, in each language: the answer says it isn't there, and has no citation.
  - Fake model: a claim that cites nothing is not shown as an answer, if the design says so.
  - Real model: a set of answerable and unanswerable questions; count the unanswerable ones it answers anyway.
- **Citations:**
  - Each citation opens its page, and that page contains the supporting text, matched against the source lines.
  - A summary of a recording's transcript cites times: each time opens the player at that point, where the transcript has the words.
  - Citations still point right after pages are cropped, rotated or reordered, and in a document with added notebook pages. They follow page IDs, not positions.
- **Summaries:** no name, number or date that is not in the source. Eval: each one in the summary is looked up in the text.
- **Find & Redact entities:**
  - Each suggestion is a span of the page's own text, with its box over the word.
  - Nothing is redacted until the user confirms, and Undo works.
  - Originals are never modified (the existing Redact rules).
- **Smart names:** drawn from the scan's own text. Never applied without the user, or with Undo, as the design says. Read Only is respected.
- **Translate:**
  - Numbers, names, URLs and dates stay as they are, and nothing is added.
  - The original page is kept.

## 3. Languages

- Every feature on documents in English, French and Spanish, and on one document with a page in each.
- The UI in en, fr and es: at iPhone width (compact) and on the iPad, and at Accessibility XXXL. Every string goes through `L10n`, and `LocalizationTests` passes.
- Translate's own screen in en, fr and es: its labels, the language names and the download states, at iPhone width, on the iPad and at XXXL.
- The answer's language follows the design: the document's or the UI's. Translate works between the three languages. A language Apple's model does not support gets a clear message; it is forced with the fake.

## 4. Performance

- A 1-page and a 20-page document (text PDF and scan) for each feature:
  - on the Mac, in the evaluation harness, and on the iPad simulator;
  - measured: time to first output, time to finish, peak memory.
  - It extends `PerformanceBenchmarks` (`a43bd13`), which now gives Recognize Text about 2 s a page on the iPad simulator.
- **Nothing blocks the main thread:**
  - Model calls run off the main actor.
  - A UI test scrolls and taps while output is generating, and every tap answers.
  - On the Mac, Instruments' Hangs shows no stall over 250 ms during generation.
- A 20-page document beyond the model's context is handled (in parts, or as the design says), with no error shown.
- Cancel and closing the sheet stop the work and leave nothing half applied.

## 5. Accessibility

- **VoiceOver:**
  - Every new control has a label and a value, and a hint where needed; the reading order makes sense.
  - A streamed answer is announced once when it is complete, not word by word.
  - Citations are buttons named by page ("Page 3").
- **Accessibility XXXL:** words stay whole and nothing is cut off. Contrast passes, and targets are at least 44 points: the `AccessibilityTargetsUITests` and `ContrastUITests` patterns.
- `performAccessibilityAudit` on each new screen, on the iPad and the iPhone.

## Each slice

QA's batch check for every AI slice:
- its unit and UI tests on the iPad and the iPhone;
- French and Spanish at iPhone width;
- the checks above that apply to it;
- a QA row in its `docs/TEST_MATRIX.md` entry.

Real-model checks are recorded as "not run: Apple Intelligence off" until the owner turns it on. Then they run once on the Mac and once on each simulator.
