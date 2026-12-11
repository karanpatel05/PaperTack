# Privacy page: the sections for Europe and the UK (kept for later)

Owner, 2026-12-10, through the PM: PaperTack is **not sold in the EU and EEA, the UK or Switzerland at launch**. These sections came off `website/privacy.html` in the same commit that added this file. They are kept whole, as they were on the page, so they can come back when those markets are added.

**Before they go back,** a lawyer must review them and fill each `[[OWNER: …]]` box; they are drafts. The EU trader declaration and AdMob's European regulations message are needed too (`docs/APPLE_SETUP.md` §7). The page's source fragments are built by `~/Library/Caches/PaperTack/claude-drafts/release-docs/build.py`, but plain HTML edits work as well.

## Where each part sat

| Part | Place on the page |
|---|---|
| "Who is responsible for your data", with the European-law framing and two boxes | after "Who we are". A one-sentence version of it stays on the page. |
| The draft notice's sentence about the European sections | the draft banner at the top, which is gone too |
| The Google consent-form bullet, as it named the EEA, UK and Switzerland | "Your consent and choices", under Ads |
| "Your rights in Europe and the UK", "Legal bases for the ads", "Transfers outside your country", "How to complain" | after "Your privacy rights", in that order, each listed in the contents |

## The HTML, as removed

### "Who is responsible for your data" (European version)

```html
      <section id="controller">
        <h2>Who is responsible for your data</h2>
        <p>For the personal data described in this policy, the party responsible (in European law, the “controller”) is Krishna Desai. We never receive your documents; the personal data that reaches anyone other than you is the ad data Google collects in the free iPhone and iPad app, and what Apple holds for iCloud and the App Store.</p>
        <p><span class="ph">[[OWNER: with your lawyer, state Google’s role for the ad data (for example, an independent controller) and Apple’s for iCloud and purchases]]</span></p>
        <p><span class="ph">[[OWNER: with your lawyer, decide whether a representative in the EU and in the UK is required, and if so give their names and addresses]]</span></p>
      </section>
```

### The draft banner

```html
      <p class="draft"><svg class="ic" aria-hidden="true"><use href="#i-info"/></svg><span><b>Draft, not yet in effect.</b> This policy must be reviewed by a lawyer before it is published. Text in red boxes is for the owner to fill in. PaperTack is now offered in every country; the sections for readers in Europe, the UK and elsewhere were drafted on 2026-12-10 and need the lawyer’s choices.</span></p>
```

### The Google consent-form bullet

```html
          <li><strong>Google’s consent form.</strong> Where the law requires consent for ads, such as in the European Economic Area, the UK and Switzerland, Google’s consent form appears before any ad is requested, and what you choose there governs the ads you see. PaperTack’s tracking rule below can only make ads less personalised than you chose, never more. You can change your choices later in Profile → <strong>Ad Privacy Choices</strong>, which appears wherever Google requires it. <span class="ph">[[OWNER: if you publish a US state regulations message in AdMob, say here how US users opt out]]</span></li>
```

### The four European sections

```html
      <section id="rights-europe">
        <h2>Your rights in Europe and the UK</h2>
        <p>If you are in the European Economic Area, the UK or Switzerland, data protection law may give you the right to access the personal data held about you, to have it corrected or deleted, to restrict or object to its use, to receive it in a portable form, and to withdraw consent at any time without affecting what was done before.</p>
        <p>Most of what PaperTack keeps is on your device or in your own iCloud, so you can see, export and delete it yourself, as <a href="#delete">How to delete your data</a> explains. For ad data, use <strong>Ad Privacy Choices</strong> in Profile to change or withdraw your consent, and Google’s own tools. To make a request to us, write to <a href="mailto:kptimba551@gmail.com">kptimba551@gmail.com</a>.</p>
        <p><span class="ph">[[OWNER: with your lawyer, confirm this list of rights, how you verify a request and how quickly you answer]]</span></p>
      </section>

      <section id="legal-bases">
        <h2>Legal bases for the ads</h2>
        <p>What the app does: in the EEA, the UK and Switzerland, Google’s consent form asks for your choices before any ad is requested, and you can change them later in Profile → Ad Privacy Choices. Everywhere, the app also asks Google for personalised ads only if you allow tracking, and for non-personalised ads otherwise; where Google’s form applies, this can only narrow what you chose there. Pro subscribers and the Mac app get no ads.</p>
        <p><span class="ph">[[OWNER: with your lawyer, state the legal basis for each use of ad data in each region (for example, consent through Google’s form where it is required), and for anything Google processes when you have not consented]]</span></p>
      </section>

      <section id="transfers">
        <h2>Transfers outside your country</h2>
        <p>We don’t receive or transfer your documents. Data that leaves your device goes to Apple (iCloud, if you turn on sync, and the App Store) and, for ads in the free iPhone and iPad app, to Google. Both may process it in countries other than yours, under their own privacy policies.</p>
        <p><span class="ph">[[OWNER: with your lawyer, describe the safeguards that apply to these transfers for readers in the EEA, the UK and Switzerland]]</span></p>
      </section>

      <section id="complaints">
        <h2>How to complain</h2>
        <p>If you’re unhappy with how your data is handled, please write to us first at <a href="mailto:kptimba551@gmail.com">kptimba551@gmail.com</a>. You can also complain to a data protection authority: in the EEA, the authority in the country where you live or work, or where the problem happened; in the UK, the Information Commissioner’s Office; in Switzerland, the Federal Data Protection and Information Commissioner.</p>
        <p><span class="ph">[[OWNER: with your lawyer, confirm these authorities and add any others to name for other countries]]</span></p>
      </section>
```
