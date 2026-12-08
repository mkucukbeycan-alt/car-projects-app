# Proposal — MK's Garage in its own Firebase project (RSK-KUR-01, Step 2)

Status: **proposal for board review; not authorised, not built.** Owner direction 2026-12-08 06:06Z: treat MK's Garage and the diecast app as completely independent apps of two different people. Owner choice 06:08Z: data first (v0.22.4), project later (this document).

## Why

After v0.22.4 the two apps share no Firestore collection, but they still share one Firebase project (`diecast-inventory-72605`): the same Google sign-in user, the same Firestore database and rules, the same Storage bucket and rules, the same hosting site family and quotas. Either app's rules deploy, an accidental path overlap in a future version, or a project-level setting change can affect the other. Separate projects make independence structural rather than a coding rule.

## Proposed steps

1. **New project** (owner creates it in the Firebase console; Claude cannot): e.g. `mks-garage`. Enable Google sign-in, Firestore (same region), Storage, Hosting.
2. **Config in the car app repo**: new `firebase_options.dart`, new `android/app/google-services.json` (Android app `app.carprojects` registered in the new project, same signing SHA-1), `firebase.json` / `.firebaserc` pointing to the new project, deploy Firestore and Storage rules from this repo (today the console holds them). New web address (e.g. `mks-garage.web.app`); the CI secret `FIREBASE_SERVICE_ACCOUNT` replaced with one for the new project.
3. **One-time transfer**, owner-tapped, from a new build that can sign in to both projects:
   - copy every car-app document under `users/{uid}/` (`garage/**`, `shelf`, `parts`, `gcosts`, `library`, `inventory`, `migrations`, `rates`, `garageSettings`) with the **same document ids**;
   - copy the car app's own Storage files (paths recorded in records), rewriting download URLs in the copied records only;
   - **never** read or copy `items`, `wish`, `meta` (diecast);
   - logged run with counts per collection, resumable, per-batch status (same pattern as v0.22.2 logged runs);
   - verification page: counts and a per-car totals check old vs new, plus the knowledge export run on both sides and compared.
4. **Owner check period**: the new project is used; the old car-app data stays untouched in the old project.
5. **Removal of the old copy** only after the owner confirms, as a separate tapped step with its own log, deleting only car-app paths (never diecast). Could be deferred indefinitely.

## Risks and how they are handled

| Risk | Handling |
|---|---|
| Sign-in uid differs in the new project | Transfer maps old uid → new uid explicitly; ids of records unchanged |
| Storage URLs embed the old bucket | Rewrite in copied records; originals untouched; integrity check lists any URL still pointing to the old bucket |
| Android updater / installed APK points at old project | New APK version carries new config; old installs keep working on the old project until updated |
| Writes on the old project during transfer | Transfer page asks to stop using the other devices; a second "copy changes since" pass compares `updated` stamps or re-checks counts |
| Rules not deployed | CI deploys Firestore + Storage rules for the new project; emulator scenarios run against the same rules files |

## Acceptance (proposed)

Same counts per collection, same per-car totals (both rate tables), knowledge export identical apart from URLs, emulator run of the transfer with two projects, owner UAT on the new web address before removal is offered.

## Decisions needed

- Board: approve the approach and the transfer design.
- Owner: create the new Firebase project and give the CI service account; choose the web address; when to remove the old copy.
