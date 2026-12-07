# BA-V5 — Cross-application isolation, both directions (v0.22.1)

Both apps run in the same Firebase project under the same signed-in user, so both write under `users/{uid}/` in Firestore and in Storage. Firestore and Storage rules give each user only their own folder; they do not separate the two apps. Isolation therefore rests on the two apps using different paths.

Sources: car app v0.22.1 (`5626d32`); diecast app `mkucukbeycan-alt/diecast-inventory-app` at `7c9d54d` (main, read-only clone). Method: every Firestore and Storage path in both `lib/` trees, from the code (`collection(`, `doc(`, `metaRef(`, `ref(`, `child(`, deletes), plus the emulator scenario `BAV5`.

## Firestore paths under `users/{uid}/`

| Path | Car app | Diecast app | Status |
|---|---|---|---|
| `garage/**` (cars and their sub-collections) | read/write | — | car only |
| `shelf`, `parts`, `gcosts`, `library`, `inventory`, `migrations` | read/write | — | car only |
| `meta/garage` | read/write | — | car only |
| `items` | **read** by Data checks › Diecast collection; **written only when the owner taps a cleanup row** (moves car parts written there by v0.11.0–0.12.0 out, removes car-only fields; diecast fields such as `note`, `pb` never changed; logged as `diecast-cleanup`) | read/write (models) | **owner-authorised cleanup exception** |
| `wish` | — | read/write | diecast only (car wishes live at `garage/{car}/wish`) |
| `meta/photoUrls`, `meta/settings`, `meta/deposit`, `meta/cats` | — | read/write | diecast only |
| `meta/kur` (exchange rates) | read/write | read/write | **intentionally shared**, see below |

## Storage paths under `users/{uid}/`

| Path | Car app | Diecast app | Status |
|---|---|---|---|
| `cars/{car}/…` (photos, thumbs, bay pictures, car documents) | write; delete only when the car is deleted, only inside that car's folder (`carFilesToDelete`: "paths outside the folder are never returned"), never a file another record still uses, only after the server confirmed the deletion | — | car only |
| `library/…` | write | — | car only; library files are not deleted by any car-app action |
| `images/{id}.jpg`, `images/{id}_t.jpg` | — | write; never deleted by the app | diecast only |

Storage rules: the Firebase project runs the car app's `storage.rules` (images and PDF, 25 MB), published by the owner on 2026-12-06. The diecast repo has its own `storage.rules` (images only, 15 MB) that its CI does not deploy. **Risk to record:** if the diecast rules were ever deployed, PDF uploads in the car app would be refused. Nothing is deleted by that.

## Shared exchange-rate table (`meta/kur`) — for disposition D3

- Same shape in both apps: `{rows: [{d, u, e}, …]}`.
- Both apps save it with `set({'rows': rows})`, i.e. the **whole table is replaced** by whichever app saves last. Car app: `Store.saveRates` (`store.dart` around line 1148), reached from the rate editor and from `addMissingRates` (adds missing days, never changes a saved day). Diecast app: `Store.saveRates` and the backup importer (`importer.dart` line 116), which writes the backup's rate table as it is.
- Normally harmless: both apps listen to the table live, so each saves the current table plus its own change. **Edge case:** restoring an older diecast backup replaces the table with the backup's rows, removing any days added since; the car app then converts payments on those days with the latest earlier rate in the table (`garage_money`: "latest rate on or before") until the days are added again, so totals can shift slightly. Two simultaneous rate edits in the two apps: the last save wins.
- ChatGPT's recommendation (D3): keep it shared on purpose. If kept, record the edge case above as a known limitation; the owner decides.

## Emulator check (scenario `BAV5`, pass)

A diecast-shaped dataset (`items/dc1`, `items/dc2`, `wish/w1`, `meta/settings`, `meta/deposit`, `meta/cats`, `meta/photoUrls`, `meta/kur`) next to a car. A car-app session on device A: Excel import, spare-part copy, document copy into the library, delete the car (files through a recording file store holding two diecast images, one car file and one car PDF used by the library).

- All diecast documents identical afterwards (compared value by value).
- The car deletion asked to delete only `users/{uid}/cars/x/a.jpg`: not the diecast images, not the PDF the library still uses.

Not covered by the emulator: the diecast app's own code (it is another repository and app; checked statically above), and a real Storage backend (no Storage emulator; deletions go through the app's `FileStore` interface).

## Direction diecast → car app (static)

The diecast app writes only `items`, `wish`, `meta/{photoUrls,settings,deposit,cats,kur}` and Storage `images/`. It deletes only `items` and `wish` documents by id, and no Storage files. Apart from `meta/kur` it touches nothing the car app reads.

## Result (Dev)

No unintended overlap found in either direction. Intentional shared path: `meta/kur`, which either app replaces as a whole (D3). Owner-authorised exception: the diecast `items` cleanup, only on the owner's tap. Rule kept from 13:47Z: before adding any root collection or `meta/` document under `users/{uid}`, check that the diecast app does not use the name.
