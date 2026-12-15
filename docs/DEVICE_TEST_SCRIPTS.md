# Device test scripts for the owner (draft)

**Status:** draft, 2026-12-04. Step-by-step checks on a real iPhone and iPad that the Simulator can't do. They cover the release checklist's device items (`docs/RELEASE_CHECKLIST.md`): camera scanning, Apple Pencil, two-device sync, storage-full and interrupted-import recovery, purchases, and the ads in a TestFlight build. None of these has been run yet.

Each script lists what must be in place first, the steps, what you should see, and what to write down.

## Before any script

- **Use a library you can lose.** A development build keeps its library in its own app container, and deleting the app deletes the library. Before the risky scripts (4, 5 and 6), choose Settings → **Export All Documents…** and keep the ZIP off the device. Use only synthetic test documents, such as the files in `Samples/` (print one for the camera script), never real paperwork.
- **Use sandbox and test accounts.** Never enter real payment details. For sync, use an Apple Account and devices you're happy to sign in and out of iCloud on.
- **Live ads.** Read script 6's warning before any run that could show ads. Short version: **never tap an ad in PaperTack unless it is labelled "Test mode".**

### Where to record results

Add one entry at the top of `docs/TEST_MATRIX.md` for each session, in the same style as the entries already there. Never mark a step you didn't run as passed.

```markdown
## 2026-MM-DD — Device check: <script name> (owner)

Device: <model>, iOS/iPadOS <version>. Build: <commit from `git rev-parse --short HEAD`>, <Debug from Xcode | TestFlight build number, as the TestFlight app shows it>.

| Step | Result |
|---|---|
| 1. … | **Passed.** What you saw. |
| 2. … | **Failed.** What happened, and a screenshot name if you took one. |

**Not run:** the steps you skipped, and why.
```

Then tick the matching item in `docs/RELEASE_CHECKLIST.md` only when every step of it has passed on the device.

---

## Script 0 — Install a development build from Xcode

**Needed first:**
- Xcode on this Mac, with the license accepted (`docs/APPLE_SETUP.md` §0).
- `Config/Signing.local.xcconfig` exists. It is git-ignored and already holds your own signing values: `PAPERTACK_BUNDLE_ID` and `PAPERTACK_TEAM_ID`, and possibly the iCloud lines and the AdMob IDs. **Never paste its values** into a document, a message or a commit.
- After any change to that file or to `project.yml`, run `xcodegen generate` in the repository folder.

**Steps:**
1. Connect the iPhone or iPad by cable and unlock it. Tap **Trust** on "Trust This Computer" and enter the passcode.
2. In Xcode, open `PaperTack.xcodeproj`. Choose the **PaperTack-iOS** scheme, then choose the device in the run-destination menu.
   - If the device isn't listed, choose **Manage Devices…** (Device Hub in current Xcode), select the device and click **Pair** ([Apple: Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub)).
3. If Xcode asks for **Developer Mode**, turn it on: on the device, Settings → Privacy & Security → Developer Mode → on → Restart. After the restart, tap **Enable** and enter the passcode ([Apple: Enabling Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)). The switch appears only once the device has been paired.
4. **Arguments for routine runs:** none are needed for ads. Since 2026-12-04 a debug build always uses Google's test ad units, even with your real AdMob IDs in `Signing.local.xcconfig`. It asks for your live units only when launched with `-PaperTackDebugLiveAds YES`, so **never add that argument**. `-PaperTackDebugAds YES` still works: it asks for test ads even in a build without your IDs.
5. Press **Run** (⌘R).

**Expected:**
- The build finishes with no warnings.
- PaperTack opens on the device and Home appears.
- A build run from Xcode is a Debug build, which sells nothing unless asked (since `ee2e9c8`): every feature is unlocked, no Pro offer can be bought, and no ads appear. A TestFlight or App Store build has the Free/Pro boundary on (`docs/APPLE_SETUP.md` §4).

**Record:**
- device model and OS version;
- Xcode version;
- commit;
- warnings, if any;
- whether Developer Mode or pairing was needed.

---

## Script 1 — Camera scanning (iPhone, then iPad)

**Needed first:** Script 0. A printed synthetic page, for example a sample from `Samples/`, on a table in ordinary room light.

**Steps:**
1. Start a scan. When asked, read the camera prompt, then tap **Allow**.
   *Expected:* the prompt says PaperTack uses the camera to scan documents and add photos to notes, and that captures are saved in your library on this device.
2. Choose **Auto** and hold the device still over the page.
   *Expected:* the page edges are outlined and the shutter fires by itself once the outline holds still.
3. Switch to **Manual** and capture a second page with the shutter button. Capture a third page.
4. On the review screen, try **Move earlier** and **Move later**, the presets (**Original**, **Auto**, **Enhanced**, **High Contrast**) and **Remove shadows**. Then **Keep Scan** and save.
   *Expected:* a document with 3 pages in the order you chose; the pages are sharp and the edges correct.
5. Try the other modes once each: **Photo**, **Whiteboard**, **ID / Card**, **Flash** on and off, and the **System scanner**.
6. Open the document and crop and rotate one page. Then reset the crop.
   *Expected:* the full original page comes back, because originals are never modified.
7. Run **Recognize Text** on the document, then search for a word printed on the page.
   *Expected:* the search finds it.
8. Turn camera access off in the device's Settings → PaperTack → Camera, then start a scan.
   *Expected:* "Camera unavailable. Allow camera access in Settings, or import photos." with **Retry**. Turn access back on.
9. On the iPad, repeat steps 2–4 in portrait and in landscape.

**Record:**
- each step's result;
- whether Auto fired by itself;
- any blurred or badly cropped page;
- how long recognition took for 3 pages;
- device and orientation.

Checklist item: "passes real-device camera scanning".

---

## Script 2 — Apple Pencil (iPad)

**Needed first:** Script 0 on an iPad with an Apple Pencil. Note the iPad model and the Pencil model.

**Steps:**
1. Make a new notebook and write a line with the **pen** using the Pencil.
   *Expected:* the ink follows the tip with no visible gap or lag, including when you write fast.
2. Rest your palm on the screen while writing.
   *Expected:* no stray marks from the palm.
3. With **Draw with Finger** off, drag a finger on the page.
   *Expected:* the page scrolls and nothing is drawn. Turn **Draw with Finger** on, and the finger draws. Turn it off again.
4. In the pen's tool settings, turn **Pressure Sensitivity** on, then off.
   *Expected:* with it on, pressing harder draws a wider line; with it off, the width stays the same.
5. Use the highlighter, then the eraser, then the lasso. Draw around some writing and drag it somewhere else.
   *Expected:* each tool does what it says, and the moved writing stays where you dropped it.
6. Set a double-tap (or squeeze, on Apple Pencil Pro) action in the iPad's Settings → Apple Pencil, then double-tap (or squeeze) in the notebook.
   *Expected:* the tool changes as set. A double-tap while a sheet is open over the notebook changes nothing underneath.
7. Switch to **Select** mode and drag with the Pencil.
   *Expected:* the page scrolls and nothing is written (owner's decision, 2026-11-30).
8. Zoom in and write, then undo and redo.
9. Lasso some handwriting and choose **Convert to Text**.
   *Expected:* the words are read on the device and shown for checking before they are inserted.
   On an iPad with iPadOS 27, also write the word **hello** about 1 cm high with the pen, lasso it and choose **Convert to Text**; then do it again with the word written half as large, and again twice as large.
   *Expected:* each time the sheet shows "hello". It fails if the sheet says "No words could be read": on the iPadOS 27.0 Simulator Vision gave nothing for some sizes of a plain word (2026-12-10; the app now looks again at two other sizes), and only a real iPad shows whether that happens there.
10. Close and reopen the notebook, then export it as PDF and open the PDF in Files.
    *Expected:* the ink is exactly where it was, in the app and in the PDF.
11. Turn on **Read Only** for the notebook and try to write.
    *Expected:* nothing is drawn, and double-tap and squeeze do nothing.

**Record:**
- each step's result;
- any offset between the Pencil tip and the ink (estimate in millimetres);
- iPad and Pencil models.

Checklist item: "M3 notebooks verified, including Apple Pencil on hardware".

---

## Script 3 — Sync between two devices

**Needed first:**
- **The real iCloud container.** Until it exists, every build says sync is not available. Follow `docs/APPLE_SETUP.md` §2:
  1. Create the iCloud container for the real bundle ID.
  2. On the App ID, enable iCloud (CloudKit, with that container) and Push Notifications.
  3. Add the three iCloud lines to `Config/Signing.local.xcconfig`, run `xcodegen generate`, and rebuild.
- **For a build run from Xcode**, the Development environment creates its record types the first time each kind of thing is saved; step 2 below does that.
- **For a TestFlight build**, the schema must first be deployed to **Production** in CloudKit Console. That deploy is your step to approve (`docs/APPLE_SETUP.md`, "Production").
- **Pro on both devices, in a TestFlight or App Store build.** Sync is Pro (owner, 2026-12-12). A Release build (TestFlight or the App Store) reads the product IDs in `Subscriptions.plist` (since `ee2e9c8`) and needs Pro, or the free trial, on both devices to sync. A Debug build run from Xcode ignores them unless launched with `-PaperTackDebugRealProducts YES`, so it has the boundary off and syncs without Pro: runs of steps 15 to 20 from Xcode need no new argument.
- **Two devices** (or a device and a Mac) signed in to the same Apple Account, each running a build made with those lines.
- **For steps 15 to 20, a build with today's seven sync fixes** (2026-12-11), on both devices:
  - `51b2423`: learning that iCloud's data was deleted no longer ends the app;
  - `4f811ee`: turned on after Delete iCloud Data, sync stays on;
  - `7a02eeb`: a device that has synced doesn't make the zone again;
  - `92742fd`: nor does it put a file back;
  - `8e717ea`: why sync went off is kept with the library;
  - `cf1d9c9`: a missing zone is judged by what iCloud has confirmed;
  - `bb4ccb0`: turned on again after iCloud's data was deleted, sync stays on.

  The last two repair `7a02eeb` and `92742fd`.

  The Deployment session builds and installs it on your word.
- **For every step**, write down the time and the words on the sync line in Settings → iCloud Sync, on each device.

**Steps:**
1. On both devices, open Settings → **iCloud Sync** and turn on **Sync with iCloud**.
   *Expected:* the status reads Available, then Up to date.
2. On device A, make one of everything:
   - a folder named "Test 1";
   - a notebook with a stroke;
   - an imported PDF;
   - a file that isn't a PDF;
   - a saved signature;
   - a recording in a notebook;
   - a bookmark, and a page opened in the web browser.

   *Expected:* within a minute or so, each appears on device B. The system decides part of the timing, so note how long each one takes.
   - **This step matters most.** The sync lab on the Mac couldn't show a device that has already synced receiving anything. It's not yet known whether that was the lab's limit or a fault.
   - **If "Test 1" hasn't appeared on device B after two minutes, even after one tap on Sync Now, stop.** Sync between two devices isn't working, and nothing below can be judged. Report it.
3. On device B, rename the PDF and add ink to it.
   *Expected:* both changes appear on device A.
4. **Offline edit:**
   1. Turn on Airplane Mode on device A and change a page there.
   2. On device B, change the same page differently.
   3. Turn Airplane Mode off on device A.

   *Expected:* no change is lost. The status shows **Review changes**, and both versions can be found.
5. Delete a document on device A.
   *Expected:* it moves to Recently Deleted on device B. Restore it on device B, and it comes back on both.
6. **Optional, only on a test device:** sign out of iCloud on device B.
   *Expected:* the status reads "Not signed in". Every document stays on device B. Sign back in.
7. **Delete iCloud Data** is tested last, in steps 15 to 20, after the push tests. Skip it here.
8. **Optional:** in CloudKit Console (Development), look at one of your own records.
   *Expected:* the fields `name`, `payload`, `strokes`, `fileName`, `assetName`, `link`, `docTitle`, `docAuthor`, `docSubject`, `docKeywords`, `pageURL` and `pageTitle` are encrypted.

**What only two real devices can show.** The automated tests and a Mac on its own cannot judge these: one Mac has one push address for the app, and the system decides when a push arrives.

9. **A push with the app open.** Keep PaperTack open and in front on device B and don't touch it. On device A, rename a document.
   *Expected:* the new name appears on device B within about a minute, with no tap. If it appears only when you leave and come back to the app, pushes are not arriving: record that.
10. **The app in the background.** On device B, go to the Home Screen and leave PaperTack behind. On device A, make three changes: a stroke, a rename, a new folder. Wait two minutes, then open PaperTack on device B.
    *Expected:* all three are there at once, or within a few seconds of opening. Note which: there already (the push did its work in the background) or arriving as you watch.
11. **The app not running.** On device B, swipe PaperTack away in the app switcher. Change something on device A. After a minute, open PaperTack on device B.
    *Expected:* the change arrives after launch. Nothing is lost and nothing appears twice.
12. **A slow network, and an upload cut short** (the phone):
    1. Turn on Settings → Developer → Network Link Conditioner with the profile **Very Bad Network**.
    2. Import a PDF of twenty pages or more.
    3. While the status reads Syncing, turn on Airplane Mode for a minute, then turn it off.
    4. Turn the Network Link Conditioner off.

    *Expected:* no error while the network is slow; the status reads Offline during Airplane Mode and Syncing again after it. The PDF arrives on the other device whole, once.
13. **Signing out with changes waiting** (only on a test device):
    1. Turn on Airplane Mode on device B and make two changes there.
    2. Sign out of iCloud on device B, then turn Airplane Mode off.
    3. Sign back in with the same Apple Account.

    *Expected:* while signed out, the iCloud Account line reads "Not signed in. Sign in to iCloud in Settings to sync." and every document stays on device B. After signing in, the two changes reach device A, and nothing appears twice.
    **Optional, with a second test account:** sign in with a different Apple Account instead.
    *Expected:* PaperTack says "A different iCloud account is signed in" and sends nothing until you choose **Sync with This Account**.
14. **A full iCloud** (only with an account you can fill): fill the account's iCloud storage until less is free than a large PDF needs, for example with a big file in iCloud Drive. Import that PDF on device A.
    *Expected:* the PDF stays on device A and opens there. The status reads **Sync needs attention**, with "Your iCloud storage is full. Your changes are safe on this device and will upload when there is room." Free some storage and choose **Sync Now**: the PDF reaches device B, once.

**After Delete iCloud Data** (the build with the seven sync fixes; device A is the one that made "Test 1"). The Mac's sync lab showed everything a device does when it first turns sync on. It couldn't show what a device learns after it has already synced, so steps 16 and 19 need two real devices.

15. **Delete iCloud Data.** On device B, choose Settings → iCloud Sync → **Delete iCloud Data…** and confirm.
    *Expected:* device B says sync is off, and all its documents are still there.
16. **The other device finds out.** Leave PaperTack open on device A for two minutes, then tap **Sync Now**. Then close the app and open it again.
    - *As designed:* device A says "The data PaperTack kept in iCloud was removed, so sync was turned off. Everything is still on this device. Turn sync on to upload it again." Under it is a **Dismiss** button. Its sync is off and its documents are all there. After closing and opening the app, it still says why, until you press Dismiss or turn sync on. Pressing Dismiss only hides the message: sync stays off and nothing else changes. The extra safeguard planned for after release stays optional.
    - *Device A still says "Up to date" with sync on:* a device that has synced isn't told. Report it; the safeguard is then needed before release.
    - *The app closes by itself:* report it at once.
17. **Sync on again where the data was deleted.** On device B, turn iCloud Sync on straight away, within a minute of step 15.
    - *Good:* it stays on and reaches "Up to date".
    - *It turns itself off again, saying iCloud's data was removed:* a fault (fixed in `4f811ee`). Report it.
18. **Sync on again on the other device.** On device A, turn iCloud Sync on.
    *Expected:* within a few minutes both devices show the same documents and the folder "Test 1", each once and nothing twice.
    - If device A's sync had instead been turned off by hand before the deletion, turning it on now must also keep it on at the first try (`bb4ccb0`). If it turns itself off, report it.
19. **Edits that were waiting:**
    1. Turn on Airplane Mode on device A.
    2. On device A, make a notebook called "Offline" and import a small PDF.
    3. On device B, choose **Delete iCloud Data…** again.
    4. Turn Airplane Mode off on device A, open PaperTack and wait two minutes.
    5. On device B, turn iCloud Sync on and wait two minutes.

    - *As intended:* device A says iCloud's data was removed and its sync is off. Neither "Offline" nor the PDF arrives on device B: iCloud stayed empty.
    - *"Offline" or the PDF arrives on device B although device A's sync was never turned on again:* device A put it back. Report it (fixed in `7a02eeb`, `92742fd` and `cf1d9c9`).
    - Then turn iCloud Sync on, on device A. *Expected:* "Offline" and the PDF arrive on device B, once.

20. **Optional: PaperTack's data deleted in iCloud's own settings.**
    - **Only if PaperTack is listed there for this build;** a development build may not be.
    - **On iPhone or iPad:** Settings → your Apple Account at the top → iCloud → Manage Account Storage (or Storage) → PaperTack → Delete Data.
    - **On a Mac:** System Settings → your Apple Account → iCloud → Manage → PaperTack → Delete.
    - **This path has never been run against real iCloud;** only the app's tests cover it.

    1. Both devices are syncing and "Up to date", with one test document.
    2. Delete PaperTack's data in iCloud's settings, on either device, as above.
    3. On each device, open PaperTack, wait two minutes and tap **Sync Now**.
       - *As designed:* it says iCloud's data was removed, sync is off, and the documents are all there.
       - *It still says "Up to date" with sync on:* the device wasn't told. Report it.
       - *The app closes by itself:* report it at once.
    4. On one device, turn iCloud Sync on.
       - *Good:* it stays on and reaches "Up to date".
       - *It turns itself off again, at this or a later try:* report it, with how many tries.

**Record:**
- each step's result;
- time to appear;
- what the conflict looked like;
- for steps 9 to 11, whether the change was already there or arrived as you watched;
- for steps 12 to 14, the status words you saw;
- for steps 15 to 20, the time, the words on the sync line on each device, and which of the outcomes it was;
- both devices' models and OS versions;
- Development or Production.

Checklist item: "M2 sync verified on two devices: create, rename, offline edit, conflict copy, delete/restore, account sign-out".

---

## Script 4 — Full disk and an interrupted import (safe and reversible)

Apple publishes no guidance on filling a device's storage for testing. These steps fill storage only with files you can delete, and they undo every change at the end.

**Needed first:**
- Script 0.
- **Export All Documents** done, with the ZIP kept off the device.
- A device with no data on it you'd mind losing.
- Write down the device's free space (Settings → General → iPhone/iPad Storage).
- **Turn off Settings → App Store → Offload Unused Apps.** When storage runs low, iOS may otherwise remove apps on its own. Write down the setting so you can put it back.

**Part A — interrupted imports (no disk filling):**
1. Open Import → **Wi-Fi Transfer…** and connect from the Mac's browser (script 6 isn't needed for this). Start uploading a large file, about 1 GB; on the Mac `mkfile 1g ~/Desktop/papertack-big-test.bin` makes one. Close the transfer screen on the device halfway through.
   *Expected:*
   - the browser shows the transfer has ended;
   - nothing half-made appears in the Inbox;
   - PaperTack keeps working.
2. Import a large multi-page PDF from Files, and **force-quit** PaperTack (swipe it away in the app switcher) while it shows "Importing…". Reopen PaperTack.
   *Expected:*
   - the library opens with no error;
   - the PDF is either complete or not there, never there with missing pages.
3. Scan 5 pages and force-quit while saving. Reopen PaperTack.
   *Expected:* the same as step 2.
4. Compare PaperTack's size in Settings → General → iPhone/iPad Storage with the size before.
   *Expected:* no lasting growth from the interrupted imports. The app clears leftover files when it next opens.

**Part B — nearly full storage:**
1. Fill the device with throwaway files until about 1–2 GB is free. For example, on the Mac make a few large files (`mkfile 5g ~/Desktop/filler-1.bin`), AirDrop them to the device and choose **Save to Files → On My iPhone/iPad**. Don't put them in PaperTack's folder, which would import them.
2. In PaperTack:
   1. scan 5 pages;
   2. import a large PDF;
   3. over Wi-Fi Transfer, upload a file larger than half the remaining free space;
   4. choose Export All Documents.

   *Expected:*
   - No crash.
   - Anything that doesn't fit is refused with a clear message. The Wi-Fi upload shows "Couldn't add", because the transfer refuses any upload it hasn't twice the room for.
   - Nothing is left half-saved, and every earlier document still opens.
3. **Optional, low memory:** with storage still low, open a long document, switch to the Camera and two or three other large apps, then come back.
   *Expected:* PaperTack returns to the same document, or reopens cleanly.
4. **Undo everything:**
   1. Delete the filler files.
   2. Empty **Recently Deleted** in the Files app.
   3. Check that free space is back to what you wrote down.
   4. Set **Offload Unused Apps** back.
   5. Delete `~/Desktop/papertack-big-test.bin` and the filler files on the Mac.

**Record:**
- free space before, during and after;
- each step's result and any message shown;
- whether any document was damaged. If one was, stop and keep the device as it is for the engineers.

Checklist item: "Storage-full, low-memory and interrupted-import recovery tested on device".

---

## Script 5 — Sandbox purchase and restore

**Needed first:**
1. **In App Store Connect** ([Apple: sandbox testing](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox)):
   - the Paid Applications Agreement signed;
   - one subscription group with the monthly (US $0.99) and yearly (US $7.99) products;
   - a sandbox tester under Users and Access → Sandbox → (+), using an email address never used for an Apple Account ([create a sandbox account](https://developer.apple.com/help/app-store-connect/test-in-app-purchases/create-a-sandbox-apple-account/)).

   Product changes can take up to an hour to reach the sandbox.
2. **A build that offers Pro.** `Sources/PaperTackUI/Resources/Subscriptions.plist` has the real product IDs (`papertack.pro.monthly` and `papertack.pro.yearly`) and the published privacy, terms and support pages since `ee2e9c8`. Either:
   - **(a) A Debug build from Xcode on the device.** A Debug build sells nothing unless asked, so keep the **PaperTack-iOS** scheme, which has no local StoreKit file, and add `-PaperTackDebugRealProducts YES` to its Run arguments. The build then reads the real plist and loads the products from the sandbox. **It hasn't been tried yet**, so record what happens.
   - **(b) A TestFlight build.** A Release build always reads the plist, so it needs no argument. TestFlight purchases use the sandbox and are never charged.
   - Don't use the `PaperTack-Subscriptions` scheme on a device. It runs against local test products and a `/tmp` library meant for the Simulator.
3. **Ads in this debug build are Google's test ads** (script 0). As soon as Pro can be bought, a free user sees ads, labelled "Test mode". A debug build requests your live ads only with `-PaperTackDebugLiveAds YES`, so **don't add it**.

**Steps:**
1. Launch PaperTack and open Profile, then the Pro offer.
   *Expected:* both plans, Monthly then Yearly, with Yearly selected (`03f16c0`), and prices from the App Store, not typed into the app. A free trial appears only where App Store Connect has one (3 days since 2026-12-15) and the account is eligible. Until core engineer 2's change lands, a build shows a trial only for a seven-day offer, so with 3 days expect no trial line: record what it shows. After the change, the billing line gives the App Store's length before "… then … per year, billed annually." If the plans don't load, it says "Subscriptions are unavailable right now. You can continue with Free.": record it, and try Retry.
2. Keep the yearly plan selected.
   *Expected:* Apple's purchase sheet shows **[Environment: Sandbox]**. If it doesn't, stop: you're not in the sandbox.
   - Sign in with the sandbox tester when asked. After the first attempt, the device's Settings → Developer shows a Sandbox Apple Account entry.
   - Confirm the purchase.
3. *Expected after buying:*
   - Profile shows Pro;
   - a Pro tool, such as Recognize Text, works;
   - the test ad banner disappears.
4. Choose Profile → **Manage Subscription**.
   *Expected:* Apple's subscription screen opens.
5. **Renewal and expiry.** In the sandbox, a yearly subscription renews about every hour and a monthly one every 5 minutes, up to 12 times ([sandbox account settings](https://developer.apple.com/help/app-store-connect/test-in-app-purchases/manage-sandbox-apple-account-settings/)).
   - Cancel in Settings → Developer → Sandbox Apple Account → Manage, or in Manage Subscription, and wait for the period to end.
   - *Expected:* PaperTack goes back to Free; the documents are untouched; notebooks beyond three still open; the test banner returns.
6. **Restore.** Delete and reinstall the app, or use a second device signed in to the same sandbox tester. Choose Profile → **Restore Purchases**.
   *Expected:* Pro comes back while the subscription is active.
7. **Optional:** in the sandbox settings, try **Ask to Buy** and an interrupted purchase. Use **Clear Purchase History** to be offered the introductory offer again; afterwards, sign out of the sandbox account and back in.
8. **On the Mac:** run the Mac app from Xcode and buy once.
   - Sign in to the sandbox under App Store → Settings when asked.
   - *Expected:* Pro unlocks; the Pro card at the bottom of Home and the lists disappears.
9. **Sync and Pro** (sync is Pro since 2026-12-12: the sync controller's check is `1f620e9`, the card's words `8884b5c`). This card has not been seen on a screen yet, since no simulator build has iCloud: record what it shows. Run it in the build from step 2. A plain Debug build has the boundary off, so sync would turn on for a free reader there. Use a build with the iCloud container, on a device signed in to iCloud, with a second device signed in to the same account if you have one.
   - **A free reader:** turn on Settings → iCloud Sync → Sync with iCloud. *Expected:* the paywall opens, naming "iCloud sync across your devices"; sync stays off. Right after launch, before the App Store has answered, the card may read "Checking your PaperTack Pro subscription. Try again in a moment." instead: wait and try again.
   - **After buying Pro:** turn it on again. *Expected:* sync turns on and reaches "Up to date".
   - **When the subscription lapses** (cancel and wait, as in step 5): *Expected:* Settings → iCloud Sync reads "Paused" and its switch stays on. The card says "Sync is paused because PaperTack Pro has ended. Everything is still on this device, and your changes will upload when Pro is back.", with a **Resume with Pro** button. Every document on the device stays; an edit made now waits on this device. Quit and reopen the app: still "Paused".
   - **Download from iCloud** while paused: the button sits below the paused line, with "Brings everything this library keeps in iCloud to this device, once. Free, and nothing is sent." under it. Tap it. *Expected:* the line then says what arrived, counting documents, notebooks, and other files such as recordings (for example "Downloaded 2 documents, 3 notebooks and 4 files."), or "Download complete." if nothing was new. If some files could not be downloaded, the same sentence says so ("…, but 1 file could not be downloaded. Try again later."). With the device offline, it reads "iCloud could not be reached. Try again when you’re online."
   - **Pro back:** tap **Resume with Pro** and buy again, or use Restore Purchases while a subscription is active. *Expected:* sync resumes and reaches "Up to date"; the edit made while paused reaches the other device.

**TestFlight builds** always use the sandbox and are never charged. There, subscriptions renew daily, up to 6 times a week ([Apple: TestFlight subscriptions](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testing-subscriptions-and-in-app-purchases-in-testflight)).

**Record:**
- way (a), a Debug build with `-PaperTackDebugRealProducts YES`, or (b), TestFlight;
- storefront;
- each step's result;
- the time Pro took to unlock and to end.

Checklist item: "M5 subscriptions: purchase, restore, renewal, expiry, refund/revocation, grace period". Refunds and billing grace need App Store Connect's sandbox tools; record them separately if you test them.

---

## Script 6 — Ads in a TestFlight build: real ads for a free user only, none for Pro

> **⚠ Never tap your own live ads.** Google forbids testing your ads by clicking them, and counts publishers clicking their own live ads as invalid traffic. Doing it can get your AdMob account limited or closed ([AdMob: invalid activity](https://support.google.com/admob/answer/3342054); [AdMob: test your ads](https://support.google.com/admob/answer/2753860)). Don't ask friends or testers to tap them either. In this script, tap an ad only if it shows a **"Test mode"** label, which Google says is safe to click. If you see an ad without that label, **look but don't touch**.

**Step 0 — before anything else, register each test device in AdMob** ([AdMob: add a test device](https://support.google.com/admob/answer/9691433)):
1. Allow tracking for PaperTack on the device. AdMob recognises a test device by its advertising identifier (IDFA), and Google's SDK sends it only when tracking is allowed ([Google: IDFA](https://developers.google.com/admob/ios/privacy/idfa)). Also check that Settings → Privacy & Security → Tracking → **Allow Apps to Request to Track** is on before the first launch.
2. Find the device's IDFA. Apple's Settings don't show it, as Google notes. PaperTack doesn't show it either. You need an IDFA viewer app you trust. (A *debug* build doesn't need any of this: it shows only test ads, and "Ads in a debug build on your device" below registers the device for the consent form.)
3. In AdMob: Settings → **Test devices** → **Add test device**. Give it a name, choose iOS, enter the IDFA, choose an Ad Inspector gesture (Shake, or Flick twice), and Save.
4. Wait. Google says registration can take up to an hour, sometimes 24 hours.

**Needed first for a TestFlight build to request real ads:**
- Your AdMob app ID and the banner and interstitial unit IDs in the archive's build settings. They are already in `Signing.local.xcconfig`.
- `Subscriptions.plist` with the real product IDs and `https://` privacy and terms addresses: in since `ee2e9c8`, and a TestFlight build always reads them. Without them nobody would see ads, because nobody could buy Pro.
- The products in App Store Connect.
- Ads serve only partly until the App Store listing is linked in AdMob and `app-ads.txt` is published on the developer website ([AdMob: app-ads.txt](https://support.google.com/admob/answer/9363762)).
- The GDPR message published under AdMob → Privacy & messaging, for users in Europe.

**Steps, as a free user** (fresh install; a sandbox account without an active subscription):
1. Open PaperTack and go to Home.
   *Expected:*
   - Normally no consent form appears: PaperTack isn't sold in the EEA, the UK or Switzerland, where Google's form is required. In a US state with a privacy law, Google's form appears only if a US state regulations message is published in AdMob; none is.
   - Apple's tracking prompt appears once, with nothing else on screen and never at launch. It reads: "PaperTack is free with ads. Allowing tracking lets Google show ads that are more relevant to you. Your documents are never used for ads." Choose **Allow** on a test device (see step 0).
   - Since 2026-12-04, ads are personalised only when tracking is allowed. After **Ask App Not to Track**, or with tracking off in Settings, every ad is requested as non-personalised (Google's Publisher Privacy Treatment set to off, plus `npa=1`). The ads still appear and look the same. To check, turn PaperTack's tracking off in Settings → Privacy & Security → Tracking: the banner must keep showing.
2. Look at the bottom of Home, Folders and the library's lists.
   *Expected:* a banner with a **Test mode** label. If there's no label, don't tap; wait for registration and try later.
3. Open a document, the scanner and a sheet.
   *Expected:* no banner in any of them.
4. Export a document (share it, or save it to Files) and let the sheet close.
   *Expected:* a full-screen ad appears, if one has loaded. Export again within 5 minutes and no full-screen ad appears. After 5 minutes, the next export shows one again.
5. Open Profile.
   *Expected:* **Ad Privacy Choices** appears only where Google requires it, so normally not at all for this launch. Record whether it shows, and where the device is.
6. **Optional:** make the Ad Inspector gesture you chose in step 0.
   *Expected:* Google's Ad Inspector opens. It opens only on test devices.

**Then as Pro:**

7. Buy Pro with the sandbox tester (script 5).
   *Expected:* the banner goes; exports show no full-screen ad.
8. Delete the app, reinstall it from TestFlight, open it and Restore Purchases.
   *Expected:* no tracking prompt, no consent form and no ads at any point, because the SDK never starts for a Pro user.
9. Let Pro expire, or cancel and wait.
   *Expected:* ads return.

**Mac TestFlight build:**

10. *Expected:*
    - no ads, ever;
    - a free user sees a PaperTack Pro card at the bottom of Home and the lists;
    - with Pro, the card is gone;
    - no tracking prompt.

**Ads in a debug build on your device** (Google's consent form as in Europe; test ads only):
1. Run a debug build on the device with Pro purchasable (script 5, step 2). Add `-PaperTackDebugAdsResetConsent YES` to the Run arguments.
2. Open Home and watch Xcode's console. The first time the consent form and the ads load, Google's SDKs print this device's ID in a line that mentions `testDeviceIdentifiers`. Copy every ID they print.
3. Add `-PaperTackDebugAdsTestDevices <ID>` to the Run arguments, with several IDs separated by commas, and `-PaperTackDebugAdsGeography EEA`. Run again.
   *Expected:* Google's consent form appears as it would in Europe, and the banner shows a test ad ("Test mode"). Profile shows **Ad Privacy Choices**, and it reopens the form.
4. Remove `-PaperTackDebugAdsGeography` and `-PaperTackDebugAdsResetConsent` when done.

The Simulator counts as a test device already, so there steps 1 and 3 are enough without an ID (`docs/PRO_SUBSCRIPTIONS.md`).
- Apple's tracking prompt appears only once per install. To see it again, delete and reinstall the app.

**Record:**
- the date each device was registered;
- whether the Test mode label appeared;
- each step's result;
- any ad seen inside a document, the scanner or a sheet. That would be a bug: take a screenshot, but don't tap the ad.

Checklist item: "Check a TestFlight build shows real ads only to a free user, and none to Pro".

---

## Extra checks while you have the device

These aren't on the checklist yet, but are worth a line in the same entry:

- **Transcription on iPhone (iOS 26 or later).** Transcribe a short audio file.
  - The code asks for no speech permission. That was measured only on macOS.
  - *Expected:* no permission prompt, no crash, and the words are recognised. The first time, a language model may download.
- **Microphone:** the first Record Audio shows the microphone prompt; recording and playback work, also with the screen locked.
- **Face ID:** turning on the app lock shows the Face ID prompt; the lock hides the library when you come back.
- **Save to Photos:** the first save asks only to add photos.
- **Local network:** the first Wi-Fi Transfer asks for local network access; a computer on the same Wi-Fi can connect with the code.
- **The Shape and Stamp sheets at large text (iPad).** Open a document, open Document Tools and choose **Shape**, then **Stamp**. Do it once with the text size at its largest ordinary step and once at the largest accessibility size (Settings → Accessibility → Display & Text Size → Larger Text). Scroll each sheet to its end.
  - *Expected:* every word is whole, nothing is cut by the sheet's bar or its lower edge, and nothing is too faint to read.
  - The Simulator can't settle this: on iPadOS 27.0 Xcode's accessibility audit raises flags there that name no place on the screen (TEST_MATRIX, 2026-12-10, "The sheet audits").
- **Translate Page on the device (iOS 18 or later).** The Simulator can't show this: it reports every language pair as unsupported (TEST_MATRIX, QA, 2026-12-04). The Mac app (macOS 15 or later) can show it too.
  1. Open a document with English text, open the title menu and choose **Translate Page**.
     *Expected:* PaperTack's own Translate Page screen, with From set to English (detected) and To set to your language, or French if that is English. Never Apple's own translation sheet.
  2. If the languages aren't on the device yet, the screen says a download is needed and offers **Download**. Tap it.
     *Expected:* the system's language download prompt. Once it is done, the page's translation appears on the screen, with nothing shown as translated before.
  3. With the languages downloaded, turn on Airplane Mode and translate the page again.
     *Expected:* it still translates. The translation is made on the device.
  4. Choose a To language the device doesn't offer, if there is one.
     *Expected:* "This device can't translate between these languages", not an empty result.
  - *Record* which of the states you saw: ready, a download needed, downloading, translated, not available.
- **Key Details' Add to Contacts and Add to Calendar on the Mac (sandboxed).** PaperTack writes a `.vcf` or `.ics` file and hands it to Contacts or Calendar. The privacy page promises the person chooses whether to add it, which only these two apps' own prompts can show. The release engineer checked the hand-over from a sandboxed build on 2026-12-05 (TEST_MATRIX "The Mac's Add to Contacts and Add to Calendar in the sandbox"), but not the prompts.
  - **Before:** use a test contact and a test calendar entry you're happy to delete afterwards. In TextEdit, make a file with these four lines, then choose File → Export as PDF… and name it `Invoice.pdf`:
    `Invoice 2041` / `Northwind Joinery` / `Date: 15 January 2027` / `Total 120.00`
    Make a second file, `Card.pdf`, with: `Maya Okafor` / `Fieldstone Design` / `maya@example.com` / `+1 555 0100`.
  - **Build and open** a sandboxed debug build:
    ```bash
    ./scripts/build-mac-app.sh --sandbox
    ```
    Then open the `PaperTack.app` path it prints, with a throwaway library and the test model (Apple Intelligence is off on this Mac):
    ```bash
    open -n "<the path it printed>" --args -PaperTackDebugTemporaryLibrary 5E0C3B1A-7D2F-4C8E-9A61-3F4B2D7C9E10 -PaperTackDebugSkipWelcome YES -PaperTackDebugAI fake
    ```
  1. Import `Card.pdf` (drop it on the window), open it, open the title menu, choose **Key Details**, then **Add to Contacts**.
     *Expected:* Contacts opens and **asks** before adding Maya Okafor (an import confirmation or a new card to save). Nothing is added until you confirm. Confirm, then delete the card.
  2. The same with `Invoice.pdf` and **Add to Calendar**.
     *Expected:* Calendar opens and **asks** before adding "Payment due: Invoice 2041" on 15 January 2027 (choose a calendar, or OK and Cancel). Confirm, then delete the event.
  3. **If either app adds the item without asking, stop and tell the PM:** the privacy page's wording depends on this.
  4. Quit PaperTack. In Finder, Go → Go to Folder… `~/Library/Containers/com.example.papertack.dev/Data/tmp/`.
     *Expected:* a `KeyDetails-…` folder for each add. PaperTack keeps each for an hour, while Contacts or Calendar may still be reading it, then removes it at the next Add or launch (since the fix after `abad274`). Open PaperTack again more than an hour later: the folders are gone.
  - *Record:* what each app showed, whether it asked, and whether the `KeyDetails-…` folders were gone after an hour and a relaunch.
