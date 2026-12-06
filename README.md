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

## Checking an import against your own file

```
dart run tool/verify_import.dart path/to/workbook.xlsx
```

prints the app's totals next to the ones Excel saved. Your workbooks are not
part of this repository; tests use a small made-up workbook built in memory.
