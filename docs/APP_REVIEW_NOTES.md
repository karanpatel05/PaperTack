# App Review notes (draft)

**Status:** draft, 2026-12-04. Written from the code at `41af0ea` for the release checklist's "App Review preparation" items; nothing here has been sent to Apple. **Owner:** everything marked `[OWNER: …]` is yours to fill in or decide before submitting. Section 1 is the text for App Store Connect; sections 2–5 back it up and answer the questions a reviewer is likely to ask.

**Where it goes.** App Store Connect → the app → the version → **App Review Information**:
- **Sign-in required:** No. PaperTack has no accounts.
- **Contact:** `[OWNER: name, phone, email for App Review]`.
- **Notes:** the text in section 1, which is under App Store Connect's 4,000-character limit.
- **Attachment:** `[OWNER: optional; see §3, "Something to try it on"]`.

There is one app record per platform, iOS (iPhone and iPad) and macOS (see `docs/APP_PRIVACY_ANSWERS.md`). Section 1 is written for both; drop the lines marked "iPhone and iPad only" from the Mac's notes.

---

## Mac notes, 2026-12-16

Apple's automated review of the Mac build flagged `com.apple.security.network.server`. It said the app "does not appear to have matching functionality", and asked for a reply on how the app uses it, with the same information in App Review Information. The owner has two texts from the PM for this, recorded here exactly as the owner has them: the reply to App Review, and the macOS version's Notes. QA 3 checked both against build 5's code.

**The reply to App Review** (in App Store Connect, the reply to that message; 1,326 characters). QA's correction is in it: the code is new each time the window opens, not one-time. The PM's later fix is in it too: "It accepts connections only from the local network and answers only requests addressed to this Mac. It lists, accepts or sends files only after the six-digit code shown on the Mac is entered." **If the owner replied before that fix, Apple may have had the earlier wording:** "…addressed to this Mac, and only after the correct code is entered."

```text
PaperTack for Mac needs com.apple.security.network.server for its Wi-Fi Transfer feature, which listens for incoming connections on the local network.

When the user opens Wi-Fi Transfer (Home > Import File > Wi-Fi Transfer…), PaperTack starts a small local web server using Apple's Network framework and shows its local address and a six-digit code (also as a QR code), new each time the window opens. From a web browser on another device on the same Wi-Fi network, the user enters that code to add files to PaperTack's Inbox or download documents from their library.

The server runs only while the Wi-Fi Transfer window is open and stops when it closes or when the app is locked. It accepts connections only from the local network and answers only requests addressed to this Mac. It lists, accepts or sends files only after the six-digit code shown on the Mac is entered. The window tells the user that transfers are not encrypted, so to use a network they trust. Nothing is sent to any other server.

To try it: on the Mac, choose Home > Import File > Wi-Fi Transfer…, then on a phone or computer on the same Wi-Fi network, open the address shown in a web browser and enter the code.

The app's other outgoing connections (the built-in web browser and Home > Import File > Web Page…) use com.apple.security.network.client.
```

**The macOS version's Notes** (App Store Connect → the app → macOS → version 1.0 → App Review Information → Notes). The PM composed it from the 2.1 reply below and QA's Wi-Fi Transfer facts. QA 3 cleared it at 10:40 after one fix: PencilKit is gone from item 4, because the Mac draws ink with `MacInkCanvas`. Item 1 was then rewritten for the recording the owner made: the Mac is on macOS 26.6.2, and the owner's Apple ID already subscribes in TestFlight, so the Mac video shows Pro in use and the purchase is in the iPhone recording. The 80-second Mac recording is the owner's and stays out of the repo. The text is 3,917 characters, or 3,949 if each line break counts as two. The iOS version keeps the 2.1 reply below.

```text
1. Screen recording
Attached: a Mac on macOS 26.6.2, build 1.0.0 (5), from launch through the main flow and Pro features in use. This Apple ID already subscribes in TestFlight, so the purchase flow is in the iPhone recording.

2. Purpose and audience
PaperTack keeps paper and PDFs in one place on iPhone, iPad and Mac. It is for students, households and small businesses with receipts, forms, letters, contracts and lecture notes. They scan or import pages into one library, read and search, mark up, sign, take handwritten notes and export clean PDFs. Everything stays on the device: no account, and documents are never sent to us.

3. Setup and main features
No login or account. The library starts empty; no sample documents ship. On the Mac:
- Home > Import File for a PDF or picture; Home > New Note or Templates (12 ready-made notebooks).
- Mark up: pen, highlighter and eraser in a document's toolbar; Document Tools for signing, forms, pages and recognition.
- Export: the share button (PDF, JPEG, PNG).
- Pro: the Pro card at the bottom of Home, Profile > Upgrade to Pro, or any Pro feature. Review purchases use Apple's sandbox.

4. External services
- Apple StoreKit: In-App Purchase.
- Apple iCloud (CloudKit, the user's private database): optional sync, part of Pro, off until turned on.
- Google Mobile Ads and UMP: in the iPhone and iPad app only; the Mac app has no ad SDK.
- Apple frameworks on the device: Vision, PDFKit, Speech, Translation, NaturalLanguage, and Foundation Models (Apple Intelligence) for the AI features. No cloud AI.
- No server of our own, no login, no analytics, no other third-party SDK.

5. Regional differences
Available in every App Store country or region except the EU/EEA, the UK and Switzerland. Features are the same everywhere, except: the AI features (Summarize, Ask, Key Details, smart names) need Apple Intelligence (macOS 26 or later, turned on, a supported language and region); Translate Page needs macOS 15. Prices are Apple's equivalent of US $0.99 a month and $7.99 a year.

6. Regulated industry and third-party material
Not a regulated industry. No protected third-party material: the font is Plus Jakarta Sans (SIL Open Font License 1.1); templates and stickers are our own; icons are SF Symbols.

7. In-App Purchase
PaperTack Pro: one auto-renewable subscription, monthly (US $0.99) or yearly (US $7.99), each with a 3-day free trial for new subscribers, shared across iPhone, iPad and Mac. Restore Purchases and Manage Subscription are in Profile.
Pro: more than three notebooks; iCloud sync; text recognition and search; searchable PDF, text and Word export; PDF passwords and copy/print limits; merge, split, extract; shapes, stamps, own stickers, measuring, text markup, editing PDF text and pictures; signing; saving filled forms; Compress; Redact; exports with no watermark or custom watermark text; Extract Details; and, with Apple Intelligence, Key Details, Summarize and Ask.
Free: scan (iPhone and iPad), import, library, reading, pen, highlighter, eraser, three notebooks, templates, smart names, Translate Page, Wi-Fi Transfer, browser, recordings, backups. Free exports carry a small PaperTack mark and a chosen watermark; backups carry none. Nothing is deleted when a subscription ends.

8. Network server entitlement (Mac)
com.apple.security.network.server is used only by Wi-Fi Transfer (Home > Import File > Wi-Fi Transfer…). While its window is open, PaperTack runs a small local web server (Apple's Network framework) and shows its address and a six-digit code, new each time the window opens. From a browser on another device on the same Wi-Fi network, the user enters the code to add files to the Inbox or download documents. It accepts only local-network connections addressed to this Mac, stops when the window closes or the app locks, and sends nothing elsewhere. Outgoing connections (the browser, Web Page…) use network.client.
```

**Item 8 and the reply, checked against the code** (`TransferServer`, `TransferSheet`, `TransferAccess`, `PhotosImport`, the Mac entitlements):
- **When it runs:** one `NWListener`, the app's only listener, starts when the Wi-Fi Transfer sheet appears. `stop()` runs when the sheet closes and when the optional `AppLock` locks. On the Mac it keeps running while PaperTack is in the background.
- **Who it answers:** only this Mac and private or link-local addresses (403 otherwise), never over cellular. `Host` must name this Mac (421 otherwise).
- **The code:** six digits, also shown as a QR code, new each time the sheet opens, and valid for the session. The sign-in page loads without it. The library list, uploads and downloads need it (401 otherwise). Five wrong codes from one address lock that address out for 30 s, and 20 wrong codes replace the code.
- **Where files go:** uploads go to the "Inbox" folder (`receivingFolder(named: L10n.receivedInbox)`).
- **The way in:** on the Mac, Home's Import File card offers Files…, Photos…, Web Page… and Wi-Fi Transfer…, and the sidebar has a Wi-Fi Transfer row.
- **Plain HTTP:** the sheet says so ("transfers are not encrypted") and tells the user to use a network they trust (`wifi.notice.mac`).
- **Outgoing:** both Mac entitlement files carry `network.client` as well as `network.server`. The Web Browser and Web Page… use it.
- **One subscription across platforms:** Pro is shared across iPhone, iPad and Mac because it is one app record with one bundle ID, a universal purchase (APP_STORE_LISTING, APPLE_SETUP).

## Reply to App Review, 2.1, 2026-12-16

App Review answered build 5 with "Guideline 2.1 - Information Needed - New App Submission". Apple asked for seven things:
1. a screen recording on a physical device, on the latest OS, from launch, showing the main flow and the paid features;
2. the app's purpose and audience;
3. setup and how to reach the main features, including any login or sample files;
4. the external services the app relies on;
5. regional differences;
6. regulated industry or protected third-party material;
7. what In-App Purchase sells.

Apple wants the answer as a reply in App Store Connect, and the same text in App Review Information → Notes. The text below is written from the code at `fa6c6c7` and from this file, PRODUCT_SPEC, PRO_SUBSCRIPTIONS, APP_PRIVACY_ANSWERS and THIRD_PARTY_NOTICES. It is 3,986 characters long, so it fits the Notes field's 4,000 (its counter shows the limit). Paste it in place of the older notes in section 1, which it covers.

**Before you paste, check three things:**
- **Item 1:** record on a device updated to the latest iOS. If you also attach a Mac recording, add "and a Mac on the latest macOS" to item 1.
- **Item 5:** if China mainland was left out of availability for want of an ICP filing (`docs/APPLE_SETUP.md` §7, item 4), add "and China mainland" to its first line.
- **Sample files:** none ship. If you attach the synthetic samples from section 3 as a ZIP, add "Sample files: attached." to item 3.

**The reply** (paste into the reply to App Review, and into Notes):

```text
1. Screen recording
Attached: a physical iPhone on the latest iOS, build 1.0.0 (5), from launch through the main flow, a sandbox purchase of Pro, and Pro features.

2. Purpose and audience
PaperTack keeps paper and PDFs in one place on iPhone, iPad and Mac. It is for students, households and small businesses with receipts, forms, letters, contracts and lecture notes. Instead of pages scattered across apps, they scan or import them into one library, read and search, mark up, sign, take handwritten notes and export clean PDFs. Everything stays on the device: no account, and documents are never sent to us.

3. Setup and main features
No login or account. First launch shows a few welcome screens (on iPad, one about Apple Pencil) and one optional question that only reorders Home. The library starts empty; no sample documents ship. To try it:
- Scan: the Scan tab (iPhone) or Home > Scan (iPad). Home > Import File for a PDF or picture.
- Notebooks: Home > New Note, or Home > Templates (12 ready-made notebooks).
- Mark up: pen, highlighter and eraser in a document's toolbar; Document Tools (top-right) for signing, forms, pages, recognition.
- Export: the share button (PDF, JPEG, PNG).
- Pro: Profile (person button on Home) > Upgrade to Pro, or tap any Pro feature. Review purchases use Apple's sandbox.
- Mac: the same, with Import instead of the camera, and the Pro card at the bottom of Home.

4. External services
- Apple StoreKit: In-App Purchase.
- Apple iCloud (CloudKit, the user's private database): optional sync, part of Pro, off until turned on.
- Google Mobile Ads SDK and User Messaging Platform: ads in the free iPhone and iPad app only. No ad SDK on the Mac; no ads with Pro.
- Apple frameworks on the device: VisionKit, Vision, PDFKit, PencilKit, Speech, Translation, NaturalLanguage, and Foundation Models (Apple Intelligence) for the AI features. No cloud AI.
- No server of our own, no login, no analytics of our own, no other third-party SDK. The web browser opens pages the user chooses; Wi-Fi Transfer stays on the local network.

5. Regional differences
Available in every App Store country or region except the EU/EEA, the UK and Switzerland. Features and content are the same everywhere, except:
- The AI features (Summarize, Ask, Key Details, smart names) appear only with Apple Intelligence: an eligible device on iOS, iPadOS or macOS 26 or later, with it turned on, in a supported language and region. Translate Page needs iOS 18 or macOS 15.
- Ads appear only where Pro is on sale; Google's consent form only where its rules require it.
- Prices are Apple's equivalent of US $0.99 a month and $7.99 a year.

6. Regulated industry and third-party material
Not a regulated industry; no licence needed. No protected third-party material: the font is Plus Jakarta Sans (SIL Open Font License 1.1); templates and built-in stickers are our own; icons are Apple's SF Symbols.

7. In-App Purchase
PaperTack Pro: one auto-renewable subscription, monthly (US $0.99) or yearly (US $7.99), each with a 3-day free trial for new subscribers, for iPhone, iPad and Mac. Restore Purchases and Manage Subscription are in Profile.
Pro: no ads; more than three notebooks; iCloud sync; text and handwriting recognition and search; searchable PDF, text and Word export; password-protected PDFs and copy/print limits; merge, split, extract; shapes, stamps, own stickers, measuring, text markup and editing PDF text and pictures; signing; saving filled forms; Compress; Redact; exports with no watermark or custom watermark text; Extract Details; and, with Apple Intelligence, Key Details, Summarize and Ask.
Free: scan, import, library, reading, pen, highlighter, eraser, three notebooks, templates, smart names, Translate Page, Wi-Fi Transfer, browser, recordings, backups. Free exports carry a small PaperTack mark and a watermark the user picks (PaperTack, Confidential, Draft or Approved); backups carry none. Nothing is deleted or locked when a subscription ends.
```

**The screen recording: shot list for iPhone** (about 2–3 minutes, build 1.0.0 (5) from TestFlight):
- **Before recording:**
  - Update the iPhone to the latest iOS.
  - Delete PaperTack and install it again from TestFlight, so the first-launch screens show.
  - Turn on Do Not Disturb, and have a printed page ready (no personal details on it).
  - Start the recording from Control Center → Screen Recording, on the Home Screen.
- **Ads:** the free app shows real Google ads in a TestFlight build. Don't tap one: AdMob counts clicks on your own ads as invalid traffic (`docs/DEVICE_TEST_SCRIPTS.md`, Script 6).

1. On the Home Screen, tap PaperTack.
2. **First launch:** the welcome screen → Get started → "PaperTack is also on iPad and Mac" → Continue → the question about what PaperTack is for (pick one, or go on with none). If the Pro offer opens, close it with Continue with Free.
3. **Scan:** the Scan tab → scan the printed page → keep it and save. The scan opens in the library.
4. **Mark up:** open the scan → pen: write a word → highlighter: mark a line.
5. **Notebook:** Home → New Note → write a line. Or Home → Templates → open one.
6. **Free export:** the share button → PDF. Show that the watermark is PaperTack, from a list of free presets, and the note about the small PaperTack mark. Then Save to Files.
7. **Pro:** Profile (the person button on Home) → Upgrade to Pro. Show both plans and "Start 3-day free trial" → tap it → Apple's purchase sheet → confirm. TestFlight purchases are never charged. If your Apple Account has already used the free trial in TestFlight, the button names the plan's price instead; record that as it is.
8. **Pro features working:**
   - Document Tools → Recognize Text on the scan, then Home's search finding a word from it;
   - the share button → Watermark → None → export, with no watermark;
   - if the iPhone has Apple Intelligence, the title menu → Summarize;
   - Settings → iCloud Sync → Sync with iCloud on.
9. **Restore:** Profile → Restore Purchases.
10. **Settings:** scroll through Settings to the end. Stop the recording.

**Shot list for the Mac,** if the macOS submission got the same request (about 2 minutes; record with Screenshot, ⇧⌘5):
1. Delete PaperTack and install it again from TestFlight. Open it from Applications.
2. **First launch:** the welcome screen → Get started → "PaperTack is also on iPhone and iPad" → Continue → the question.
3. **Import:** Home → Import File → a PDF.
4. **Mark up:** open it → highlighter and pen → a few marks.
5. **Free export:** Export → PDF, showing the PaperTack watermark → Save.
6. **Pro:** the PaperTack Pro card at the bottom of Home → the plans → subscribe → sign in when the App Store asks (TestFlight, no charge).
7. **Pro feature:** Document Tools → Recognize Text, or an export with Watermark → None; with Apple Intelligence, Summarize.
8. **Restore and Settings:** Profile → Restore Purchases, then PaperTack → Settings (⌘,), through its tabs.

---

## 1. Notes for the reviewer (paste into "Notes")

**Since 2026-12-16** the reply to App Review above replaces these notes in App Store Connect; they stay here for reference.

```text
PaperTack keeps documents and handwritten notes together: scan or import PDFs, pictures and other files, then read, mark up, sign and export them. Everything is stored on the device; there is no account or sign-in.

FREE AND PRO
Free: scanning, importing, the library, reading, pen/highlighter/eraser, three notebooks, PDF/JPEG/PNG export (with a small "PaperTack" mark), backup.
Pro (auto-renewable, monthly or yearly, 3-day free trial): unlimited notebooks, text recognition and search in scans, searchable PDF/text/Word export, password-protected PDFs, merge/split/extract pages, shapes and text markup, signatures, saving filled PDF forms, Compress, Redact, exports with no watermark or with your own watermark text, and Summarize, Ask and Key Details (on-device AI). Existing work is never locked or removed when a subscription ends.

THE PAYWALL
- Home > Profile (the person button, top right) > Upgrade to Pro, with Restore Purchases and Manage Subscription.
- After the welcome screens on first launch, if the account can take the trial.
- Any Pro feature opens it, naming that feature; Compress and Redact are tagged "Pro" in Document Tools.
- Mac: the Pro card at the bottom of Home.

TRYING PRO FEATURES (in a document; Document Tools is the top-right toolbar button)
- Notebooks: Home > New Note, a fourth time.
- Text recognition: Home > Scan, then Document Tools > Recognize Text; search finds the words.
- Searchable PDF, TXT, Word, password: the share button > PDF (Password), TXT or Word.
- Merge: library > Select > two documents > Merge Documents. Split: Document Tools > Edit Pages > Split.
- Shapes: toolbar > Shapes. Text markup: Document Tools > Annotate > Highlight Text.
- Signature, Fill Form, Compress, Redact: in Document Tools.
- No watermark: share button > Watermark > None, and switch off "PaperTack mark". Your own text: Watermark > Custom.

PERMISSIONS (each asked only at first use)
Camera: scanning and photos in notes. Microphone: Record Audio. Face ID: the optional app lock. Photos (add only): saving pages to Photos. Local network: Wi-Fi Transfer. Tracking (iPhone and iPad only): see ADS.

ADS (iPhone and iPad only; none on the Mac, none for Pro)
Free users see a banner on Home and the lists, and sometimes a full-screen ad after an export (at most every five minutes), never in a document or the scanner. The tracking prompt appears with the first banner, after Google's consent form where required, never at launch. Without tracking, ads are non-personalised. Documents are never used for ads.

ON-DEVICE AI (nothing leaves the device)
All but the last two need Apple Intelligence (iOS/macOS 26, an eligible device, turned on) and don't appear without it: please review on such a device. The AI sheets say it can make mistakes.
- Summarize / Ask This Document (Pro): title menu, or a recording's transcript > Summarize. Points cite a page or time; tap to open it.
- Key Details (Pro): title menu. Values are outlined on the page; a total, tax or due date only where labelled. Add to Calendar/Contacts open the system's editor (Mac: Calendar or Contacts).
- Smart names (free): after an import, a suggested title: Use Name or Not Now.
- Translate Page (free; iOS 18/macOS 15): title menu; our own screen, on the device, languages downloaded by the system.
- Find & Redact > People, Places and Organizations: any device.

THINGS THAT MAY LOOK ODD
- The library starts empty. [OWNER: sample files, see attachment / link]
- Wi-Fi Transfer (Import > Wi-Fi Transfer): a computer on the same network opens the address shown and types the six-digit code, only while that screen is open.
- Web Browser: https pages, privately (no cookies kept, no search engine), to save as PDF.
- Transcription runs on the device; the system may first download its speech model.
- iCloud Sync is off until turned on in Settings, and uses the person's own iCloud. [OWNER: or "is not in this build"]
- Files sent with Open In or AirDrop land in the Inbox folder.
```

---

## 2. Free and Pro, in full

Source: `Sources/PaperTackUI/ProFeature.swift` (the one list; the paywall is built from it) and `docs/PRO_SUBSCRIPTIONS.md` (the boundary the owner approved on 2026-11-13).

**Free:** scan, import, the library and ZIP; crop, rotate and filters; reading (find, select and copy text, links, Go to Page, bookmarks, print, night mode); pen, highlighter and eraser; PDF, JPEG and PNG export with a small PaperTack mark and a watermark (PaperTack, Confidential, Draft or Approved), and kept PDFs and pictures shared with the small mark alone; backup (Export All, automatic backup); three notebooks; smart names after an import and Translate Page (on-device AI, §6).

**Pro** (`ProFeature`):

| Feature | How a reviewer tries it | Checked in |
|---|---|---|
| More than three notebooks | Home → New Note a fourth time | `SubscriptionStore.swift` |
| Text recognition (and the automatic background reading) | Scan a page, then Document Tools → Recognize Text; Home's search then finds its words | `DocumentModel`, `OCRPanel`, `AppEnvironment` |
| Searchable PDF, TXT and Word export | Share button → PDF (with the recognized words), TXT, or Word (Editable Text or Page Images); also Document Tools → Convert to Word | `ExportSheet.proFeature(for:)` |
| Password-protected PDFs (and reader limits) | Share button → PDF → Password, or switch off Allow Printing / Allow Copying | `ExportSheet.proFeature(for:)` |
| Merge, split, extract | Library → Select → choose documents → Merge Documents; Document Tools → Edit Pages → Split; Document Tools → Pages → choose pages → Extract Pages | `LibraryModel`, `DocumentModel`, `DocumentPagesSheet`, `DocumentToolsSheet` |
| Shapes, stamps, measuring and text markup | Toolbar → Shapes; Document Tools → Annotate → Symbol Stamp, or Highlight / Underline / Strikethrough Text | `DocumentModel`, `StampSheet`, `MeasureOverlay`, `TextSelectionOverlay` |
| Signatures (saving and placing) | Document Tools → Signature | `SignatureSheet`, `DocumentModel` |
| Saving a filled PDF form | Open a PDF with form fields → Document Tools → Process → Fill Form → save | `PDFFormSheet`, `FieldFillOverlay` |
| Compress | Document Tools → Process → Compress | `DocumentView` (`proMark(.compress)`), bulk export |
| Redact | Document Tools → Process → Redact, or Find & Redact | `DocumentModel.redact` |
| iCloud sync (owner, 2026-12-12: "icloud sync should be pro feature") | Settings → iCloud Sync → Sync with iCloud: without Pro, the paywall opens | `CloudSyncController` (`setEntitlement`, `EnableError.proRequired`), `CloudSyncSettingsView` (`turnOnRefusal`) |
| Exports with no watermark, and your own watermark text | Share button → Watermark → None or Custom; switch off "PaperTack mark" | `ExportSheet`, `ExportWatermarkSection`, `OutgoingFile`, `CompressSheet`, bulk export |
| Key details (on-device AI; offered only where Apple Intelligence can run, §6) | Open a receipt, invoice or business card that has text → title menu → Key Details | `KeyDetails.swift` (`KeyDetailsModel.isOffered`), `DocumentView` |
| Extract Details (receipts, invoices and business cards; rule-based, on every device) | Open a document → Document Tools → Extract Details | `DocumentView` (`proMark(.keyDetails)`), `DetailsSheet` |

**When Pro ends:** nothing is removed or locked. Recognized text, annotations and documents stay, existing work stays viewable and exportable, and an operation already running finishes. iCloud sync pauses until Pro is back (`docs/PRO_SUBSCRIPTIONS.md`).

**The subscription:**
- monthly and yearly auto-renewable products in one group, each with a free 3-day introductory offer (owner, 2026-12-15);
- product IDs `papertack.pro.monthly` and `papertack.pro.yearly` (`Subscriptions.plist`, `ee2e9c8`); prices come from the App Store. `[OWNER: confirm the prices, the 3-day free trial and the territories in App Store Connect; the owner's prices are US $0.99 a month and $7.99 a year]`;
- the paywall shows the renewal terms, Restore Purchases, Terms of Use, Privacy Policy and Support. The three pages are on the website at https://papertack-website.vercel.app (Vercel since 2026-12-15; GitHub Pages kept as a fallback). `Subscriptions.plist` points there since `a7bdd56` (build 5). `[OWNER: check they open just before you submit]`.
- **No sandbox tester note is needed:** there is no login, and App Review buys with its own sandbox account. `[OWNER: add one only if you want to point the reviewer at something specific]`

**Where the paywall can be reached:**
- Home → **Profile** (the person button at the top right of Home), then **Upgrade to Pro**;
- after the welcome screens on first launch, if StoreKit says the account can take the free trial (`RootView.presentFirstProOfferIfEligible`);
- any refused Pro feature opens it with "Included in PaperTack Pro: <feature>". Of the Pro tools, only Extract Details, Redact, Find & Redact and Compress carry a "Pro" tag (in Document Tools); the others say so when used (Split as soon as it is tapped, the rest when their action runs);
- on the Mac, the PaperTack Pro card at the bottom of Home and the lists (`ProUpgradeCard`).

## 3. Something to try it on

**The library starts empty, and the app ships no sample documents.**
- **What a reviewer can do with no files:** make notebooks (Home → New Note), scan a printed page with the camera (iPhone and iPad), or save a web page as a PDF from the Web Browser.
- **Synthetic files that exercise the rest,** made by the tests with no real personal data (`Samples/README.md`):
  - `Samples/multilingual-letter.pdf`: three text pages in English, French and Spanish (export, Convert to Word, Find & Redact);
  - `Samples/password-protected.pdf`: the password prompt on import (password `sample`);
  - `Samples/receipt-portrait-exif6.jpg` and `Samples/whiteboard-300dpi.png`: pictures as pages;
  - `Tests/Fixtures/Interactive Form.pdf`: a PDF form with text fields and checkboxes, for Fill Form.

`[OWNER: choose one: attach these to App Review Information as a ZIP, or host them (for example on the support site) and put the link in section 1's "THINGS THAT MAY LOOK ODD". A hosted link can be opened in the app's own Web Browser, and downloaded files go to the library.]`

## 4. Permissions, and why

From `Apps/iOS/Info.plist` and `Apps/Mac/Info.plist`, `Apps/Mac/PaperTack.entitlements`, and the code that asks. Each is asked for only when the feature is first used, never at launch.

| Permission | Platform | Asked when | Purpose string (English) |
|---|---|---|---|
| Camera | iPhone, iPad | Scan, or a photo into a note | "PaperTack uses the camera to scan documents and add photos to notes. Captures are saved in your library on this device." |
| Microphone | all | Record Audio (a document's title menu) | "PaperTack uses the microphone when you choose Record Audio in a notebook or document. Recordings are saved in your library on this device." |
| Face ID | iPhone, iPad | Turning on the lock (Settings → Privacy → Require Face ID) | "PaperTack uses Face ID to unlock your library when you turn on the lock in Settings." |
| Photos, add only | iPhone, iPad | Export → Photos | "PaperTack adds the pages, pictures and videos you choose to save to Photos." Choosing photos to import uses the system picker, which needs no permission. |
| Local network | all | Opening Wi-Fi Transfer | "PaperTack uses the local network for Wi-Fi Transfer, so a computer on the same network can add files to your library and download from it while the transfer screen is open." |
| Tracking | iPhone, iPad | The first ad banner for a free user, after Google's consent form where required (`GoogleAds.swift`) | "PaperTack is free with ads. Allowing tracking lets Google show ads that are more relevant to you. Your documents are never used for ads." |

**What is not asked for:**
- **Speech recognition:** transcribing a recording uses on-device `SpeechAnalyzer` on a file, which needs no permission (measured on macOS 26; `Transcription.swift`). The first time a language is used, the system may download its speech model. The recording is never uploaded.
- **Contacts and calendars: none asked.** Key Details' Add to Contacts and Add to Calendar use the system's own editors on iPhone and iPad (`CNContactViewController`, and `EKEventEditViewController`, which has needed no calendar access since iOS 17). On the Mac they hand a `.vcf` or `.ics` file to the person's Contacts or Calendar app, which asks before adding it. PaperTack never reads either (`KeyDetailActions.swift`). Tested on the iOS 26.5 simulator with no usage strings: the card and the event were saved, with no prompt (TEST_MATRIX "Key details").
- **On-device AI and translation:** Apple's Foundation Models, NaturalLanguage and Translation need no permission (§6).
- Location, notifications: none.

**Background modes (iOS):**
- `audio`: a recording keeps playing with the screen locked;
- `remote-notification`: CloudKit's silent pushes for iCloud Sync.

**Mac sandbox entitlements:**
- user-selected files;
- printing;
- network client (the Web Browser, iCloud);
- network server (Wi-Fi Transfer);
- audio input (Record Audio).

Translations of the purpose strings are in `Apps/iOS/Resources/<lang>.lproj/InfoPlist.strings`.

## 5. What a reviewer may trip over

- **Ads** (iPhone and iPad, free users only; `docs/PRO_SUBSCRIPTIONS.md`, code at `df422ee`):
  - **Where:** Google Mobile Ads shows a banner above the bottom bar, or at the bottom of Home, Folders and the lists on iPad. After a successful export a full-screen ad may follow, at most once every five minutes. There are none in a document, the scanner or a sheet.
  - **Consent and tracking:** where Google requires it, its consent form comes first, then Apple's tracking prompt, once. **Every request is non-personalised unless tracking is allowed.** Profile → Ad Privacy Choices appears where Google requires it.
  - **Who sees them:** Pro has none, the Mac has no ad SDK, and a build without real product IDs or ad units shows none.
- **iCloud Sync:**
  - It is Pro (owner, 2026-12-12: "icloud sync should be pro feature"), uses the person's private CloudKit database, and is off until they turn it on in Settings → iCloud Sync. Turning it on needs Pro: without it, the paywall opens. When Pro ends, sync pauses and nothing on the device or in iCloud is removed. The card says why, with Resume with Pro, and offers Download from iCloud, which brings everything the library keeps in iCloud to the device, once, free, sending nothing (`8884b5c`).
  - A build made without the iCloud container says "This build of PaperTack was made without iCloud, so sync is not available in it."
  - `[OWNER: say which the review build is. If sync is on, the reviewer's device must be signed in to iCloud to try it.]`
- **Wi-Fi Transfer** (Import → Wi-Fi Transfer, or the sidebar on iPad and Mac):
  - **How it works:** the device serves a page on the local network only while the transfer screen (or window) is open. A computer on the same network opens the address shown, or scans the QR code, and types the six-digit code shown (cryptographically random, `TransferAccess`).
  - **Safeguards:** five wrong codes from one address lock it out for 30 seconds ("Too many tries. Wait 30 seconds.").
  - **Plain http:** the screen says so ("transfers are not encrypted… Use a network you trust").
  - **The local network prompt** appears the first time the screen opens.
- **Web Browser** (sidebar, or Import → Web Page…):
  - **What it opens:** any https address, never http. There is no search engine, and nothing typed is sent to one.
  - **Private:** cookies and site data are not kept. History lists visited pages until cleared, and syncs when iCloud Sync is on. Bookmarks.
  - **What it is for:** **Save as PDF** puts the page in the library, and downloaded files land there too.
  - `[OWNER: the age-rating questionnaire asks about unrestricted web access. This browser opens any https address, so the answer is Yes unless it is restricted first. Check what the current questionnaire then gives as the rating.]`
- **Microphone and recordings:** Record Audio is in a document's or notebook's title menu, and the recording stays in the library on the device. Transcription happens on the device. Read Aloud uses the system voice and needs no permission.
- **Received files:** "Open in PaperTack", Copy to PaperTack, AirDrop and files put in PaperTack's folder in the Files app (or Finder over a cable) land in the library's **Inbox** folder. What cannot become pages is kept as the file it is.
- **The PaperTack mark on free exports** is intended (owner, 2026-11-15); Pro can switch it off. It is never put on the stored document or a backup.
  - **Since 2026-12-14** (owner), a free export from the export sheet also always carries a watermark (PaperTack, Confidential, Draft or Approved). None and Custom are Pro.
  - **Kept files:** a free user's kept PDFs and pictures, a PDF's attachments, bulk export and Wi-Fi Transfer downloads carry the small mark alone. A locked PDF, or a picture the system can't read, needs Pro.
  - **Other files:** audio, video, archives and Office files go as they are.
- **App lock** (Settings → Privacy) hides the library behind Face ID, Touch ID or the device passcode. It does not encrypt; the footer says so.
- **Mac:** no ads; sandboxed (§4). The paywall is reached from Profile or the Pro card on Home.

## 6. On-device AI

Owner, 2026-12-04: version 1 ships with on-device AI. Everything runs on the device with Apple's frameworks, and nothing is sent anywhere. Code at `8b62f76`.

| Feature | Framework | Needs | Free or Pro | How a reviewer tries it |
|---|---|---|---|---|
| **Summarize and Ask This Document** | Foundation Models | Apple Intelligence | Pro | Open a document with words → title menu → **Summarize**, or **Ask This Document** and type a question. Each point of a summary, and each answer, cites the page it comes from; tap the citation to open that page. Ask answers only from the document, and says "This document doesn't say." when it doesn't. **A recording:** open it, show its **Transcript** (tap **Transcribe** first if it has none; that runs on the device too) and tap **Summarize**, the sparkles button. Each point cites its times, and a time plays from there. Both sheets say the AI can make mistakes. |
| **Smart names** | Foundation Models | Apple Intelligence | Free | Import a document with words (a text PDF, or a scan once its text is recognized). When it opens, a "Suggested Name" bar offers a name for it (a name only: no folder or label). **Use Name** takes it, **Not Now** leaves it. |
| **Key Details** | Foundation Models | Apple Intelligence | Pro | Open a receipt, invoice or business card that has text → title menu → **Key Details**. Each value shows where it was found; tap one to see it outlined on its page. A total, tax or due date is listed only where the page labels it as one. The sheet says the AI can make mistakes. **Add to Calendar** (an invoice's due date) and **Add to Contacts** (a card) open the system's editor on iPhone and iPad, or the Calendar or Contacts app on the Mac. Nothing is saved until the person saves it there. |
| **People, places and organisations in Find & Redact** | NaturalLanguage (`NLTagger`) | Nothing: every system the app runs on, no download | Pro (part of Redact) | Document Tools → Find & Redact → switch on **People, Places and Organizations**. Every match is shown before anything is redacted. Where the system's tagger can't read names (seen on iOS 27.0), the results start by saying names couldn't be checked, so "nothing found" is never mistaken for "no names" (`5d410dd`). |
| **Translate Page** | Translation (`TranslationSession`) | iOS 18 or macOS 15. The system may download the two languages first, with its own prompt. | Free | Title menu → **Translate Page**. PaperTack's own screen; the system's translation sheet, which can send text to Apple, is not used. On iOS and macOS 26.4 and later it asks for the translation models downloaded to the device (`.lowLatency`), not Apple Intelligence's translation (`9c7e562`). |

- **"Apple Intelligence"** means iOS 26 or macOS 26, a device that can run it, Apple Intelligence turned on in Settings, and its model downloaded. Without any of these, Summarize, Ask, Key Details and smart names don't appear at all: no disabled items (`OnDeviceAI.availability`, asked afresh each time a screen appears). **The review device needs Apple Intelligence on to see them**, and section 1 asks for one.
- **"It can make mistakes."** Summarize, Ask and Key Details each say so in their sheet (`5cf6335`), and send the reader back to the page to check.
- **Languages:** on-device AI reads documents in the languages Apple's model supports. Otherwise Key Details says "On-device AI doesn't work in this language yet."
- **Something to try it on:** Key Details needs a receipt, an invoice or a business card with text. `Samples/receipt-portrait-exif6.jpg` is a picture: Recognize Text (Pro) reads it first. `[OWNER/PM: a synthetic text invoice and business card in Samples would make this one tap; see §3.]`
- **Privacy:** no change to the App Privacy answers (`docs/APP_PRIVACY_ANSWERS.md`, "On-device AI"). Nothing leaves the device, and PaperTack never reads Contacts or Calendar.

## Before submitting `[OWNER]`

- Fill in the contact, and decide the sample files (§3), the sync state (§5) and the age-rating answer (§5).
- The review build is a Release build, so it reads the real product IDs and the Terms, Privacy and Support URLs from `Sources/PaperTackUI/Resources/Subscriptions.plist` (since `ee2e9c8`). Make sure the three pages still open when you submit; without both legal pages the build would sell nothing and show no ads (§2, §5).
- Keep section 1 in step with what the review build really does. If a Pro feature, a permission or the ads change, this file and section 1 change with them.
