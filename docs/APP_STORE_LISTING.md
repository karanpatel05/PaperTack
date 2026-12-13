# Listing PaperTack on the App Store

A step-by-step guide to the store page for iPhone, iPad and Mac: the pictures, the words, and every App Store Connect screen in the order you meet it. Written 2026-12-11. Nothing here has been uploaded or submitted; that needs your own go-ahead (`docs/RELEASE_CHECKLIST.md`).

**What is ready**

| Thing | Where | State |
|---|---|---|
| Listing pictures, 89 files | `docs/screenshots/appstore/listing/` | Made 2026-12-11 from the plain screenshots. Sizes checked. Captions need a native French and Spanish read. |
| Plain screenshots | `docs/screenshots/appstore/{iphone-6.9,ipad-13,mac}/` | Taken 2026-12-07 to 12-10 (`docs/screenshots/appstore/README.md`) |
| Store text in en, fr, es | Section 6 below | Draft. Lengths checked against Apple's limits. French and Spanish need a native read. |
| Review notes | `docs/APP_REVIEW_NOTES.md` | Draft, with `[OWNER]` blanks |
| App Privacy answers | `docs/APP_PRIVACY_ANSWERS.md` | Draft |
| Prices, trial, countries | `docs/APPLE_SETUP.md` §3 and §7 | Decided |
| Privacy, terms, support pages | https://karanpatel05.github.io/PaperTack/ | Live; no lawyer's review |

**What only you can do:** sign the agreements, enter tax and banking, create the records, upload the builds, and press Submit.

---

## 1. Before you open App Store Connect

Do these first. Each one blocks a later step.

1. **Agreements, tax, banking.** App Store Connect → Business → Agreements. Sign the Paid Apps Agreement, fill in the US tax form, add a bank account (`docs/APPLE_SETUP.md` §7, item 6). Without them the subscriptions can't be submitted.
2. **Bundle ID.** The same bundle ID for iOS and macOS, registered under Certificates, Identifiers & Profiles (`docs/APPLE_SETUP.md` §1). One ID for both makes it one purchase across iPhone, iPad and Mac.
3. **The three web pages are live:** privacy, terms and support (addresses in section 5).
4. **Export compliance answer** for each app, decided with an adviser (`docs/APPLE_SETUP.md` §7, item 5).
5. **A build of each app,** archived and uploaded from Xcode (`docs/APPLE_SETUP.md` §6a for the Mac; the iOS scheme is `PaperTack-iOS`). You can fill in the whole listing before the build arrives, but you can't submit without one.
6. **`Subscriptions.plist` holds the two product IDs and the three URLs** in the build you upload (`docs/APPLE_SETUP.md` §4). Done since `ee2e9c8`: a Release build made from it reads them.

## 2. Create the app record

App Store Connect → Apps → **+** → New App.

| Field | Enter |
|---|---|
| Platforms | Tick **iOS** and **macOS** (one record, both platforms) |
| Name | `PaperTack` (30 characters at most; if the name is taken, use the fallback in section 6) |
| Primary Language | English (U.S.) |
| Bundle ID | The one from step 2 above |
| SKU | Any private code, for example `papertack-001`. Customers never see it. |
| User Access | Full Access |

## 3. App Information (left sidebar, shared by every version)

| Field | Enter |
|---|---|
| Name, Subtitle | Section 6, in each language |
| Category | Primary **Productivity**. Secondary **Business** (or Utilities). |
| Content Rights | The app shows no third-party content of its own. The Web Browser shows whatever page the person opens. |
| Age Rating | Answer each question as the app is. The in-app Web Browser opens any https page, which is the "unrestricted web access" question; answering yes raises the rating. This answer is still yours to decide (`docs/APP_REVIEW_NOTES.md`). Include the two new questions (`docs/APPLE_SETUP.md` §7, item 7). |
| Privacy Policy URL | https://karanpatel05.github.io/PaperTack/privacy.html |
| License Agreement | Apple's standard agreement, unless you want your terms page to replace it. If you keep Apple's, the description still links the terms (section 6 does). |

**Add the languages.** In the language menu at the top of the page, add **French (Canada)** and **Spanish (Mexico)**. English (U.S.) stays the primary. France and Spain are outside the launch countries, so the Canadian and Mexican variants are the ones people will see (`docs/screenshots/appstore/README.md`, "Languages").

## 4. Pricing, availability, subscriptions, privacy

1. **Price.** Pricing and Availability → price **Free** (USD 0.00).
2. **Countries.** App Availability → choose countries yourself: everything except the 31 European storefronts listed in `docs/APPLE_SETUP.md` §7, item 1.
3. **iPhone and iPad app on Apple silicon Macs:** off. The Mac has its own app (`docs/APPLE_SETUP.md` §3).
4. **Subscriptions.** Sidebar → Subscriptions → create one group, **PaperTack Pro**, with two auto-renewable subscriptions. Prices, the free week and the country list are step by step in `docs/APPLE_SETUP.md` §3. For each subscription also add:
   - a display name and description in all three languages (section 6, "Subscriptions");
   - a review screenshot: one picture of the paywall, taken from the build;
   - the same countries as the app.

   The first subscriptions are submitted together with the first app version: on the version page, under In-App Purchases and Subscriptions, select both before you submit.
5. **App Privacy.** Sidebar → App Privacy → answer from `docs/APP_PRIVACY_ANSWERS.md`. The iOS and Mac answers differ, because only the iOS app has Google's ad SDK.

## 5. The version page, once for iOS and once for macOS

In the sidebar, open **iOS App 1.0**, fill it in, then do the same under **macOS App 1.0**. Switch language with the menu at the top and fill each field in all three.

### Pictures

| Slot in App Store Connect | Upload from | Pixels |
|---|---|---|
| iPhone 6.9" Display | `docs/screenshots/appstore/listing/iphone-6.9/<lang>/` | 1320 × 2868 |
| iPad 13" Display | `docs/screenshots/appstore/listing/ipad-13/<lang>/` | 2064 × 2752 |
| Mac (on the macOS version page) | `docs/screenshots/appstore/listing/mac/<lang>/` | 2880 × 1800 |

- `<lang>` is `en` for English (U.S.), `fr` for French (Canada), `es` for Spanish (Mexico).
- Apple scales the 6.9-inch set down for smaller iPhones and the 13-inch set for smaller iPads, so these two sets are all the iOS page needs.
- Each slot takes 1 to 10 pictures. **Upload in this order.** The first three show in search results, so they carry the most weight:

  | # | File | Caption (en) | Note on the picture |
  |---|---|---|---|
  | 1 | `01-home.png` | Your documents, one tap away | |
  | 2 | `03-markup.png` | Mark up with ink and highlighter | |
  | 3 | `04-notebook.png` | Take notes by hand | |
  | 4 | `05-document-tools.png` | Pages, PDF tools and export in one panel | Some tools need PaperTack Pro |
  | 5 | `07-summary.png` | Summaries that show their sources | PaperTack Pro · Needs Apple Intelligence |
  | 6 | `08-ask.png` | Ask your documents, get the page | PaperTack Pro · Needs Apple Intelligence |
  | 7 | `09-key-details.png` | Receipts read for you | PaperTack Pro · Needs Apple Intelligence |
  | 8 | `11-find-redact.png` | Find and black out names in one go | With PaperTack Pro (iPhone and iPad sets only) |
  | 9 | `02-library.png` | Every PDF and scan in one library | |
  | 10 | `06-reading.png` | Read in a clean, adjustable view | |
  | Mac | `10-translate.png` | Translate a page, on your device | Mac set, English and French only |

- After dragging the files in, drag them into this order; App Store Connect sorts by upload time, not by name.
- The notes on pictures 4 to 8 are there because App Review asks that a screenshot of something sold separately says so (guideline 2.3.2).
- **To change a caption or the look:** edit `scripts/make-listing-pictures.py` and run it again. It rebuilds every picture from the plain screenshots.

**Check before you upload** (things I could see but not fix from here):
- **The iPad's status bar reads "Thu Jan 13" in the French and Spanish pictures too.** It is the simulator's override, in English. Retake those sets with the date left out, or accept it.
- **The Mac pictures are enlarged** from 1440 × 900 window captures, because this Mac's screen is not Retina. They are slightly soft at full size. A Retina Mac would give sharp 2880 × 1800 captures.
- **The plain screenshots are from 2026-12-07 to 12-10.** Documents now scroll continuously (in progress on 2026-12-11), and anything else that changes a pictured screen before release means retaking that screen and running the script again.
- **Home shows a Templates card.** Whether templates are Free or Pro was not settled when this was written; the caption says nothing about them.

### Text fields

| Field | Limit | Enter |
|---|---|---|
| Promotional Text | 170 | Section 6. Can be changed any time without a new version. |
| Description | 4,000 | Section 6 |
| Keywords | 100 | Section 6. Commas, no spaces. |
| Support URL | | https://karanpatel05.github.io/PaperTack/support.html |
| Marketing URL | | https://karanpatel05.github.io/PaperTack/ (optional). If AdMob is to read `app-ads.txt`, this must be a site with the file at its root (`docs/APPLE_SETUP.md` §4). |
| Version | | `1.0.0`, matching `MARKETING_VERSION` in `project.yml` |
| Copyright | | `2026` followed by your legal name or company |

### Build, review information, release

1. **Build.** Click **Add Build** and choose the uploaded build. Answer the export compliance question if the `Info.plist` key isn't set.
2. **App Review Information.** Sign-in required: **No**. Contact: your name, phone and email. Notes: paste section 1 of `docs/APP_REVIEW_NOTES.md`, with its `[OWNER]` blanks filled; for the Mac, drop the lines marked "iPhone and iPad only". Attach the sample files or link them (same document, §3).
3. **Version Release.** Choose **Manually release this version**, so the iOS and Mac apps and the website can go live together on a day you pick.
4. **Phased release** is for updates; leave it off for version 1.0.

## 6. The store text

Drafts. Every block was measured against the limit beside its name. The words follow what the app does today (`docs/APP_REVIEW_NOTES.md` §2); change them if the Free and Pro split changes. **French and Spanish need a native speaker's read before they go live.**

Three things to settle before pasting:
- **iCloud sync** is not mentioned. Add a line only if the build you submit has it on.
- **Translate Page** is described as working where the system has the languages; on the simulators it could not be shown.
- The description names no price, because prices differ by country. The paywall and the store's own In-App Purchases list show them.

### English (U.S.)

**Name** (30)
```text
PaperTack
```
Fallback if the name is taken (30):
```text
PaperTack: PDF, Scan & Notes
```

**Subtitle** (30)
```text
Scan, mark up and sign PDFs
```

**Promotional Text** (170)
```text
Scan paper, mark up PDFs and keep handwritten notebooks in one library. Your documents stay on your device, with no account to create.
```

**Keywords** (100)
```text
scanner,notes,notebook,annotate,highlight,signature,ocr,handwriting,document,merge,split,redact
```

**Description** (4000)
```text
PaperTack keeps your PDFs, scans and handwritten notes together. Scan a page, import a file, then read it, mark it up, sign it and send it on. Everything is stored on your device, and there is no account to create.

SCAN AND IMPORT
• Scan paper with the camera. PaperTack finds the page's edges; you can crop, rotate and pick a filter.
• Import PDFs, pictures and other files, or send them over Wi-Fi from a computer.
• Keep everything in one library, with folders, favorites and search.

READ AND MARK UP
• Write and highlight on any page with a pen, a highlighter and an eraser.
• Find words, copy text, follow links, add bookmarks and print.
• Reading View sets a document's text in a clean view with an adjustable size.
• Translate Page translates a page on your device, in the languages your device has.

NOTEBOOKS
• Take notes by hand, with Apple Pencil on iPad.
• Start from a blank page or a ready-made template.
• Three notebooks are free.

DOCUMENT TOOLS
• Add, reorder, rotate, crop and delete pages.
• Export as PDF, JPEG or PNG, and back up your whole library.

PAPERTACK PRO
An optional subscription adds:
• Unlimited notebooks
• Text recognition, so scans can be searched
• Searchable PDF, text and Word export
• Password-protected PDFs
• Merge, split and extract pages
• Shapes, stamps and highlighting on text
• Signatures, and saving filled PDF forms
• Compress and Redact, with Find & Redact for names, places and organizations
• Export without the PaperTack mark
• No ads on iPhone and iPad

ON-DEVICE INTELLIGENCE (PRO)
On a device with Apple Intelligence:
• Summarize gives the main points of a document, each with its page.
• Ask This Document answers a question from the document's own words, with the page.
• Key Details reads a receipt, an invoice or a card and picks out values such as the total.
These run on your device; the document is not sent anywhere. They can make mistakes, so check the page.

GOOD TO KNOW
• The free version on iPhone and iPad shows ads on Home and in lists, never inside a document or the scanner. The Mac app has no ads.
• Free exports carry a small PaperTack mark.
• When a subscription ends, nothing is locked or removed. Your documents and what you made with Pro stay yours to open and export.

SUBSCRIPTION
PaperTack Pro is a monthly or yearly auto-renewing subscription, with a one-week free trial for new subscribers. Payment is charged to your Apple Account. It renews automatically unless cancelled at least 24 hours before the end of the period. Manage or cancel it in your Apple Account settings.

Terms of Use: https://karanpatel05.github.io/PaperTack/terms.html
Privacy Policy: https://karanpatel05.github.io/PaperTack/privacy.html
```

### French (Canada)

**Name** (30)
```text
PaperTack
```

**Subtitle** (30)
```text
Numérisez, annotez, signez
```

**Promotional Text** (170)
```text
Numérisez vos papiers, annotez vos PDF et gardez vos carnets manuscrits dans une seule bibliothèque. Vos documents restent sur votre appareil, sans compte à créer.
```

**Keywords** (100)
```text
pdf,scanner,notes,carnet,annoter,surligner,signature,ocr,manuscrit,document,fusionner,caviarder
```

**Description** (4000)
```text
PaperTack réunit vos PDF, vos numérisations et vos notes manuscrites. Numérisez une page, importez un fichier, puis lisez-le, annotez-le, signez-le et envoyez-le. Tout est conservé sur votre appareil, sans compte à créer.

NUMÉRISER ET IMPORTER
• Numérisez vos papiers avec l’appareil photo. PaperTack repère les bords de la page ; vous pouvez rogner, faire pivoter et choisir un filtre.
• Importez des PDF, des images et d’autres fichiers, ou envoyez-les par Wi-Fi depuis un ordinateur.
• Gardez tout dans une seule bibliothèque, avec des dossiers, des favoris et la recherche.

LIRE ET ANNOTER
• Écrivez et surlignez sur n’importe quelle page avec un stylo, un surligneur et une gomme.
• Recherchez des mots, copiez du texte, suivez les liens, ajoutez des signets et imprimez.
• La vue de lecture présente le texte d’un document dans une vue épurée, à la taille de votre choix.
• Traduire la page traduit une page sur votre appareil, dans les langues dont il dispose.

CARNETS
• Prenez des notes à la main, avec l’Apple Pencil sur iPad.
• Partez d’une page blanche ou d’un modèle prêt à l’emploi.
• Trois carnets sont gratuits.

OUTILS DU DOCUMENT
• Ajoutez, réorganisez, faites pivoter, rognez et supprimez des pages.
• Exportez en PDF, JPEG ou PNG, et sauvegardez toute votre bibliothèque.

PAPERTACK PRO
Un abonnement facultatif ajoute :
• Des carnets illimités
• La reconnaissance de texte, pour rechercher dans vos numérisations
• L’export en PDF consultable, en texte et en Word
• Les PDF protégés par mot de passe
• La fusion, la division et l’extraction de pages
• Les formes, les tampons et le surlignage du texte
• Les signatures et l’enregistrement des formulaires PDF remplis
• Compresser et Caviarder, avec Rechercher et caviarder pour les noms, les lieux et les organisations
• L’export sans la marque PaperTack
• Aucune publicité sur iPhone et iPad

INTELLIGENCE SUR L’APPAREIL (PRO)
Sur un appareil doté d’Apple Intelligence :
• Résumer donne les points essentiels d’un document, chacun avec sa page.
• Interroger le document répond à une question à partir des mots du document, avec la page.
• Informations clés lit un reçu, une facture ou une carte et en relève les valeurs, comme le total.
Tout se fait sur votre appareil ; le document n’est envoyé nulle part. Des erreurs sont possibles : vérifiez sur la page.

BON À SAVOIR
• La version gratuite sur iPhone et iPad affiche des publicités sur l’accueil et dans les listes, jamais dans un document ni dans le scanner. L’app Mac n’a aucune publicité.
• Les exports gratuits portent une petite marque PaperTack.
• Quand un abonnement prend fin, rien n’est verrouillé ni supprimé. Vos documents et ce que vous avez créé avec Pro restent à vous, à ouvrir et à exporter.

ABONNEMENT
PaperTack Pro est un abonnement mensuel ou annuel à renouvellement automatique, avec une semaine d’essai gratuit pour les nouveaux abonnés. Le paiement est porté à votre compte Apple. L’abonnement se renouvelle automatiquement, sauf s’il est annulé au moins 24 heures avant la fin de la période. Gérez-le ou annulez-le dans les réglages de votre compte Apple.

Conditions d’utilisation : https://karanpatel05.github.io/PaperTack/terms.html
Politique de confidentialité : https://karanpatel05.github.io/PaperTack/privacy.html
```

### Spanish (Mexico)

**Name** (30)
```text
PaperTack
```

**Subtitle** (30)
```text
Escanea, anota y firma PDF
```

**Promotional Text** (170)
```text
Escanea papeles, anota tus PDF y guarda tus cuadernos escritos a mano en una sola biblioteca. Tus documentos se quedan en tu dispositivo, sin crear una cuenta.
```

**Keywords** (100)
```text
escáner,notas,cuaderno,anotar,resaltar,firma,ocr,manuscrito,documento,combinar,dividir,censurar
```

**Description** (4000)
```text
PaperTack reúne tus PDF, tus escaneos y tus notas escritas a mano. Escanea una página, importa un archivo y luego léelo, anótalo, fírmalo y envíalo. Todo se guarda en tu dispositivo y no hay que crear una cuenta.

ESCANEAR E IMPORTAR
• Escanea papeles con la cámara. PaperTack encuentra los bordes de la página; puedes recortar, girar y elegir un filtro.
• Importa PDF, imágenes y otros archivos, o envíalos por Wi-Fi desde una computadora.
• Ten todo en una sola biblioteca, con carpetas, favoritos y búsqueda.

LEER Y ANOTAR
• Escribe y resalta en cualquier página con pluma, marcador y borrador.
• Busca palabras, copia texto, abre enlaces, añade marcadores e imprime.
• La vista de lectura presenta el texto de un documento en una vista limpia, con el tamaño que elijas.
• Traducir página traduce una página en tu dispositivo, en los idiomas que este tenga.

CUADERNOS
• Toma notas a mano, con Apple Pencil en el iPad.
• Empieza con una página en blanco o con una plantilla lista para usar.
• Tres cuadernos son gratis.

HERRAMIENTAS DEL DOCUMENTO
• Añade, reordena, gira, recorta y elimina páginas.
• Exporta en PDF, JPEG o PNG, y respalda toda tu biblioteca.

PAPERTACK PRO
Una suscripción opcional añade:
• Cuadernos ilimitados
• Reconocimiento de texto, para buscar en tus escaneos
• Exportación en PDF con búsqueda, texto y Word
• PDF protegidos con contraseña
• Combinar, dividir y extraer páginas
• Formas, sellos y resaltado de texto
• Firmas y guardado de formularios PDF rellenados
• Comprimir y Censurar, con Buscar y censurar para nombres, lugares y organizaciones
• Exportación sin la marca PaperTack
• Sin anuncios en iPhone y iPad

INTELIGENCIA EN EL DISPOSITIVO (PRO)
En un dispositivo con Apple Intelligence:
• Resumir da los puntos principales de un documento, cada uno con su página.
• Preguntar al documento responde una pregunta con las palabras del propio documento, con la página.
• Datos clave lee un recibo, una factura o una tarjeta y extrae valores como el total.
Todo ocurre en tu dispositivo; el documento no se envía a ningún lado. Puede cometer errores, así que comprueba la página.

BUENO SABER
• La versión gratuita en iPhone y iPad muestra anuncios en Inicio y en las listas, nunca dentro de un documento ni en el escáner. La app para Mac no tiene anuncios.
• Las exportaciones gratuitas llevan una pequeña marca PaperTack.
• Cuando termina una suscripción, nada se bloquea ni se elimina. Tus documentos y lo que hiciste con Pro siguen siendo tuyos para abrir y exportar.

SUSCRIPCIÓN
PaperTack Pro es una suscripción mensual o anual que se renueva automáticamente, con una semana de prueba gratis para nuevos suscriptores. El pago se carga a tu cuenta de Apple. Se renueva automáticamente a menos que se cancele al menos 24 horas antes del fin del periodo. Adminístrala o cancélala en la configuración de tu cuenta de Apple.

Términos de uso: https://karanpatel05.github.io/PaperTack/terms.html
Política de privacidad: https://karanpatel05.github.io/PaperTack/privacy.html
```

### Subscriptions

Group name: **PaperTack Pro**. The product IDs are `papertack.pro.monthly` and `papertack.pro.yearly`, as the owner made them and `Subscriptions.plist` has them (`docs/APPLE_SETUP.md` §3). The reference names are yours to choose.

| | Display name (30) | Description (45) |
|---|---|---|
| Monthly, en | PaperTack Pro Monthly | Every Pro tool, billed each month |
| Yearly, en | PaperTack Pro Yearly | Every Pro tool, billed once a year |
| Monthly, fr | PaperTack Pro mensuel | Tous les outils Pro, facturés chaque mois |
| Yearly, fr | PaperTack Pro annuel | Tous les outils Pro, facturés une fois l’an |
| Monthly, es | PaperTack Pro mensual | Todas las herramientas Pro, cobro mensual |
| Yearly, es | PaperTack Pro anual | Todas las herramientas Pro, cobro anual |

## 7. Submit

1. On each version page, check there is no yellow warning beside any section, and that both subscriptions are selected under In-App Purchases and Subscriptions.
2. Click **Add for Review** on the iOS version, then on the macOS version. Both go into one submission draft.
3. Click **Submit for Review**.
4. Status moves from Waiting for Review to In Review to **Pending Developer Release** (because of the manual release in section 5).
5. If App Review asks a question or rejects something, answer in the Resolution Center on the same page. A metadata rejection (words or pictures) is fixed there without a new build.
6. When both are approved, click **Release This Version** on each. The page can take up to a day to appear in every country.

## 8. After it is live

- Open the store page on an iPhone, an iPad and a Mac, in English, French and Spanish, and read it once through.
- Check each storefront's status under App Availability → Manage (`docs/APPLE_SETUP.md` §7, item 1).
- Buy the subscription once with a real account, then cancel, to see the trial wording and the price in your own storefront.
- Put the store address into the website and, when you say so, into the marketing sheet.
- Publish the Accessibility Nutrition Labels for each device (section 9). Apple publishes them only for a device whose version is live.

## 9. Accessibility Nutrition Labels

**The owner's decision (2026-12-12, "Three tested now"):**
- **Declared at launch:** three labels, Larger Text, Sufficient Contrast and Dark Interface.
- **Added later:** VoiceOver, after a hands-on VoiceOver pass.
- **Not declared:** Voice Control, Reduced Motion, Differentiate Without Color Alone, Captions and Audio Descriptions.

Below, each label is checked per device against Apple's criteria and against what `docs/TEST_MATRIX.md` records. Where the record falls short, the label stays unticked on that device until the missing check is run.

### Where and how (Apple's help, read 2026-12-12)

Sources: [Manage Accessibility Nutrition Labels](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/manage-accessibility-nutrition-labels/) and [Overview of Accessibility Nutrition Labels](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels).

1. Apps → PaperTack → sidebar **App Accessibility** → **Get Started**. This needs the Account Holder, Admin, Finance, App Manager or Marketing role.
2. While the version is still editable (Prepare for Submission), choose the devices to answer for, then **Save**. Once a version is live, Apple detects the devices itself.
3. For each device: **Add [Device] Support** → **Yes** (it supports at least one feature) → **Next** → tick the features → **Next**. The answers are saved as a draft.
4. **Publish.** Apple publishes only for a device whose version is live on the App Store, so publish after release (section 8). With several devices, confirm which ones to publish. Published answers can take up to 24 hours to show.
5. **Later changes:** App Accessibility → **Edit** beside the device → **Save** → **Publish**.
6. **Accessibility URL** (optional): a link shown on the product page on every device except Apple TV. PaperTack has no accessibility page, so leave it empty unless the owner wants one.

What Apple's overview adds:
- **Per device:** labels are answered per device, and people see the labels for the device type they view the page on (iOS, iPadOS and macOS 26 or later).
- **Common tasks:** a label means people can complete **all the common tasks** with that feature. Apple counts first launch, sign-in, purchase and settings, besides the app's own tasks.
- **Accuracy:** answers must be accurate (App Review Guideline 2.3) and kept up to date with each release.
- **Mac:** Larger Text isn't offered for Mac apps.
- **Voluntary for now:** the labels are voluntary today; Apple says they will become required for new apps and updates later.

**PaperTack's common tasks** for this check:
- first launch: the welcome, the first-launch question (`b90beab`) and "PaperTack is also on …" (`5d6c1f3`);
- scan;
- import and open a document, and read it;
- search;
- the on-device AI screens (Summarize, Ask, Key Details), where the device has Apple Intelligence;
- mark up: pen and highlighter, shapes, text, signature;
- export and share;
- Settings and Profile;
- the paywall and a purchase.

There is no sign-in. Apple's rule leaves out third-party content outside the common tasks: web pages in the browser and Google's ads. An imported PDF, a scan and a notebook's pages are the person's own content (for notebooks, the PM's ruling of 2026-12-12: see Dark Interface).

### Per device: what the record supports today

Updated 2026-12-13 from QA 3's rows of 12 and 13 December in `docs/TEST_MATRIX.md`. None of QA's rows yet gives a verdict on a label, so nothing is ticked.

**When a label is ticked** (the PM, 2026-12-13):
- **A QA verdict that names the label and the device.** A label is ticked for a device only on a QA 3 verdict that names that label and that device. While any piece is still left, the label stays unticked.
- **Code instead of a screen, where a simulator can't reach.** QA may base part of a verdict on reading the code, for what a simulator can't reach, such as the scanner's camera view, which the code keeps dark. The verdict must say which parts came from the code. Those parts go on the owner's device list.
- **Bold Text and Reduce Transparency.** They get one light pass: one boot per device, over the main screens. The rule for Sufficient Contrast stays Apple's: default contrast, or Increase Contrast where the system's colours fall short. These two settings block the label only if something gets worse with them on: text lighter, cut off or overlapping.

| Label | iPhone | iPad | Mac |
|---|---|---|---|
| Larger Text | Not yet: close (looks below) | Not yet: close (looks below) | Not offered for Mac apps |
| Sufficient Contrast | Not yet: close (runs below) | Not yet: close (runs below) | Not yet: not measured |
| Dark Interface | Not yet: close (looks below) | Not yet: close (looks below) | Not yet: no dark pass |

**Larger Text.**

Apple's criteria: text enlarges to at least 200% through the common tasks, with no overlapping and no severe truncation. iOS's AX3 size is past 200%, and AX5, which is AccessibilityXXXL, is past 300%.

Recorded at AccessibilityXXXL, in English:
- **QA 3's looks at `de50189`, on iPhone 17 Pro and iPad Pro 13-inch:** the welcome, the first-launch question, Home, search with results, Profile, and Settings scrolled to its end. Every word was whole, nothing was cut at a side, and every button could be reached.
- **Export:**
  - QA's looks found broken words in the Export bar and in the document's name; `a4e4724` fixed them (QA 3: yes, on the iPad).
  - QA then found the PaperTack mark's switch name broken on the iPad, which `8cfe171` fixes.
- **Earlier runs:**
  - the largest-size tests of `AppUITests` in QA's iPad sweep (2026-12-11);
  - signatures, on both devices (12-10);
  - the AI screens, on both devices (12-07, 12-08);
  - the library and the Files tab, the Display panel, Find & Redact, and the paywall (12-04 to 12-12).
- The audits' "Dynamic Type" flags on text in the app's own font are false: that font scales (accessibility slice 2).

Still to look at:
- **both devices:**
  - the scanner, on a device (a simulator has no camera);
  - the sync card's lines, on a device with iCloud;
  - the first-launch screen "PaperTack is also on …" (`5d6c1f3`), which came after QA's looks;
- **iPhone:** the Export sheet after `a4e4724`;
- **iPad:** QA's verdict on `8cfe171`.

**Sufficient Contrast.**

Apple's criteria:
- the text and controls of the common tasks meet about 4.5:1 by default (3:1 for non-text), in light and in dark;
- otherwise, Increase Contrast must bring them there;
- test with Increase Contrast, Bold Text and Reduce Transparency on.

QA 3 measures each static text and each enabled button from the pictures, as WCAG's ratio (`QA3ProbeContrastUITests`). The screens:
- the welcome and the first-launch question;
- Home and search;
- Profile;
- Settings, scrolled to its end;
- Export;
- the paywall;
- a notebook and its tool settings;
- a page whose original is missing.

What changed and what QA recorded:
- **`de50189`:** 70 of the 73 uses of `.secondary` move to `Theme.secondaryText`, with eight uses the count could not see. The three left are pictures, whose meaning the words beside them also carry.
- **Accent buttons:**
  - `5398542` fixed Profile's Upgrade to Pro and the Export bar's tiles (QA 3 measured before and after);
  - `8182fe0` and `47e65b3` fixed Signature's Place and Redact's apply, judged by reading and by unit tests.
- **iPad Pro 13-inch, light and dark, Increase Contrast off** (`e9ef5ac`, then `5398542`): the app's own colours pass in both appearances. Exempt as disabled: the Scan card on a simulator, and Split in a one-page notebook.
- **iPhone 17 Pro, light and dark** (`47e65b3`), the same screens but the paywall, whose plans did not load: the app's own colours pass in both appearances.
- **System greys:**
  - The Export form's section headers measure 3.3:1 by day as drawn (6.2:1 at night). With Increase Contrast they reach 5.7:1 by day and 8.0:1 at night, so they pass by the PM's ruling (2026-12-12), as Apple's criteria allow.
- **Text-field prompts** (`103db87`): they now use `Theme.secondaryText`.
  - Two prompts stay in the system's placeholder grey, inside system alerts the app cannot colour: "Template name" under Save Page as Template, and "Name" in the New Folder and Rename Folder alerts. That grey measured 4.3:1 at night with Increase Contrast on, on the Export fields. The PM accepted these two.
  - The other nine alert fields show no prompt, because their alert says what goes in.

Still to run:
- **both devices:**
  - the light pass with Bold Text and Reduce Transparency on (blocking only if something gets worse), and Increase Contrast on beyond Export;
  - on screen, the 14 accent-filled buttons the probe does not reach, and Redact's apply;
  - QA 3's re-measure of Export's Header and Footer prompts after `103db87`;
  - the first-launch screen "PaperTack is also on …";
- **iPhone:** the paywall;
- **Mac:** everything.

**Dark Interface.**

Apple's criteria: with Dark Mode on, the interface stays dark through every common task, with no bright flashes. Third-party content and the person's own content are excluded.

What the code shows:
- The app follows the system appearance, and every theme colour has a night value (unit-tested).
- The scanner and its sheets are always dark.
- **One screen stays light:** the ink canvas, because "Paper is always white" (`InkCanvas.swift`). So the page stays white at night.

**The PM's ruling (2026-12-12):** a notebook page that stays white at night is the reader's own document, like an imported PDF or a scan, so it is not a Dark Interface finding. Apple's rule excludes the person's own content. To read pages light-on-dark, use **Display → Night Mode**.

Recorded:
- **iPad Pro 13-inch, dark** (`e9ef5ac`, QA 3), on the same screens as the contrast runs: dark screens are dark, with 0.2% to 1.2% of each picture bright. The white is the pages' own.
- **iPhone 17 Pro, dark** (`47e65b3`), the same screens but the paywall: QA's row records the colours. Unlike the iPad's row, it does not give the bright share.
- **Earlier:**
  - the paywall at night (iPad);
  - the templates gallery (iPhone, iPad, Mac);
  - the Mac's Home;
  - the Mac's Settings in dark (feature engineer 2's pictures with `ccbd874`).

Still to look at:
- **both devices:**
  - the scanner, on a device (the code holds it dark);
  - the AI screens;
  - the first-launch screen "PaperTack is also on …";
- **iPhone:** the paywall in dark, and the bright share of each picture, as on the iPad;
- **Mac:** a dark pass through the common tasks.

**Ads:** Google's full-screen ad after an export is third-party content outside the common tasks, so Apple's rule leaves it out. It can still be bright; the owner should know.

To tick a label on a device: QA 3's verdict naming that label and device, once nothing is left (the rule above).

### VoiceOver, later

Apple's criteria: every common task can be done with VoiceOver alone, with no sighted help:
- each element can be reached, has a short label, and gives its type and state;
- all visible text is spoken;
- text entry works;
- the order is logical;
- alerts are announced.

What exists: accessibility slice 6 (2026-12-04) checked labels, values and order from the accessibility trees on the iPhone at the default size (`VoiceOverLabelsUITests`). That is a check of the trees, not a hands-on pass.

What would let VoiceOver be added:
1. A person runs VoiceOver by hand on each device, through first launch, scan, import and open, reading, search, mark-up (pen, shapes, text, signature), export and share, the AI screens, Settings, and the paywall with a sandbox purchase.
2. On iPad and Mac, also with the rotor and a keyboard.
3. Each task's result goes into `docs/TEST_MATRIX.md`. The pass also decides how drawing with ink counts as a task.
4. Tick VoiceOver on each device that passed, and republish the labels.

## Sources and limits of this guide

- Picture sizes and field limits follow Apple's [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/) and [app information reference](https://developer.apple.com/help/app-store-connect/reference/app-information/), as recorded in this repository on 2026-12-04 and 2026-12-10. They were not read again on 2026-12-11. App Store Connect's menus change; if a name here doesn't match the screen, go by the screen.
- The subscription display name and description limits (30 and 45) are from memory of Apple's form, not re-read; the form shows its own counter.
- The Accessibility Nutrition Labels steps and criteria (section 9) are from Apple's help pages on managing the labels, their overview, and the evaluation criteria for Larger Text, Sufficient Contrast, Dark Interface and VoiceOver, all read 2026-12-12.
- Nothing here is legal or tax advice.
