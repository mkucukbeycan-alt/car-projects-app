# MK's Garage

(Repository and Android package keep the name car-projects / `app.carprojects`.)

A private app for one owner: what is on each car, what was done to it, what is
planned and what it cost. Flutter + Firebase, for Android and the browser. It
shares its Firebase project, and nothing else once its own exchange rates are
switched on, with the Diecast Garage app.

## What is in it

- **Garage**: the cars, each in its own bay, and the workshop.
- **Each car**: Home, Wishlist, Work done, Maintenance, Parts & spares,
  Photos, Documents, Knowledge, and Costs & budget.
- **Parts**: what is fitted, what is off the car and what is in stock. One
  physical part is one record, with its purchase, photos and history.
- **Costs**: each payment is kept once, in TL, USD or EUR. Work done and
  wishlist items take shares of a payment; they never copy it. Types:
  **Maintenance** (worn or failed, like for like), **Restoration & Upgrade**,
  and **Purchase**.
- **Money rules** (`packages/garage_money`): the Excel rules in plain Dart.
  TCMB efektif alış at the payment date (`VLOOKUP …, TRUE`), USD and EUR
  values, and the deposit interest foregone, after stopaj.
- **Excel import**: Harcamalar, Bütçe, Kur, Yapılanlar and Bakım_Planı. The
  preview compares the app's totals with Excel's before anything is written.
- **Show everything** (Settings) brings back the tools that the everyday
  screens leave out, such as Data checks and the knowledge export.

## Data

```
users/{uid}/garage/{carId}          a car, with these under it:
  costs budget jobs wish maint      money, work and plans
  build photos notes docs xlkeys    parts list, photos, knowledge, old papers
users/{uid}/inventory               physical parts
users/{uid}/shelf                   tools, paints, fluids
users/{uid}/gcosts                  garage costs that belong to no car
users/{uid}/library                 documents and references
users/{uid}/rates                   exchange rates and deposit rates
users/{uid}/garageSettings          settings
users/{uid}/migrations              logs of bulk changes, for undoing them
users/{uid}/parts                   old spare parts list
```

`items`, `wish` and `meta` under `users/{uid}` belong to the diecast app.
Photos and documents are in Firebase Storage under `users/{uid}/cars/` and
`users/{uid}/library/`. `firestore.rules` and `storage.rules` let each
signed-in user reach only their own data.

## Full backup

Settings > *Full backup*, in Chrome or Edge on a computer (`lib/backup.dart`).
It saves every garage record, and every photo and document, into a folder you
pick. There it makes a folder of its own, *MKs Garage backup*, so it never
mixes with other files. Pick the same folder each time: only new files are added. Keep it
somewhere outside the Firebase project, such as OneDrive, and keep it
private, because prices and personal papers are in it. The knowledge export
is not a backup: it leaves out several kinds of records and every file.
A file that can't be saved, for example because a sync program holds it, is
tried again at the end; if it still fails it is listed, and the next backup
into the same folder adds it.

**Restore** works only into an empty garage, for example after signing in
with another Google account. It never merges or overwrites. Before anything
is written, every file in the backup is looked for; afterwards every record
is read back and compared.

One-time setting, so that the browser may read the stored files. In
[Cloud Shell](https://shell.cloud.google.com/?project=diecast-inventory-72605):

```
echo '[{"origin":["https://diecast-inventory-72605.web.app"],"method":["GET"],"maxAgeSeconds":3600}]' > cors.json
gcloud storage buckets update gs://diecast-inventory-72605.firebasestorage.app --cors-file=cors.json
```

It doesn't change who may read the files; `storage.rules` still decides that.

A new kind of record must be added to the lists at the top of
`lib/backup.dart`; `test/backup_test.dart` fails until it is. The round trip
against the Firebase emulators is scenario `BKP` in `tool/emulator`.

## Building and publishing

A push to `main` runs these GitHub workflows:

- **Test and build APK**: analysis, tests and the signed Android app. Needs
  the secret `SIGNING_BUNDLE`.
- **Browser version**: published to
  https://diecast-inventory-72605.web.app. Needs the secret
  `FIREBASE_SERVICE_ACCOUNT`.
- **Publish assistant**: when `functions/` changed (see below).

By hand: `flutter pub get`, `flutter analyze`, `flutter test`. Tests against
the Firebase emulators are in `tool/emulator`. Decisions and audits are in
`docs/`.

## In-app assistant

Ask Claude or Gemini about a car from inside the app (`lib/assistant.dart`,
`lib/screens/assistant.dart`). The app sends the question and the car's
records to one Firebase function (`functions/`), which holds the AI keys and
passes them to **only the AI whose button was tapped**. There is no default
and no switching over when one fails; `functions/assistant.test.js` checks
this. The assistant can't write to the records. Prices are left out unless
ticked: price fields, photos of receipts, and amounts written in notes and
earlier answers (`withoutAmounts` in `lib/privacy.dart`). *See what is sent*
shows the exact text before a question goes. It can look at the car's saved photos, up to 8 for a question: the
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
