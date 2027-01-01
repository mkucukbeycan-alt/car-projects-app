# MK's Garage

(Repository and Android package keep the name car-projects / `app.carprojects`.)

Sister app to the Diecast Garage: restoration projects and running costs of
real cars, for one owner. Flutter + Firebase, same stack, theme and Firebase
project as the diecast app. Plan: see the plan page linked in the project.

## Phase 1 (this version)

- **Garage**: cars grouped as *In the garage*, *For sale*, *Sold*. Add, edit,
  delete. A sold car stops counting deposit interest at its sale date.
- **Costs** per car, two types decided by the reason for the job:
  **Maintenance** (worn or failed, like for like) and
  **Restoration & Upgrade** (restoring or improving), plus the **Purchase**.
  Project tags (e.g. `V8`) group costs across types. Amounts may be formulas
  (`6.15*1.0635`), in TL, USD or EUR.
- **Budget** (the Bütçe sheet): planned lines, spent from linked costs or typed
  by hand, what is left, cancelled lines, unpriced ideas.
  *Projected total* = spent + what open lines still need, at today's rate.
- **Money** (`packages/garage_money`): the Excel rules, in plain Dart so the
  diecast app can share it later. TCMB efektif alış at the payment date
  (`VLOOKUP …, TRUE`), USD and EUR values, TL deposit interest foregone with a
  per-car rate and stopaj.
- **Excel import**: Harcamalar, Bütçe and Kur sheets. The preview compares the
  app's totals with the totals Excel saved before anything is written.
  Re-importing the same file updates the imported rows; costs added in the
  app stay. Yapılanlar and Bakım_Planı come in phase 2.
- **Rates**: shared with the diecast app (`users/{uid}/meta/kur`); fetch from
  TCMB, import a TCMB XML or EVDS file, add a day by hand.

## Data

```
users/{uid}/garage/{carId}           car
users/{uid}/garage/{carId}/costs/*   costs (imported ids: x<No>)
users/{uid}/garage/{carId}/budget/*  budget lines (imported ids: b<No>)
users/{uid}/meta/kur                 exchange rates (shared)
```

The Firestore rules already in the Firebase project (`firestore.rules`) cover
these paths: each user reads and writes only their own data.

## Setup still needed (once)

1. **Android**: in the Firebase console (project `diecast-inventory-72605`)
   add an Android app with package `app.carprojects` and the SHA-1 of the
   release key (the same key as the diecast app if `SIGNING_BUNDLE` is reused).
   Download `google-services.json` to `android/app/`. Until then CI runs the
   tests but builds no APK.
2. **Secrets**: copy the `SIGNING_BUNDLE` secret from the diecast repo to this
   one so the APKs are signed with your key.
3. **Web**: the browser version is published with Firebase Hosting at
   https://diecast-inventory-72605.web.app on every push to `main`. It uses
   the diecast app's web config, so the same Google sign-in works. One-time
   setup: Firebase console > Project settings > Service accounts > Generate
   new private key; paste the whole JSON file into a repo secret named
   `FIREBASE_SERVICE_ACCOUNT`. In Chrome, use the install icon in the
   address bar to get a desktop window and icon.

## In-app assistant

Ask Claude or Gemini about a car from inside the app (`lib/assistant.dart`,
`lib/screens/assistant.dart`). The app sends the question and the car's
records to one Firebase function (`functions/`), which holds the AI keys and
passes them to **only the AI whose button was tapped**. There is no default
and no switching over when one fails; `functions/assistant.test.js` checks
this. The assistant can't write to the records. Prices are left out unless
ticked. It can look at the car's saved photos, up to 8 for a question: the
function fetches only the ones asked for (`functions/photos.js`, the owner's
own folder only) and sends them only to that AI.

It can also search and read the technical documents kept in the app, up to 10
pages for a question (`functions/documents.js`): manuals, spec sheets, parts
catalogues, wiring diagrams and bulletins (`technicalDocKinds`). Papers of any
other kind (registration, insurance, inspection, invoice, other) are never
offered, not even their titles. A page is sent as a picture with its text, so
scans work; they can't be searched, so the AI starts from their contents
pages. Below an answer are the pages it read and, for Claude, an estimated
cost (prices in `functions/assistant.js`).

An answer can take a few minutes; *Stop* ends the wait, and the function gives
up after 4.5 minutes. *Save chat* keeps the whole chat as one Knowledge note,
which is never sent to an AI as a record.

Web search: the AI decides, always, or never, at most 3 searches (a
hard limit for Claude, an instruction for Gemini, which has no such setting).

Setup, once. No key ever goes into the app, this repository or a chat:

1. **Firebase plan**: the project must be on Blaze (pay as you go).
2. **Rights to publish**: in Google Cloud > IAM, give the
   `firebase-adminsdk-...` account (the one behind
   `FIREBASE_SERVICE_ACCOUNT`) the roles *Editor*, *Cloud Functions Admin*,
   *Cloud Run Admin*, *Service Account User* and *Secret Manager Admin*.
3. **Repository secrets** (Settings > Secrets and variables > Actions):
   - `ASSISTANT_OWNER_EMAILS`: the Google address used to sign in to the
     app. Only it can use the assistant.
   - `ANTHROPIC_API_KEY`: from the Claude Console.
   - `GEMINI_API_KEY`: from Google AI Studio. Either key may be left out;
     that AI then says it is not set up.
4. **Publish**: Actions > *Publish assistant* > Run workflow. Later changes
   to `functions/` publish themselves. After changing a secret, run it again.

For a free Gemini key, create it in a Google project of its own, without
billing. A key made in this app's Firebase project is never free, because
that project has billing; it works only with prepaid Gemini credit (error
402 without it). Don't turn billing off there: the photos need it.

A free Gemini key can't search the web, and Google may use what it is sent
to improve its products; a key with prepaid credit avoids both.

## Checking an import against your own file

```
dart run tool/verify_import.dart path/to/workbook.xlsx
```

prints the app's totals next to the ones Excel saved. Your workbooks are not
part of this repository; tests use a small made-up workbook built in memory.
