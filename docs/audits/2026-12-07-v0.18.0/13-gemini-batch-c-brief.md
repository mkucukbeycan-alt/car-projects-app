# MK's Garage — Batch C Implementation & Verification Brief (`v0.21.0`)

* **Target:** `v0.21.0` on branch `batch-c` (baseline `v0.20.1`, `a851a4f`)
* **Authorized by:** Mehmet (Batch C authorized; `UX-01`–`UX-03` remain in Batch D)
* **Independent Reviewer:** Gemini (technical & QA audit)

## 1. Ground Rules

* No new Firestore collections, no automatic migrations, and no bulk rewrites of existing records.
* No finance formula changes and no AI features.
* No automatic reclassification of records.
* Keep separate **Dev-fixed**, **Independently verified**, and **Owner accepted** status columns in the change report and audit register; keep `BA-V1…V6` and `BB-V1…V5` open.

## 2. Required Deliverables & Edge-Case Checks

### `ARC-06` — ADR-11 wording & shared project-progress helper
* Update ADR-11 text so it accurately states that only tasks explicitly placed in a restoration project count (maintenance items, nice-to-haves, merged children, and Work done records never count; no project = no percentage).
* Ensure garage card, dossier, and overview all read from one shared helper.
* **Test:** Must-do wish outside a project, maintenance item, and merged child do not alter progress percentage on any of the three views; a car with no project shows no percentage.

### `ARC-10` — Maintenance "mark done" historical date & km rule
* Replace the quick "mark done" date prompt with the shared historical date picker (`day` / `month` / `year` / `unknown`), storing `YYYY-MM` or `YYYY` where applicable.
* Pre-fill `km` **only** when the chosen date is today; leave `km` empty for any past date, partial date, or unknown date.
* Unknown date sets no next due date; year/month dates never produce an exact-day deadline (e.g., `2025` + 1 year = due `2026`, not a day).
* **Test:** Verify `YYYY-MM` storage, empty `km` on past date, no next due date on unknown date, and year-level due date on year-only tick.

### `ARC-14` — "Combined from" links & package hierarchy cycle guard
* On a surviving combined item, render a read-only "Combined from" section exposing tappable budget and Work done links stored in `also[]` without double-counting totals.
* Document the one-level hierarchy rule (`package or project -> tasks`) in ADR-10/11 and enforce a cycle guard preventing a package from being placed inside itself or any descendant.
* **Test:** Combining items with multiple budget lines keeps both tappable with unchanged totals; self-nesting and descendant-cycle attempts are rejected.

### `AUD-18-02` — Spec "Now" field clear/retype behavior
* In `lib/screens/spec.dart`, clearing "Now" and typing again in the same editing session must clear the prior change date rather than resurrecting it.
* **Test:** Clear "Now", retype a value, and save without restoring the old date.

### `AUD-18-03` — Notebook multi-system deduplication & filtering
* In `lib/screens/notebook.dart`, list each open item once under its primary system while rendering secondary systems as compact labels, and preserve filtering by secondary systems.
* **Test:** Item tagged with two systems counts once under its primary system, shows the secondary system as a label, and still matches filter by the secondary system.

### `AUD-18-04/06` — Plan / To do counter & shared package tile
* In `lib/screens/plan_page.dart`, display `"N must-do tasks"` for the counter and `"M tasks · K done"` on package rows using a single shared package tile across Plan and Wishlist.
* **Test:** A package with 3 tasks shows `"3 tasks"` on the row and counts toward the task counter consistently.

### `AUD-18-05` — Dialog controller disposal
* Dispose `TextEditingController` instances when closing the maintenance-done dialog (`maint.dart`) and rates dialog (`rates.dart`).
* **Test:** `flutter analyze` clean plus repeated open/close lifecycle test without disposed-controller errors.

### `BB-06` — Three-outcome import transaction reporting & late settlement
* Report three distinct outcomes instead of assuming non-confirmation means failure:
  * **Confirmed:** lists written items.
  * **Not confirmed yet:** states it may still save on the server, advises checking the car before re-importing, and surfaces a late notice/error if the transaction resolves later.
  * **Failed:** states nothing was written by that part.
* For multi-part runs where one part fails or remains unconfirmed after another succeeds, report each part's outcome clearly; re-running the preview remains safe and idempotent.
* **Test:** Slow transaction hook yields `"not confirmed yet"` (never `"nothing imported"`), late completion emits a notice, failure yields `"failed"`, and two-part run with second part failing reports partial completion with first part's writes intact.

## 3. Verification Pack Request

Deliver `v0.21.0` with:
* A change report (including owner verification steps `V-23`).
* Full `flutter analyze` and `flutter test` results (at least one dedicated regression test per item).
* Code and test diffs so Gemini can run the independent audit and you can run `V-23` on disposable/test data.