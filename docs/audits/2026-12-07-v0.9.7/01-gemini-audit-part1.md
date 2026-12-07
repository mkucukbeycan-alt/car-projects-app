# MK's Garage (`car-projects-app`) — Independent Technical Audit Report

- **Repository:** `https://github.com/mkucukbeycan-alt/car-projects-app`
- **Commit / Version:** `24206c7` (`v0.9.7+18`)
- **Auditor:** Gemini (Read-Only Technical Auditor & QA Engineer)
- **Scope:** Stages 1–5 & 7 (`firestore.rules`, `storage.rules`, `lib/models.dart`, `lib/store.dart`, `lib/changes.dart`, `lib/systems.dart`, `lib/progress.dart`, `packages/garage_money/lib/garage_money.dart`, `lib/calc.dart`, `lib/plan.dart`, `lib/screens/rates.dart`, `lib/importer.dart`, `test/money_test.dart`)

> **Note for Lead Developer (Claude) & Architect (ChatGPT):** All findings below are read-only observations for review and approval by the Project Owner before any code modifications are made.

---

## Summary Table

| ID | Category | Severity | File & Lines | Title |
| :--- | :--- | :--- | :--- | :--- |
| **DEF-01** | Verified Defect | High | `lib/store.dart:382-395` | `deleteCar` orphans the `docs` subcollection in Firestore |
| **DEF-02** | Verified Defect | High | `packages/garage_money/lib/garage_money.dart:27-30`, `lib/plan.dart:68-84` | `daysBetween` and `occurrences` throw `FormatException` on non-ISO or malformed date strings |
| **DEF-03** | Verified Defect | Medium | `lib/importer.dart:345-355` | Excel `Yapılanlar` import crashes with null-check operator (`!`) when `parseDate(no)` returns `null` |
| **DEF-04** | Verified Defect | Medium | `lib/calc.dart:17-25`, `lib/progress.dart:28-31` | `BudgetLine.done` marks over-budget completed lines as incomplete in restoration progress |
| **RSK-01** | Potential Risk | High | `lib/store.dart:483-505` | Re-importing an Excel workbook overwrites user edits (`note`, `type`, `project`, `spentManual`) on `Cost`, `Budget`, and `Job` records |
| **RSK-02** | Potential Risk | Medium | `lib/store.dart:560-574` | `_commit` 4-second timeout masks late Firestore write errors and resolves prematurely on large imports |
| **RSK-03** | Potential Risk | Medium | `lib/screens/rates.dart:147-223` | `RateActions.fetch` runs up to 61 sequential HTTP requests and lacks Web CORS fallback guidance |
| **RSK-04** | Potential Risk | Low | `storage.rules:5-12`, `lib/store.dart:382-395` | `deleteCar` does not clean up associated Firebase Storage files (`photo`, `thumb`, `specSheets`, `photos`, `docs`) |
| **IMP-01** | Optional Improvement | Low | `packages/garage_money/lib/garage_money.dart:89-106` | Avoid `1e-13` IEEE-754 drift when converting exact `TL` payments via `(t / r.usd) * r.usd` |
| **IMP-02** | Optional Improvement | Low | `lib/models.dart:285,513`, `docs/AI_TECHNICAL_ASSISTANT_VISION.md` | Phase 1 epistemic fields cleanly support future Phase 2 extensions without premature schema changes |

---

## 1. Verified Defects

### DEF-01: `deleteCar` orphans the `docs` subcollection in Firestore
1. **Severity:** High
2. **Relevant source file and line number:** `lib/store.dart` (lines 382–395)
3. **Description of the issue:** `deleteCar(String id)` builds a batch deletion list for subcollections under `carsRef.doc(id)` (`costs`, `budget`, `maint`, `jobs`, `build`, `photos`, `notes`, `wish`), but omits `docsRef(id)` (`users/{uid}/garage/{carId}/docs/*`).
4. **Supporting evidence:**
   ```dart
   Future<void> deleteCar(String id) async {
     final refs = [
       for (final c in costsOf(id)) costsRef(id).doc(c.id),
       for (final b in budgetOf(id)) budgetRef(id).doc(b.id),
       for (final x in maintOf(id)) maintRef(id).doc(x.id),
       for (final x in jobsOf(id)) jobsRef(id).doc(x.id),
       for (final x in buildOf(id)) buildRef(id).doc(x.id),
       for (final x in photosOf(id)) photosRef(id).doc(x.id),
       for (final x in notesOf(id)) notesRef(id).doc(x.id),
       for (final x in wishOf(id)) wishRef(id).doc(x.id),
       carsRef.doc(id),
     ];
     await _commit([for (final r in refs) (b) => b.delete(r)]);
   }
   ```
5. **Potential consequences:** Deleting a car leaves orphaned `CarDoc` documents in Firestore under `users/{uid}/garage/{carId}/docs/*`, wasting storage and causing stale records to reappear if a document with the same `carId` is ever recreated.
6. **Recommended solution:** Add `for (final x in docsOf(id)) docsRef(id).doc(x.id),` to `refs` in `deleteCar`.
7. **Suggested verification or test:** Add a unit/fake-Firestore test in `test/` that populates all 9 subcollections (including `docs`) on a car, calls `store.deleteCar(id)`, and asserts every subcollection is empty.

---

### DEF-02: `daysBetween` and `occurrences` throw `FormatException` on non-ISO or malformed date strings
1. **Severity:** High
2. **Relevant source file and line number:** `packages/garage_money/lib/garage_money.dart` (lines 27–30) and `lib/plan.dart` (lines 68–84)
3. **Description of the issue:** `daysBetween(String from, String to)` and `occurrences(GarageCost c, String today)` call `DateTime.parse(...)` directly without validation or `DateTime.tryParse`. Any partial date (`YYYY-MM` or `YYYY`, which `models.dart` explicitly allows in `NoteEntry` and `MaintItem`) or manually entered invalid date string causes an uncaught `FormatException` during calculation.
4. **Supporting evidence:**
   ```dart
   int daysBetween(String from, String to) {
     final n = DateTime.parse(to).difference(DateTime.parse(from)).inDays;
     return n < 0 ? 0 : n;
   }
   ```
   And in `lib/plan.dart`:
   ```dart
   final start = DateTime.parse(c.tarih);
   ...
   final end = DateTime.parse(endS);
   ```
5. **Potential consequences:** A single cost, sale date (`saleTarih`), or recurring garage cost (`GarageCost.tarih` / `until`) with a malformed or partial date crashes the totals/dashboard calculation (`carTotals`, `garageTotals`) instead of treating the item as undated.
6. **Recommended solution:** Use `DateTime.tryParse` in `daysBetween` (and have `Money.value` return `null` when either `date` or `until ?? today` fails to parse) and in `occurrences` (returning `const []` if `start` or `end` fails to parse).
7. **Suggested verification or test:** Add unit tests to `test/money_test.dart` passing `''`, `'2025'`, `'2025-05'`, and `'invalid'` into `m.value(...)` and `occurrences(...)`, verifying `null` / `[]` is returned without throwing.

---

### DEF-03: Excel `Yapılanlar` import crashes with null-check operator (`!`) when `parseDate(no)` returns `null`
1. **Severity:** Medium
2. **Relevant source file and line number:** `lib/importer.dart` (lines 345–355)
3. **Description of the issue:** In `_jobs`, any numeric value `no > 20000` in the left-hand column is assumed to be a valid Excel serial date and immediately force-unwrapped with `parseDate(no)!`. If the column holds a sequential job/invoice ID greater than 20,000 (e.g., `202501` or `25001`) or an out-of-range number where `parseDate` returns `null`, the import throws a runtime `Null check operator used on a null value` exception.
4. **Supporting evidence:**
   ```dart
   if (no != null && no > 20000) {
     // A dated row starts a new job.
     close();
     n++;
     job = {
       'id': '$prefix$n',
       'tarih': parseDate(no)!,
   ```
5. **Potential consequences:** Importing a workbook whose `Yapılanlar` sheet contains a non-date integer `> 20000` in `cNo` aborts the entire Excel import.
6. **Recommended solution:** Bind `final parsedDate = no != null && no > 20000 ? parseDate(no) : null;` and check `if (parsedDate != null)` before starting a new job.
7. **Suggested verification or test:** Test `parseWorkbook` with a `Yapılanlar` row containing `20001` or an invalid serial number in `cNo`, verifying it does not throw.

---

### DEF-04: `BudgetLine.done` marks over-budget completed lines as incomplete in restoration progress
1. **Severity:** Medium
2. **Relevant source file and line number:** `lib/calc.dart` (lines 17–25) and `lib/progress.dart` (lines 28–31)
3. **Description of the issue:** `BudgetLine.done` is defined as `!b.cancelled && planned > 0 && left.abs() < 0.005`. If actual spending exceeds the planned budget (`left <= -0.005`, i.e., `over == true`), `BudgetLine.done` evaluates to `false`. Because `carProgress` and `areaProgress` rely on `budgetLine(b, costs, m).done`, any budget job that finishes slightly over budget permanently counts as **incomplete** in restoration progress.
4. **Supporting evidence:**
   ```dart
   double get planned => b.cancelled ? 0 : (b.tutar ?? 0);
   double get left => planned - spent;
   bool get over => !b.cancelled && left < -0.005;
   bool get done => !b.cancelled && planned > 0 && left.abs() < 0.005;
   ```
5. **Potential consequences:** A completed job that cost 10,050 TL against a 10,000 TL budget shows as "Over" in budget views, yet lowers the car's restoration completion percentage as if the work were never done.
6. **Recommended solution:** Define `bool get done => !b.cancelled && planned > 0 && left < 0.005;` (i.e., `spent >= planned - 0.005`), so both exact-match and over-budget completed lines count as done while `over` continues to distinguish overspend.
7. **Suggested verification or test:** Add a unit test verifying `BudgetLine` with `planned = 1000` and `spent = 1050` yields `over == true`, `done == true`, and increments `carProgress(...).done`.

---

## 2. Potential Risks

### RSK-01: Re-importing an Excel workbook overwrites user edits on `Cost`, `Budget`, and `Job` records
1. **Severity:** High
2. **Relevant source file and line number:** `lib/store.dart` (lines 483–505)
3. **Description of the issue:** `applyImport` preserves `Cost.budget` links, `Budget` agreed-price deals (`agreed`, `who`, `steps`), and `MaintItem.done` dates, but executes full `b.set(..., clean(...))` overwrites without `merge` for `costs`, `budgets`, and `jobs`. Any in-app edits made to an imported cost's `note`, `type`, `project`, or a budget's `note`/`spentManual` are wiped on re-import.
4. **Supporting evidence:**
   ```dart
   for (final c in p.costs)
     (b) => b.set(costsRef(id).doc(c['id']), clean(keepLink(c))),
   for (final x in p.budgets)
     (b) => b.set(budgetRef(id).doc(x['id']), clean(keepDeal(x))),
   ...
   for (final x in p.jobs) (b) => b.set(jobsRef(id).doc(x['id']), clean(x)),
   ```
5. **Potential consequences:** Silent loss of manual notes, custom cost classifications, or job annotations added in the app whenever the source Excel sheet is re-imported.
6. **Recommended solution:** Either preserve existing non-empty `note` fields (similar to `keepLink`/`keepDeal`) when the Excel cell has no note, or explicitly warn in the import preview dialog that existing `xlsx`-sourced rows will have their notes and classifications reset to the spreadsheet values.
7. **Suggested verification or test:** Create an `xlsx`-sourced cost with an in-app `note`, re-run `applyImport`, and verify whether the note is retained or warned before overwrite.

---

### RSK-02: `_commit` 4-second timeout masks real Firestore write errors and resolves prematurely on large imports
1. **Severity:** Medium
2. **Relevant source file and line number:** `lib/store.dart` (lines 560–574)
3. **Description of the issue:** `_commit` races `Future.wait(futures)` against `Future.delayed(const Duration(seconds: 4))`. If a batch exceeds 4 seconds on a slow connection (or when committing >400 documents across multiple batches), `_commit` returns early and `applyImport` immediately proceeds to `addMissingRates(p.rates)` and reports success while the batch is still in flight or if it fails after 4 seconds.
4. **Supporting evidence:**
   ```dart
   await Future.any([
     Future.wait(futures),
     Future.delayed(const Duration(seconds: 4)),
   ]).catchError((Object e) => _onError(e));
   ```
5. **Potential consequences:** Import confirmation UI (`ImportOutcome`) may display before writes are persisted locally/remotely, and server rejection errors occurring after 4 seconds are only caught asynchronously via `error` state without failing the import flow.
6. **Recommended solution:** Attach `.catchError((Object e) => _onError(e))` directly to `Future.wait(futures)` so late server errors are never unhandled, and consider awaiting `Future.wait(futures)` normally while relying on Firestore's built-in offline cache (or only short-circuiting when connectivity is known offline).
7. **Suggested verification or test:** Simulate a delayed Firestore `WriteBatch.commit()` (>4s) and verify no unhandled async exception occurs and UI feedback reflects completion accurately.

---

### RSK-03: `RateActions.fetch` makes up to 61 sequential HTTP requests on the UI flow and web CORS may block direct `tcmb.gov.tr` calls
1. **Severity:** Medium
2. **Relevant source file and line number:** `lib/screens/rates.dart` (lines 147–223)
3. **Description of the issue:** `missingDays` returns up to ~44 weekdays over a 60-day window, and `RateActions.fetch` fetches each day's XML sequentially (`for (var i = 0; i < days.length && !offline; i++) await one(...)`) with a 20-second timeout per request. Additionally, on Flutter Web (`https://diecast-inventory-72605.web.app`), `www.tcmb.gov.tr` does not send permissive CORS headers for browser `fetch`/XHR requests, causing all web requests to fail into the catch block.
4. **Supporting evidence:**
   ```dart
   for (var i = 0; i < days.length && !offline; i++) {
     progress.value = 'Reading ${fmtD(days[i])} (${i + 1}/${days.length})…';
     await one(tcmbUrl(days[i]));
   }
   ```
5. **Potential consequences:** On mobile, catching up after 2 months of inactivity takes 44 sequential round-trips (up to ~15 minutes in worst-case timeout scenarios) with no cancel button; on Web, "Fetch from TCMB" fails with a generic error.
6. **Recommended solution:** Add a cancel button to the progress dialog (checking a `cancelled` flag in the loop), batch requests in small concurrent groups (e.g., 4–5 at a time), and on `kIsWeb` surface a clear message directing the user to **Import TCMB/EVDS file** if CORS blocks the request.
7. **Suggested verification or test:** Test "Fetch from TCMB" on both Android and Chrome Web with a 30-day rate gap and with airplane mode enabled mid-fetch.

---

### RSK-04: `deleteCar` does not clean up associated Firebase Storage files
1. **Severity:** Low
2. **Relevant source file and line number:** `storage.rules` (lines 5–12) and `lib/store.dart` (lines 382–395)
3. **Description of the issue:** `storage.rules` enforces `< 25 MB` and `image/*` or `application/pdf` per user UID (which is secure against cross-user access), but `deleteCar` in `store.dart` only deletes Firestore documents and does not delete associated Storage blobs (`Car.photo`, `Car.thumb`, `SpecSheet`, `CarPhoto`, `CarDoc`).
4. **Supporting evidence:** `deleteCar` in `lib/store.dart` only issues `WriteBatch.delete` calls on Firestore `DocumentReference`s.
5. **Potential consequences:** Deleting cars or photos leaves orphaned image/PDF files in Firebase Storage, steadily consuming bucket quota over time.
6. **Recommended solution:** Collect storage URLs from `car`, `specSheets`, `photosOf(id)`, and `docsOf(id)` before deleting Firestore docs and issue best-effort `FirebaseStorage.instance.refFromURL(url).delete()` calls (ignoring `object-not-found`).
7. **Suggested verification or test:** Delete a test car with an uploaded photo and verify the object is removed from Firebase Storage.

---

## 3. Optional Improvements

### IMP-01: Shared `garage_money` precision and cross-currency consistency
1. **Severity:** Low
2. **Relevant source file and line number:** `packages/garage_money/lib/garage_money.dart` (lines 89–106)
3. **Description of the issue:** `Money.value` computes `final tl = usd * r.usd;` where `usd = toUsd(amount, pb, r)`. For a `TL` payment, `usd = t / r.usd`, so `tl = (t / r.usd) * r.usd`, which can introduce `1e-13` IEEE-754 floating-point drift (e.g., `3999.9999999999995` instead of `4000.0`) compared to `toTl(amount, pb, r)`.
4. **Supporting evidence:**
   ```dart
   final usd = toUsd(amount, pb, r);
   final tl = usd * r.usd; // Excel: H*F, also for TL rows
   ```
5. **Potential consequences:** Minor floating-point noise in raw `tl` sums before display rounding when using non-binary-exact exchange rates (e.g., `38.4712`).
6. **Recommended solution:** Use `final tl = pb == 'TL' ? amount : usd * r.usd;` (or `toTl(amount, pb, r)`) so exact TL inputs remain exact doubles while preserving identical cross-currency behavior.
7. **Suggested verification or test:** Verify in `test/money_test.dart` with a non-binary-exact rate such as `Rate('2025-01-02', 38.4712, 40.1234)` that `m.value('2025-01-02', 1000, 'TL', s)!.tl == 1000.0`.

---

### IMP-02: Epistemic status alignment with `docs/AI_TECHNICAL_ASSISTANT_VISION.md`
1. **Severity:** Low
2. **Relevant source file and line number:** `lib/models.dart` (lines 285, 513) and `docs/AI_TECHNICAL_ASSISTANT_VISION.md` (Section 4 & Appendix)
3. **Description of the issue:** As noted in Claude's appendix to `docs/AI_TECHNICAL_ASSISTANT_VISION.md`, `confidences` (`['Confirmed', 'Hypothesis', 'Unknown']`) and `noteStatuses` (`['Open', 'Settled']`) already provide clean separation for Phase 1 without over-engineering. No schema changes are required now; when Phase 2 is eventually approved, adding `'Rejected'` to `noteStatuses` (or a dedicated investigation model) will integrate cleanly without migrating existing records.
4. **Supporting evidence:** `lib/models.dart` lines 285 and 513 use string-validated lists with safe fallbacks (`'Unknown'` / `'Settled'`).
5. **Potential consequences:** None in Phase 1; existing defensive parsing guarantees forward/backward compatibility.
6. **Recommended solution:** Keep Phase 1 models unchanged until Phase 2 requirements are formally approved.
7. **Suggested verification or test:** N/A (architectural checkpoint only).