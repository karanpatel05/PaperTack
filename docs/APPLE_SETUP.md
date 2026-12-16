# Apple setup still required

Everything here is manual, and it all needs your Apple Developer account. Claude can't do these steps and doesn't do them on your behalf. Nothing has been registered, purchased or uploaded.

## 0. This Mac

1. Finish installing Xcode. Xcode 27.1 is in `/Applications`.
2. Accept the license and run first-launch setup. Both need your admin password:
   ```bash
   sudo xcodebuild -license accept
   ```
   ```bash
   sudo xcodebuild -runFirstLaunch
   ```
3. Check that Xcode is selected: `xcode-select -p` should print `/Applications/Xcode.app/Contents/Developer`.
4. Install an iOS Simulator runtime: Xcode > Settings > Components.
5. Install XcodeGen, then generate the project:
   ```bash
   brew install xcodegen
   ```
   ```bash
   xcodegen generate
   ```

## 1. Identity

- Pick the real bundle identifier, for example `com.yourcompany.papertack`. iOS and macOS **must use the same one** for universal purchase.
- Create `Config/Signing.local.xcconfig` (it's git-ignored) with:
  ```
  PAPERTACK_BUNDLE_ID = com.yourcompany.papertack
  PAPERTACK_TEAM_ID = ABCDE12345
  ```
- Certificates, Identifiers & Profiles: register the App ID with these capabilities:
  - **iCloud** (CloudKit), once M2 starts
  - **In-App Purchase**
- Confirm the product name "PaperTack" is available and cleared. It's a placeholder.

## 2. iCloud / CloudKit (M2)

The code is in place and iCloud is **off in every build until these steps are done**. Until then the app has no
iCloud entitlement, never creates a `CKContainer`, and Settings says sync is not available in this build.

**In the developer portal (or Xcode → Signing & Capabilities), once:**

1. Certificates, Identifiers & Profiles → Identifiers → **iCloud Containers** → add `iCloud.<bundle id>`. With the
   bundle ID chosen on 2026-12-11 (set in the git-ignored `Config/Signing.local.xcconfig`), that is `iCloud.` followed by that bundle ID. Container IDs cannot be deleted
   or renamed, so use the real bundle ID before doing this for a release.
2. On the **App ID** for the bundle ID, enable **iCloud** (CloudKit, with that container ticked) and **Push
   Notifications**. iOS and macOS share the bundle ID, so this is one App ID.
3. Let Xcode regenerate the provisioning profiles (automatic signing does it the first time each target is built
   from the Xcode UI, or `xcodebuild -allowProvisioningUpdates`).

**In this repository:** add three lines to `Config/Signing.local.xcconfig` (git-ignored), then `xcodegen generate`:

```
PAPERTACK_ICLOUD_CONTAINER = iCloud.$(PAPERTACK_BUNDLE_ID)
PAPERTACK_IOS_ENTITLEMENTS = Apps/iOS/PaperTack.iCloud.entitlements
PAPERTACK_MAC_ENTITLEMENTS = Apps/Mac/PaperTack.iCloud.entitlements
```

That gives both apps `icloud-services = CloudKit`, the container, `aps-environment` (silent pushes), and on the Mac
`network.client`. `UIBackgroundModes = remote-notification` is already in the iOS Info.plist.

**The schema.**
- **Production makes nothing on a save.** Unlike Development, it never creates a record type or a field when the app saves one. A record whose type or field Production lacks is refused for every TestFlight and App Store reader. That record stays on the device, and sync says it needs attention.
- **A deploy is permanent.** Afterwards, a type or field can't be removed or renamed, and a field's kind and encryption can't change. Deploying copies the record types, fields and indexes, never the records, and each later deploy only adds ([Apple: Deploying an iCloud Container's Schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema), read 2026-12-12).
- **So Development must hold every type and every field, exactly as the app writes them, before the deploy.**

**What the app writes** (`CloudSchema`, in `Sources/PaperTackSync/CloudRecordMapper.swift`):
- **Nine record types, with 79 fields in all** (core engineer 2's count):
  - `Folder`, `Item`, `Page`, `PageObject`, `Signature`, `Recording`, `WebBookmark` and `WebVisit`, in zone `PaperTackLibrary`;
  - `Original`, in zone `PaperTackOriginals`.
- **No indexes:** the app never queries.
- **Encrypted fields:** `name`, `payload`, `strokes`, `fileName`, `assetName`, `link`, `docTitle`, `docAuthor`, `docSubject`, `docKeywords`, `pageURL` and `pageTitle`.
- **Dates are stored as numbers** (DOUBLE), not as timestamps.
- **No `Flashcard` type.** Flashcards were removed on 2026-12-04, before any deploy. A Development schema from an earlier build may still have one; the reset below removes it.

**Making one of everything by hand is not enough.** Some fields are filled only rarely:
- a mark or a signature over 200 KB, which travels as a file (`payloadFile`, `strokesFile`);
- a document's description;
- a mark's link;
- a folder inside a folder.

The sync lab's `test27_schemaSeed` fills them all:
1. It saves one record of each type, with every field set, built by the app's own code, into a throwaway zone.
2. It then deletes that zone.

The types and fields stay in the schema after their records go. The seed is `test27_schemaSeed` in the sync lab's `Apps/Mac/SyncLabTests/RealCloudSyncTests.swift`. `Sources/PaperTackSync/CloudSchemaSeed.swift` builds the records it saves (`34d9bb8`, not yet run).

**Production, step by step** (the PM's decisions of 2026-12-12). App Store and TestFlight builds use Production, which starts **empty**: nothing syncs for real readers until the schema is deployed. Every step is yours. Claude never deploys, and runs the seed only on your word.

**Where it stands (2026-12-14):**
- **Steps 1 to 3 are done** (`ccf034e`).
  - The owner turned sync off on the iPad and the iPhone, and reset Development.
  - The seed ran at 12:11. It saved eleven records, each ": saved", then reported its zone "GONE". That made all nine types and 79 fields.
  - A look-only listing afterwards showed only `_defaultZone` and no subscriptions.
- **Step 4** (the optional `cktool` export) was not run.
- **Step 5 is done: the owner deployed the schema to Production.** Before clicking Deploy, the owner pasted the Diff View. The PM checked it line by line against `CloudSchema.fields`, `doubleFields` and `encryptedFields`:
  - nine types and 79 fields;
  - all twelve encrypted names marked ENCRYPTED;
  - no `Flashcard`.

  Two kinds of extra came with it, both harmless:
  - **Indexes on the unencrypted fields:** CloudKit adds them by itself. The app never queries, so they go unused and can be removed later.
  - **The public database's default grants:** the app doesn't use them, because it uses the private database.
- **Step 6 is done.** Production → Record Types shows the nine types, plus Apple's own `Users`. Each count is the app's fields plus six system fields:
  - Folder 12, Item 25, Original 8;
  - Page 22, PageObject 18, Recording 15;
  - Signature 12, WebBookmark 11, WebVisit 10.
- **Step 7 has the owner's go and is in progress.** Asked "Should I start TestFlight now, or keep it on hold?", the owner answered "Start TestFlight" (2026-12-14).
  - The release engineer is building the first internal-only TestFlight build of iOS and macOS. Nothing goes to App Review, and there are no external testers.
  - Script 3 runs on two devices once the build is installed.

1. **Sync off:** turn off Settings → iCloud Sync → Sync with iCloud on every device running a build from Xcode.
2. **Reset Development.**
   - CloudKit Console → CloudKit Database → the app's container → **Reset Environment** (on the left) → read the warning, tick the box → **Reset**.
   - With nothing yet in Production, this deletes every Development record and every record type, including a leftover `Flashcard`. Apple: if your schema isn't in production, resetting "also deletes all record types".
   - Production is not touched.
3. **The seed:** on your word, Claude runs `test27_schemaSeed` on the Mac. Its log prints one line per record ending ": saved", for eleven records: one of each type, plus a second mark and a second signature with text over 200 KB. Then it says the throwaway zone is "GONE".
4. **Optional, the exact check.**
   - Make a CloudKit management token in the Console.
   - In your own Terminal, run `xcrun cktool save-token --type management`.
   - Then run `xcrun cktool export-schema --team-id <Team ID> --container-id <container> --environment development --output-file <file>`. The Team ID (`PAPERTACK_TEAM_ID`) and the container (`PAPERTACK_ICLOUD_CONTAINER`, which is `iCloud.` followed by the bundle ID) are both in `Config/Signing.local.xcconfig`.
   - Claude compares the file with the app's list. The file holds the schema, no records.
5. **Deploy:** CloudKit Console → **Deploy Schema Changes…** → read the list → **Deploy**. This cannot be undone. As far as the team knows, the Console deploys every pending Development change together, with no way to leave one out.
6. **Check Production:** Production → Schema → Record Types should show the nine types and their fields. For the exact check, export Production the same way (`--environment production`), and Claude compares it with Development's export.
7. **TestFlight:** run Script 3 (`docs/DEVICE_TEST_SCRIPTS.md`) on two devices, each with Pro or the free trial. If anything stays on "Sync needs attention", Production → **Logs** in the Console names the refused type and field.

**Later releases.** A new record type or field must be in Development, and deployed to Production, before the build that writes it reaches TestFlight.

**After the reset.** A build from Xcode can turn sync on again later. It then sends its library again, into Development.

**Testing** needs at least two devices (or a device and a Mac) signed in to the same Apple Account, each running a
build with the three lines above. The two-device checklist is in TEST_MATRIX.

## 3. App Store Connect (M5)

- Create the app records for iOS and macOS under the same bundle ID (universal purchase).
- Create **one subscription group** containing two auto-renewable subscriptions: Pro Monthly and Pro Annual. Their product IDs are `papertack.pro.monthly` and `papertack.pro.yearly` (the owner's, made in App Store Connect); the code reads them from `Sources/PaperTackUI/Resources/Subscriptions.plist`, never hard-coded.
- Prices:
  - **The US prices are the base:** US $0.99 a month and US $7.99 a year (owner, 2026-12-02).
  - **Every other storefront takes Apple's equivalent of them** (owner, 2026-12-10: "pricing in all countires will be USD equivalent"). No storefront gets a price set by hand; the brief's CA$5.49 / CA$34.99 are dropped.
  - The local StoreKit test file `Tests/Fixtures/PaperTack.storekit` uses the same US prices.

  | Plan | United States (base) | Every other storefront |
  |---|---|---|
  | Monthly | $0.99 | Apple's equivalent of US $0.99 |
  | Annual | $7.99 | Apple's equivalent of US $7.99 |
  | Introductory offer | A 3-day free trial for new subscribers (owner, 2026-12-15) | The same 3 days |

  **Setting it in App Store Connect.** Do this for each of the two subscriptions (Apple's help: [Manage pricing for auto-renewable subscriptions](https://developer.apple.com/help/app-store-connect/manage-subscriptions/manage-pricing-for-auto-renewable-subscriptions/), read 2026-12-10):
  1. Apps → PaperTack → **Subscriptions** in the sidebar → the subscription group → the subscription.
  2. Under **Subscription Prices**, click **Add Subscription Price**.
  3. Choose **United States** as the country or region and the US price, then click **Next**. App Store Connect proposes comparable prices for every other storefront, taking taxes and exchange rates into account.
  4. Keep those proposed prices: don't set a different price for any storefront. Click **Next**, then **Confirm**.

  No Canadian or other figure is written here, because Apple sets it.

  **Later exchange-rate or tax changes don't move these prices.** Apple doesn't re-price auto-renewable subscriptions for tax changes or exchange-rate movements: its automatic adjustments "exclude auto-renewable subscriptions" (same page). So the other storefronts keep the equivalents worked out when the price was set. To bring them back in line with the US price, change the subscription's price again from the US price.
  - A price decrease applies to existing subscribers automatically.
  - A price increase above Apple's thresholds needs their consent ([Auto-renewable subscription price increase thresholds](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/auto-renewable-subscription-price-increase-thresholds/)).

  **The introductory offer: 3 days free** (owner, 2026-12-15: "i added for three days", then "3 days" to the PM's "3 days or 1 week?"; it was a week from 2026-12-10).
  - Both plans start with 3 free days for new subscribers, in every storefront where the app is sold. The owner has set it in App Store Connect.
  - The brief's US$19.99 first year is dropped for good.
  - **The app describes this offer.** Since `2370e2f` (build 5) the paywall reads the App Store's free trial at its own length: "Start 3-day free trial" and "3 days free, then …", only when StoreKit says the person is eligible (`SubscriptionStore`: `FreeTrial`, `isEligibleForIntroOffer`; `docs/PRO_SUBSCRIPTIONS.md`). The local StoreKit test file has the same 3 days free (`P3D`) on both plans, since `2370e2f`.

  **Setting up the free trial in App Store Connect.** Do this for each of the two subscriptions (Apple's help: [Set up introductory offers for auto-renewable subscriptions](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions), read 2026-12-10):
  1. Apps → PaperTack → **Subscriptions** → the subscription group → the subscription.
  2. Under **Subscription Prices**, open the subscription's pricing and choose **Set up Introductory Offer**.
  3. **Countries or regions:** choose the same ones as the app (section 7). Click **Next**.
  4. **Start and end dates:**
     - Start today to begin at once.
     - If an end date is asked for, choose one well ahead, and set up the next offer before it passes. Each storefront can hold one current and one future introductory offer.

     Click **Next**.
  5. **Offer type:** **Free**. **Duration:** **3 Days**. Click **Next**, then **Confirm**.

  An introductory offer can't be edited once it exists: to change one, delete it and set it up again. A new offer that overlaps an existing one replaces it.

  **Who gets it.** Apple lets each customer "redeem one introductory offer per subscription group" ([Apple: auto-renewable subscriptions](https://developer.apple.com/app-store/subscriptions/)). Monthly and yearly are in one group, so a person gets the free trial once, on either plan. The app asks StoreKit (`isEligibleForIntroOffer`) and shows the trial only when it applies.

  **What the paywall must show** (same page): how long the free trial lasts, and the full renewal price, shown clearly. The App Store's purchase sheet shows both, and the app's own line gives the same length ("3 days free, then [price]", since `2370e2f`).

- Localize the subscription display names and descriptions in English, French and Spanish.
- **Keep the iPhone and iPad app off Apple silicon Macs.** There is a native Mac app, and the iPad build would show ads on a Mac.
  - The setting is under Pricing and Availability → "iPhone and iPad Apps on Apple Silicon Mac" → "Make this app available" ([Apple](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon)).
  - Apple's help says that with a macOS app under the same bundle ID you "won't have the option to offer the iOS app", and the macOS app replaces it on the Mac App Store. So once the Mac app is in the same record, the choice is made for you.
  - Until then, for example if the iOS app goes live first, make sure "Make this app available" is cleared.
  - Apple's page doesn't say whether the box starts ticked; check it.
- Create Sandbox testers. For StoreKit local testing, a `.storekit` file will be added in M5.
- Paid Apps agreement, tax and banking: done by you in App Store Connect.

## 4. Pages that must exist before release

These are real URLs you host. The app won't ship placeholder links:

- Support page
- Privacy policy
- Terms of use, or Apple's standard EULA
- A private feedback channel, such as an email address or form

### Hosting (owner, 2026-12-15: "Yes, use Vercel"; GitHub Pages from 2026-12-04, now a fallback)

- **Vercel serves the `website/` folder, deployed from the repository.** These are the addresses to give out:
  - landing page: https://papertack-website.vercel.app/
  - privacy policy: https://papertack-website.vercel.app/privacy.html
  - terms of use: https://papertack-website.vercel.app/terms.html
  - support: https://papertack-website.vercel.app/support.html
- **GitHub Pages stays up as a fallback** (the `gh-pages` branch, built from `website/`, at https://karanpatel05.github.io/PaperTack/). TestFlight builds 1 to 4 link there. It is no longer the address to give out.
- **Google Search.** Google verified the [Vercel URL-prefix property](https://search.google.com/search-console?resource_id=https%3A%2F%2Fpapertack-website.vercel.app%2F) on December 16, 2026. Keep `website/googlebebe334fc68f283e.html` unchanged at the site root so Google can recheck ownership. Leave it out of the sitemap.
  - The home and support pages specify their Vercel URLs as canonical, including when copied to GitHub Pages. `website/robots.txt` points to `website/sitemap.xml`. Keep the sitemap in sync with the pages intended for search.
- The privacy and terms pages retain `noindex` and the standard wording the owner chose on 2026-12-10. No lawyer has reviewed them (`docs/RELEASE_CHECKLIST.md`). The privacy, terms and support URLs go into the following places.
  - `Sources/PaperTackUI/Resources/Subscriptions.plist` (`PrivacyURL`, `TermsURL`, `SupportURL`; the app accepts only `https` addresses). They point to the Vercel addresses since `a7bdd56` (build 5);
  - App Store Connect (Privacy Policy URL, Support URL, Marketing URL).
- **`app-ads.txt` now sits at the site's root.**
  - **Where AdMob looks:** Google's crawler takes the host of the developer website and looks for `https://<host>/app-ads.txt`. For the App Store, the developer website is the listing's Marketing URL ([Google: app-ads.txt](https://support.google.com/admob/answer/9363762), read 2026-12-15). With the Marketing URL set to https://papertack-website.vercel.app, that is https://papertack-website.vercel.app/app-ads.txt.
  - **Why GitHub Pages couldn't:** its project address had a different root, `karanpatel05.github.io`, which belongs to another repository. That was the old "needs a root domain" gap.
  - **The file:** `website/app-ads.txt` (`a7bdd56`) holds the line AdMob shows for the account's publisher ID, and Vercel serves it at the root once pushed. Publish it before linking the App Store listing in AdMob, which crawls the file within about a day.

### Turning on purchases and the Free/Pro boundary

- **The product IDs and the pages are in** (`ee2e9c8`, 2026-12-12): `Sources/PaperTackUI/Resources/Subscriptions.plist` has `papertack.pro.monthly` and `papertack.pro.yearly`, and the three `https` addresses listed above.
- **A Release build always reads it,** so the Free/Pro boundary is on in every Release, TestFlight and App Store build (`SubscriptionStore.enforcesProBoundary`, `allows(_:)`), and turning iCloud sync on there needs Pro. The boundary does not wait for the App Store's plans: where they don't load (offline at first launch, a StoreKit error), a free reader's Pro features stay locked, nothing can be bought, and no ads show; the paywall says "Subscriptions are unavailable right now. You can continue with Free.", with Retry.
- **A Debug build sells nothing unless asked** (the PM, 2026-12-11). With no argument it has no products: every feature is open, no export carries the PaperTack mark, no ads show, and the UI tests run as before. Two Debug-only arguments change that:
  - `-PaperTackDebugRealProducts YES` reads the real plist, for a sandbox try on a device (`docs/DEVICE_TEST_SCRIPTS.md`, Script 5);
  - `-PaperTackDebugProProducts id1,id2` uses Xcode's local test products (the `PaperTack-Subscriptions` scheme).
- **IDs without the legal pages are refused.** `SubscriptionConfiguration.read(plist:)` accepts product IDs only with both the privacy and terms pages (`https`, no placeholder host). A build whose plist it refuses sells nothing and locks nothing. Change the IDs and the pages together all the same.
- **Still to do:** check the boundary in a Release build (`docs/RELEASE_CHECKLIST.md`).

## 5. Release-time declarations

- App Privacy questionnaire in App Store Connect. `Apps/Shared/PrivacyInfo.xcprivacy` covers PaperTack's own code. It lists no tracking and no collected data. Its required reasons are file timestamps (C617.1, files in the app container), system boot time (35F9.1, for timing events inside the app), disk space (E174.1, room to write, with an answer the person sees) and UserDefaults (CA92.1). On iOS the tracking is Google's SDK's, declared in its own manifest; the manifest's comment and `docs/APP_PRIVACY_ANSWERS.md` say why this one stays false. `PrivacyManifestTests` fails if the source starts calling a required-reason API in a category the manifest leaves out, or stops using one it declares. It can't choose the reason or keep up with additions to Apple's list, so re-check both against Apple's current list before submission.
- Export compliance (`ITSAppUsesNonExemptEncryption`). PaperTack's own code uses only the OS's encryption, but the iOS app links Google's ad SDK, which carries its own. The two apps may need different answers, and the iOS app may need a French declaration. See section 7, item 5.
- Age rating and content descriptions.

## 6. The Mac app: signing, TestFlight and notarization

**Checked on 2026-12-04** (TEST_MATRIX "The Mac app as it would ship"). `PaperTack-macOS` archives in Release from the Xcode project with no warnings. The archive is a universal (arm64 and x86_64) app with Hardened Runtime on, App Sandbox on, and exactly the entitlements its features need:

| Entitlement | What needs it |
|---|---|
| `com.apple.security.app-sandbox` | App Sandbox, required for the Mac App Store |
| `com.apple.security.files.user-selected.read-write` | Import, export, and Automatic Backup's folder |
| `com.apple.security.network.client` | The web browser and Import → Web Page… |
| `com.apple.security.network.server` | Wi-Fi Transfer |
| `com.apple.security.print` | Print |
| `com.apple.security.device.audio-input` | Record Audio |

- **Nothing else is needed.** No camera: the Mac never captures. No Photos access: the picker runs outside the app. No Downloads folder: web downloads go into the library. No Bonjour key: Wi-Fi Transfer shows its address.
- **No app-scope bookmark entitlement.** A sandboxed app with only user-selected access kept a picked folder across relaunches with a security-scoped bookmark, checked on macOS 26.6.2. So Automatic Backup needs nothing more.
- **No Hardened Runtime exceptions.** The microphone entitlement covers both the sandbox and the runtime. Every Swift package is linked into the app, so there are no frameworks of other teams to load.
- **iCloud on.** The build uses `Apps/Mac/PaperTack.iCloud.entitlements`, which adds CloudKit, the container and push notifications. `EntitlementsTests` checks both files.
- **What was not tested.** The archive was signed to run locally (ad hoc), because only you hold the distribution certificates. A build with iCloud on can't be signed without your development certificate and profile. Xcode refuses: "entitlements that require signing with a development certificate".

**Keep builds off the Desktop.** iCloud re-tags app bundles after signing, which breaks the signature (`codesign --verify` fails). Archive into Xcode's default archive folder (`~/Library/Developer/Xcode/Archives`) or under `~/Library/Caches`, never inside this checkout.

### 6a. Mac App Store and TestFlight (the first release)

App Store and TestFlight builds are **not notarized by you**: Apple checks them when they are uploaded. Notarization (6b) is only for a copy you hand out yourself.

1. **Identity.** `Config/Signing.local.xcconfig` holds the real `PAPERTACK_BUNDLE_ID` and `PAPERTACK_TEAM_ID` (section 1). Use the same bundle ID as iOS, which makes it one universal purchase. If sync ships in this release, add the three iCloud lines from section 2 and run `xcodegen generate`.
2. **Certificates.** Xcode → Settings → Accounts → your team → Manage Certificates. Add **Apple Distribution** and **Mac Installer Distribution** if they aren't there. Or let Xcode's automatic signing create them at upload.
3. **App record.** In App Store Connect, add the macOS platform to the same app record as iOS (section 3).
4. **Version.** Raise `CURRENT_PROJECT_VERSION` in `project.yml` for every upload, and `MARKETING_VERSION` for every release. Then run `xcodegen generate`.
5. **Export compliance.** Add `ITSAppUsesNonExemptEncryption` to `Apps/Mac/Info.plist` and `Apps/iOS/Info.plist` once you have made the declaration (section 5). It is `NO` if the app uses only the system's encryption. Then App Store Connect doesn't ask again for each build.
6. **Archive.** In Xcode, choose the scheme `PaperTack-macOS` and the destination "Any Mac", then Product → Archive. The archive action uses Release. The same from Terminal:
   ```bash
   xcodebuild archive -project PaperTack.xcodeproj -scheme PaperTack-macOS -destination 'generic/platform=macOS' -archivePath ~/Library/Developer/Xcode/Archives/PaperTack-macOS.xcarchive -allowProvisioningUpdates
   ```
7. **Check the signature** before you upload. `codesign -dv` should show `flags=0x10000(runtime)` and your Team ID. `--verify` should say "valid on disk" and "satisfies its Designated Requirement":
   ```bash
   codesign -dv --verbose=4 ~/Library/Developer/Xcode/Archives/PaperTack-macOS.xcarchive/Products/Applications/PaperTack.app
   ```
   ```bash
   codesign --verify --strict --deep -vvv ~/Library/Developer/Xcode/Archives/PaperTack-macOS.xcarchive/Products/Applications/PaperTack.app
   ```
   ```bash
   codesign -d --entitlements - ~/Library/Developer/Xcode/Archives/PaperTack-macOS.xcarchive/Products/Applications/PaperTack.app
   ```
   The entitlements must be the six in the table above, plus the iCloud ones if sync is on. Xcode also adds your application and team identifiers.
8. **Upload.** In Organizer (Window → Organizer), select the archive, then Distribute App → App Store Connect → Upload. App Store Connect processes the build. When it's done, add it to a TestFlight group. Mac testers install it with the TestFlight app for Mac.

### 6b. Outside the App Store: Developer ID and notarization (only for a direct download)

Skip this unless you also want people to download the Mac app from your website.

1. **Certificate.** Create a **Developer ID Application** certificate: Certificates, Identifiers & Profiles → Certificates → +, or Xcode → Settings → Accounts → Manage Certificates. The Account Holder can always create it; an Admin can only if given access to cloud-managed Developer ID certificates. With iCloud on, a Developer ID build also needs a Developer ID provisioning profile that includes the container.
2. **Archive** as in 6a, step 6. In Organizer, choose Distribute App → Direct Distribution. Xcode signs with Developer ID, uploads the app to Apple's notary service, and staples the ticket once it is accepted. Export the notarized app.
3. **Or from Terminal**, after exporting a Developer ID–signed app to a folder named `export`:
   - Store your notary credentials once. The password is an app-specific password from account.apple.com.
     ```bash
     xcrun notarytool store-credentials papertack-notary --apple-id <your Apple ID> --team-id <your Team ID>
     ```
   - Zip the app:
     ```bash
     ditto -c -k --keepParent export/PaperTack.app PaperTack.zip
     ```
   - Submit it and wait for the answer:
     ```bash
     xcrun notarytool submit PaperTack.zip --keychain-profile papertack-notary --wait
     ```
   - If it says "Invalid", read the log it names:
     ```bash
     xcrun notarytool log <submission id> --keychain-profile papertack-notary
     ```
   - Staple the ticket to the app:
     ```bash
     xcrun stapler staple export/PaperTack.app
     ```
4. **Check it as Gatekeeper will.** It should say "accepted" and "source=Notarized Developer ID". Today's ad-hoc archive says "rejected", as expected.
   ```bash
   spctl --assess --type execute -vvv export/PaperTack.app
   ```
5. **The sandbox container.** A Developer ID build and the App Store build with the same bundle ID share one sandbox container, and so one library on that Mac.

## 7. Selling in every country except Europe

Owner, 2026-12-10: "Every country", then the same night: **not the EU and EEA, the UK or Switzerland at launch**. The app is offered in every other country or region the App Store serves. It is in English, French and Spanish, and in English where a device uses another language.

Checked against Apple's and Google's own pages on 2026-12-10. Each item says what to do and what happens if it isn't done. Where a storefront needs paperwork you don't have, leave that storefront out: the rest are unaffected.

1. **Availability: every country or region except 31 in Europe.**
   - **Do:** in App Store Connect, go to Apps → PaperTack → Pricing and Availability → App Availability → Set Up Availability. Choose the countries or regions yourself rather than **All Countries or Regions**. This needs the Account Holder, Admin or App Manager role, and must be done before submitting for review ([Manage availability](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store)).
   - **Leave out the 27 EU countries (Austria, Belgium, Bulgaria, Croatia, Cyprus, Czechia, Denmark, Estonia, Finland, France, Germany, Greece, Hungary, Ireland, Italy, Latvia, Lithuania, Luxembourg, Malta, Netherlands, Poland, Portugal, Romania, Slovakia, Slovenia, Spain and Sweden), Iceland and Norway (the rest of the EEA; Liechtenstein has no storefront of its own in Apple's list), the United Kingdom and Switzerland: 31 storefronts.** That leaves 144 of Apple's 175. Check the names against the list in App Store Connect.
   - **Note:** "All Countries or Regions" also covers new countries Apple adds. With your own selection, check after Apple adds one. Afterwards, check each storefront's status under App Availability → Manage: a storefront can refuse an app for legal or regulatory reasons.
   - **If not done:** the app isn't on those storefronts.

2. **Subscriptions: availability is set separately.**
   - **Do:** give each of the two subscriptions the same countries or regions as the app ([subscription availability](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-availability-for-an-auto-renewable-subscription/)). Apple doesn't say whether a subscription follows countries it adds later, so check after Apple adds one. Only the Account Holder can remove a country from a subscription.
   - **If not done:** where Pro isn't offered, nobody can buy it. The app then shows no ads there either: since `650d959`, no ad is requested until the App Store has offered Pro's plans in that run of the app (`Ads.seesAds`, `ProOffer`).

3. **European Union: trader status (Digital Services Act). Needed before the EU is added, not for this launch.**
   - **Do, when the EU is added:** go to Business → Agreements → Compliance → Digital Services Act; this needs the Account Holder or Admin. Decide, with a lawyer if needed, whether you are a trader ([Apple: DSA trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements)). Apple's factors include earning from a paid or ad-sponsored app and being registered for VAT; an app with ads and subscriptions fits them.
   - **What a trader gives:**
     - an individual: an address or P.O. box, a phone number and an email, "for display on your App Store product pages" in all 27 EU countries;
     - an organisation: the address on its D-U-N-S record is shown, plus a phone number and an email;
     - every trader: payment account details, and a statement that the products comply with EU law.

     Apple checks the email and phone with codes and asks for a document proving the name and address.
   - **Before you choose a trader address:** as an individual, your address and phone number become public on every EU product page. Consider a business address or a P.O. box.
   - **A non-trader** is shown to EU customers as one whose consumer-protection rights don't apply.
   - **If not done:** since 17 February 2025, Apple removes apps with no status from the App Store in the EU ([Apple news, 18 Feb 2025](https://developer.apple.com/news/?id=6agg0lja)). While the EU storefronts are left out (item 1), it doesn't arise.

4. **China mainland: ICP filing and compliance declarations.** All of this is on the App Compliance page ([China mainland compliance](https://developer.apple.com/help/app-store-connect/manage-compliance-information/view-china-mainland-compliance-information)).
   - **Do:** two things.
     - Enter an **ICP Filing Number** from China's Ministry of Industry and Information Technology. Apple says MIIT "requires that some apps possess" one, without saying which.
     - Complete the **China mainland compliance declarations**, which every app needs. One asks about AI-generated content: services "such as AI chatbots" need an approved model or algorithm filing number, unless the features are disabled or geoblocked in China mainland. Apple doesn't say whether on-device Apple Intelligence features such as Summarize and Ask count. Apple Intelligence doesn't currently work on devices bought in China mainland ([Apple support](https://support.apple.com/en-us/121115)). Some declarations are written for China-based developers: the company ID (USCI), and tax reporting under State Council Decree 810.

     Existing apps have until 31 January 2027.
   - **If not done:** the app isn't available in China mainland and everywhere else is unaffected. If you don't have an ICP filing, or can't answer the AI declaration, leave China mainland out of availability (item 1).

5. **Export compliance, and France.** Every build answers Apple's encryption questions ([Apple: export compliance overview](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance)).
   - **What the app's own code does:**
     - It password-protects exported PDFs with Apple's PDFKit (AES from the OS).
     - It uses HTTPS through the OS.
     - It has no encryption of its own: SHA-256 only fingerprints files, and signature checks use Apple's Security framework.
     - Backups are plain ZIP files, not encrypted.
   - **But the iOS app links Google's ad SDK.** Its 13.13.0 binary contains Google's own encryption library (BoringSSL code for AES-GCM, ChaCha20-Poly1305 and HPKE was found in it), and Apple counts linked third-party libraries.
   - **What Apple's table says** ([encryption documentation](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption)):
     - encryption only from Apple's OS needs no documents;
     - standard algorithms not provided by the OS need a French declaration (to ANSSI) for the French store;
     - proprietary algorithms also need a CCATS.
   - **So the two apps may differ:**
     - **The Mac app** has no ad SDK and appears to use only the OS's encryption: `ITSAppUsesNonExemptEncryption` = `NO`.
     - **The iOS app** may count as "standard, not in the OS", which means `YES` ([ITSAppUsesNonExemptEncryption](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption)).
   - **With France left out (item 1):** Apple's table asks for the French declaration only for the French store, so this launch needs none. The `YES`/`NO` answer and the US filing below are still for the adviser. When France is added, the iOS app needs the declaration, and `ITSEncryptionExportComplianceCode` from Apple once it is accepted.
   - **Possibly also a US filing:** a year-end self-classification report to the US Bureau of Industry and Security, due 1 February ([BIS](https://www.bis.gov/learn-support/encryption-controls/annual-self-classification)).
   - **Do:** decide both questions with an export-compliance adviser or lawyer before the first upload. Then add the key to each app's `Info.plist`; section 6a covers the Mac.
   - **If not done:** builds show "Missing Compliance" and can't go to TestFlight or App Review. A wrong answer is the developer's liability, and Apple says so.

6. **Tax, agreements and banking.**
   - **Do:**
     - The Account Holder signs the **Paid Apps Agreement** (Business → Agreements).
     - Complete the **US tax form** that every developer needs: W-9 if US-based, otherwise W-8BEN, W-8BEN-E or W-8ECI ([Apple: tax information](https://developer.apple.com/help/app-store-connect/manage-tax-information/provide-tax-information)). If you are based in Canada, also give a GST/HST number, and a QST number in Québec; Apple's licence agreement makes GST/HST registration a condition for Canadian residents.
     - Add a bank account after the tax forms.
   - **If not done:** you can't sell, and Apple may hold proceeds until it has the tax documents.
   - **Sales tax and VAT:** Apple collects and remits them only in the storefronts listed in Exhibit B of Schedule 2 of the [Apple Developer Program License Agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), which include the US, Canada, the EU, the UK and India. Elsewhere the developer is "solely responsible" for them.
   - **Brazil** is outside that list, and Apple's texts on its indirect taxes conflict. China mainland and Uruguay carry footnotes too.
   - **Ask a tax adviser** which countries need anything from you, or leave out any you can't cover.

7. **Age rating.**
   - **Do:** complete the age-rating questions, including the two new ones (Shared Location; Dating and Relationships). Apple requires them of all apps by 12 January 2027; in Brazil they map to ratings A16 and A18 ([Apple news](https://developer.apple.com/news/?id=yxkh08us)).
   - **If not done:** a storefront with no age rating shows the app as not available there.

8. **AdMob: the European regulations message. Needed before the EEA, the UK or Switzerland are added, not for this launch.**
   - **Do, when they are added:** in AdMob, go to Privacy & messaging → Create message → **European regulations**. Choose PaperTack and the languages: English as the default, with French and Spanish as additional languages to match the app. Turn on the "Do not consent" choice, target "Countries subject to GDPR (EEA, UK, and Switzerland)", add the privacy policy URL, and Publish ([Google](https://support.google.com/admob/answer/10113207)). The app already shows the message through Google's User Messaging Platform (`Apps/iOS/Sources/GoogleAds.swift`); there is nothing to show until it is published.
   - **Meanwhile:** someone using the free app while in those countries, a traveller for example, gets Google's consent rules there. Without a published message, ads without consent are "limited ads". Only traffic from a Google-certified consent tool can get personalised ads (since 16 January 2024 in the EEA and UK, 31 July 2024 in Switzerland) ([Google](https://support.google.com/admob/answer/13554116)).
   - **A US state regulations message** (a "Do Not Sell or Share" link for 26 US states) is optional in Google's help, which leaves the legal need to you ([Google](https://support.google.com/admob/answer/10862202)). Ask the lawyer.

9. **Storefronts with their own rules that need nothing from you.**
   - **South Korea:** since 14 February 2025, a customer whose free trial or discounted offer turns into the full price must agree again within 30 days. The App Store asks them ([Apple news](https://developer.apple.com/news/?id=bo1b122z)). PaperTack's 3-day free trial is such an offer (section 3), so expect some Korean trials to end without this consent.
   - **Russia:** since 1 April 2026, purchases and renewals work only from an Apple Account balance, and a subscription ends if Apple can't bill ([Apple support](https://support.apple.com/en-us/126891)). Where the plans aren't offered, the app shows no ads (item 2).
   - **Vietnam's licence** applies to games, so not to PaperTack.
   - **Japan:** nothing needed for In-App Purchase. Apple collects consumption tax on sales by developers outside Japan.
   - **India, Indonesia and Türkiye:** no Apple page found asking non-game apps for anything extra.

10. **The privacy policy.** Apple requires a privacy policy URL for every app; it can be localised by language, not by region.
    - `website/privacy.html` carries standard wording the owner chose on 2026-12-10, with no lawyer's review, and says PaperTack isn't offered in the EEA, the UK or Switzerland.
    - The European sections are kept in `docs/PRIVACY_EUROPE_UK_SECTIONS.md`, to be reviewed by a lawyer and put back before those markets are added.
