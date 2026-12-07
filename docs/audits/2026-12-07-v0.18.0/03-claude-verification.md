# MK's Garage: Claude's verification of the v0.18.0 board audit

**Baseline:** v0.18.0, main `eabde36` · **Date:** 2026-12-07 · **Inputs:** Gemini independent technical audit (v0.18.0) and ChatGPT board audit (v0.18.0)
**Status:** verification only. Nothing has been changed in code or data. Every proposed change below waits for Mehmet's approval.

Dispositions:
- **Confirmed**: the code does what the finding says.
- **Partly**: the code behaves as described, but the impact or reach is narrower, or part of the finding does not hold.
- **Design**: works as decided, so this is the owner's choice and not a defect.
- **Not live**: correct about the code, but not reachable with today's data.

Line numbers refer to `eabde36`.

## 1. Summary

| ID | Severity (board) | Disposition | Schema/data change? | Proposed batch |
|---|---|---|---|---|
| ARC-03 | High | Confirmed | Adds one field on future merges | A |
| ARC-04 | High | Confirmed | No | A |
| ARC-05 | High | Confirmed | No | A |
| ARC-07 | High | Confirmed | No | A |
| ARC-08 | High | Confirmed (status); partial failure is theoretical at today's sizes | No (log status values only) | A |
| ARC-11 | High | Confirmed | No | A |
| ARC-12 | Med-High | Partly (all records are loaded; risk is a library listener that failed) | No | A |
| ARC-13 | High | Partly (stale preview / double run only) | No | A |
| AUD-18-01 | High | Not live (a car can only be USD or EUR) | No | A (one-line consistency fix) |
| ARC-09 | Med-High | Confirmed for margin/interest/withholding; job lines are surfaced as a conflict but all-or-nothing | No | B |
| ARC-15 | Med-High | Confirmed | No | B |
| ARC-06 | Med-High | Partly: ADR wording gap, not a calculation gap | No | C |
| ARC-10 | Medium | Confirmed | No | C |
| ARC-14 | Med-High | Partly: links kept as provenance, not navigable; one level is by design | No | C |
| AUD-18-02 | Medium | Confirmed (same editor session only) | No | C |
| AUD-18-03 | Medium | Confirmed (by design, but the count is confusing) | No | C |
| AUD-18-04/06 | Medium | Partly: the counter counts tasks while the rows show packages | No | C |
| AUD-18-05 | Low | Confirmed (two dialog controllers) | No | C |
| UX-02 | Med-High | Partly (the title is year/make/model, not the car's name) | Optional new flag | D |
| UX-01 | Medium | Improvement | No | D |

None of the proposals migrates existing records. Every fix changes how future actions behave, and adds tests.

## 2. Batch A: data safety (recommended first)

### ARC-03: undoing a combine overwrites later edits (Confirmed)
- **Evidence:** `lib/packages.dart:146-161` and `uncombineData` return `keepBefore`, a full copy of the survivor before the merge. `lib/store.dart:622-635` `undoCombine` uses a full `set` on both records. A note, status, link or package change made to the survivor after the merge is lost on undo.
- **Proposal:**
  - When combining, also store `keepAfter` on the merged record. This is what the survivor looked like right after the merge.
  - On undo, restore only the fields that still equal `keepAfter`.
  - List the fields changed since the merge, and let Mehmet choose for each one: keep the current value or go back.
  - If the survivor was deleted, or the merged record has itself been merged again (a chain), undo is refused with the reason.
  - For merges made before this fix there is no `keepAfter`. Undo then shows every field where the current survivor differs from `keepBefore`, and asks.
- **Tests:**
  - combine → edit the survivor's note → undo keeps the note;
  - a status changed since the merge is asked about;
  - a deleted survivor is refused;
  - a chained merge is refused;
  - an old merge without `keepAfter` asks for every differing field.
- **Migration impact:** none. The new field is written only on new merges. The existing AOS and coolant merges keep working through the "asks" path.

### ARC-04: undoing a moved maintenance tick can delete an enriched Work done record (Confirmed)
- **Evidence:** `lib/store.dart:573-597`. The record is deleted when `src == 'migrated' && lines.isEmpty`. This does not check:
  - km, note, date or title edited since;
  - other maintenance items in `maint[]`;
  - incoming links (wish `job`, photos, evidence).
- **Proposal:** delete only when the record is still exactly as it was made. That means:
  - same date and title;
  - `maint == [m.id]`;
  - no km or note added;
  - nothing links to it.
  Otherwise keep the record, remove only this item's link, and tell Mehmet it was kept and why. The original tick (including a year-only date) comes back exactly as stored.
- **Tests:** untouched → deleted; km added → kept and unlinked; linked to two items → kept; a wish pointing at it → kept; a year-only tick is restored unchanged.
- **Migration impact:** none.

### ARC-05: car files are removed while the deletion is only pending (Confirmed)
- **Evidence:** `lib/store.dart:836-848`. Cleanup is skipped only on `SyncState.failed`. A `pending` deletion (offline) goes straight on to irreversible Storage removal.
- **Proposal:**
  - Remove files only when the deletion is `confirmed`.
  - When it is pending, keep the files and say "Files kept until the deletion reaches the server". The existing Retry in the car editor (`cleanupCarFiles`) then does the cleanup.
- **Tests:** pending → no file removed and the outcome says so; confirmed → files removed as today; failed → nothing.
- **Migration impact:** none.

### ARC-12: shared-file protection uses loaded records (Partly)
- **Evidence:** `lib/store.dart:874-892` `_filesInUse` reads memory.
  - All cars, and each car's photos and documents, are watched from start (`lib/store.dart:190-335`), so normal use is complete.
  - Library items copied from the Porsche still use files in `users/{uid}/cars/{porsche}/docs`. They are protected only because the library list is in memory.
  - If the library listener failed (offline cold start), that list is empty, and deleting the Porsche would remove files the library still uses.
- **Proposal:**
  - Before file cleanup, read the library, the other cars, and their photos and documents from the server (not the local cache).
  - If any read fails, keep all files and report that the cleanup can be retried.
- **Owner decision needed (open question 4 in the ADR):** today, a document linked only to the deleted car stays in the Library as a general document, and its file is kept. Keep this behaviour?
- **Tests:** a library item using a file in the deleted car's folder → file kept; the server read fails → nothing removed.
- **Migration impact:** none.

### ARC-07: undoing the spare-part and document copies ignores later changes (Confirmed)
- **Evidence:**
  - `lib/store.dart:1263-1275` `undoSpareCopy` deletes every copied inventory item. It does this even if the item was since fitted to a car, moved, linked to a purchase, or referenced from a build-sheet line (`BuildItem.items`).
  - `lib/store.dart:1405-1422` `undoDocCopy` deletes a library item when its old car record exists. It does not check whether the copy was since linked to a second car, edited, or used as evidence (`lib:` refs in spec lines and photos).
- **Proposal:**
  - Undo removes only copies that are unchanged since the copy and that nothing links to.
  - Others are skipped and listed by name.
  - The run is marked "partly undone (N kept)" instead of "undone".
- **Tests:**
  - a fitted copy is kept;
  - a copy linked from the build sheet is kept;
  - a library copy linked to a second car is kept;
  - a copy used as spec evidence is kept;
  - an untouched copy is removed;
  - the status says partly undone.
- **Migration impact:** none.

### ARC-08: multi-batch writes and migration status (Confirmed for status)
- **Evidence:**
  - `lib/store.dart:1458-1475` commits batches of 400 independently.
  - Migration logs are set to `done` when the state is not failed, including `pending` (`1258`, `1368`, `1395`, and `1076` for source keys).
  - Today's largest runs are well under 400 operations: Porsche documents 15, source keys about 365 split by car. So a partial batch failure is theoretical now, but the status is wrong when offline.
- **Proposal:**
  - Write `done` only when confirmed. Write `pending` when offline, and update it when the write settles.
  - When more than one batch is needed, record per-batch results and set `partial` if any failed.
  - All runs already write the same ids, so running them again is the recovery. The change report will say that runs are not atomic across batches.
- **Tests:** a pending run shows pending; second-batch failure → `partial`, and the first batch's records are listed; repeating the run is idempotent.
- **Migration impact:** none. Existing logs keep their status.

### ARC-11: re-import deletion guard misses newer links (Confirmed)
- **Evidence:** `lib/reimport.dart:519-532` `linkedIds` covers only:
  - cost→budget;
  - wish→budget;
  - job line→cost.

  It misses:
  - inventory items and shelf items that point to a purchase (`costCar` + `cost`, possibly from another car's view);
  - Work done records that point to maintenance items (`Job.maint`);
  - wishes pointing to a job (`job`).

  So removing a row from the workbook and ticking delete in the preview could leave those links broken. Ids are prefixed per kind (`m1`, `b1`…), so cross-kind collisions within a car are unlikely, but the check should be typed anyway.
- **Proposal:**
  - Typed references `kind:car:id`, built from every collection.
  - In the preview, a linked row cannot be ticked for deletion, and the reason is shown (for example "used by 2 inventory parts").
  - The same check is rebuilt at apply time.
- **Tests:** a cost used by an inventory item, a shelf item, or an item in another car's inventory is not deletable; a maintenance item used by Work done is not deletable; the reason text is shown.
- **Migration impact:** none.

### ARC-13: document copy can overwrite after a stale preview (Partly)
- **Evidence:**
  - `lib/integrity.dart:303-329` correctly skips already-copied ids and clashes.
  - `lib/store.dart:1377-1403` then writes with a plain `set`. A preview opened before an earlier run on another device, or a double tap, would overwrite a library copy edited since.
  - `removeCopiedCarDocs` (`1431-1450`) checks only that the copy points back. However, the old record cannot be edited through the app after copying, because Documents shows the library copy.
- **Proposal:**
  - Run the copy in a Firestore transaction that re-reads each library id and skips any that now exist, reporting them as clashes.
  - "Remove old" removes a car record only when its fields equal the library copy (ignoring `cars`/`legacy`). Others are listed and kept.
- **Tests:** a library item created after the preview is skipped and not overwritten; running twice is a no-op; a differing old record is kept by Remove old.
- **Migration impact:** none.

### AUD-18-01: `jobTotal` currency (Not live)
- **Evidence:**
  - `lib/screens/jobs.dart:20-35` picks `v.eur`, otherwise `v.usd`.
  - `lib/models.dart:87` reads a car's currency as `EUR` or `USD` only, so a TL car cannot exist today. TL is used only for garage running costs.
- **Proposal:** use `v.inCur(car.currency)` for consistency (one line), plus a test with an EUR car.
- **Migration impact:** none.

## 3. Batch B: re-import authority

### ARC-09: re-import ownership (Confirmed for financial settings, partly for job lines)
- **Evidence:**
  - `lib/store.dart:1003-1006` writes `faiz`, `margin` and `stopaj` on every import, outside the reviewed choices. An interest rate or margin changed in the app is replaced by the workbook's value without being shown.
  - Job `lines` is one Excel-owned field (`lib/reimport.dart:54`). The 3-way check does show a conflict when both sides changed, but choosing Excel replaces the whole array, including cost links added in the app.
- **Proposal:**
  - Show the three settings as reviewed rows with the same baseline logic: changed in the app only → kept; changed in both → asked.
  - For job lines, when Excel wins, keep each line's `costIds` where the line text still matches. Lines that no longer match are listed with their links before you accept.
- **Owner question:** should the workbook stay the authority for interest, margin and withholding, or should the app's value win once edited?
- **Tests:** margin edited in the app plus an unchanged workbook → margin kept; changed in both → asked; a changed line text keeps the links of matching lines.

### ARC-15: ambiguous source identity, stale preview (Confirmed)
- **Evidence:**
  - `lib/reimport.dart:259-273`: when several app records share a key, the first is taken and the row is marked `uncertain`.
  - The preview lists uncertain rows, but you cannot choose which record is meant.
  - `applyImport` writes the plan as previewed, without checking whether a target record changed since.
- **Proposal:**
  - An uncertain row offers its candidate records, showing each one's date, amount and text. Nothing is written for that row until one is chosen.
  - At apply, each target record is compared with the data seen in the preview. Changed ones are left out and listed under "Changed since the preview, run it again".
- **Tests:**
  - duplicate identical rows;
  - reordered rows;
  - a renumbered No;
  - an edit between preview and apply → that row is skipped and listed.

## 4. Batch C: correctness and clarity

- **ARC-06 (Partly).**
  - Evidence: `lib/packages.dart:188-191` counts only the project's own must-do tasks.
  - Maintenance policies live in a separate collection and never enter. A wish cannot link to a maintenance item (no such field exists), so there is nothing to exclude.
  - The gap is the ADR-11 text, which speaks of "maintenance-linked work".
  - Proposal: correct the ADR text ("only tasks the owner puts in the project count; maintenance items never do"), and add a test that a must-do wish outside the project, and a maintenance item, do not change the percentage across garage, dossier and overview. No schema change and no title heuristic.
- **ARC-10 (Confirmed).**
  - Evidence: `lib/screens/maint.dart:50-102` offers an exact date or year only, and pre-fills today's km.
  - Proposal:
    - Use the shared historical date picker (day / month / year / unknown).
    - Pre-fill km only when the date is today; otherwise leave it blank.
    - An unknown date records the service without computing a next due date.
  - Tests: month date stored as `YYYY-MM`; past date → km empty; unknown → no due date.
- **ARC-14 (Partly).**
  - Evidence: `lib/packages.dart:137-139` moves the dropped record's budget or job only when the survivor has none. Otherwise they stay in the survivor's `also[]` provenance entry and on the merged record, so they are not lost, but you cannot open them.
  - Hierarchy: `parentChoices` (`31-39`) allows one level. Project → milestones is that one level, so ADR-10 and ADR-11 agree.
  - Proposal: show "Combined from" entries on the survivor with tappable budget and job links, display only (totals unchanged). Document "one level: package or project → tasks" in the ADR, plus a test for a cycle guard.
- **AUD-18-02 (Confirmed, minor).**
  - Evidence: `lib/screens/spec.dart:447-450` does not clear the change date when "Now" is emptied. Save drops it (`207`), but retyping in the same session brings it back.
  - Proposal: clear it when the field is emptied.
- **AUD-18-03 (Confirmed).**
  - Evidence: `lib/screens/notebook.dart:177-184` lists a multi-system open item under each of its systems.
  - Proposal: list it once under its main system, with the other systems shown as small labels.
- **AUD-18-04/06 (Partly).**
  - Evidence: `lib/screens/plan_page.dart:62-72`. The must-do counter counts tasks, while the list shows a package as one row.
  - Proposal: the counter says "N tasks", and the package row shows "3 tasks". Rendering is shared through one package tile widget.
- **AUD-18-05 (Confirmed, low).**
  - Evidence: the controllers in `maint.dart:52` and `rates.dart:18` are not disposed.
  - Proposal: dispose them after the dialog.

## 5. Batch D: presentation and review entry points

- **UX-02 (Partly).**
  - Evidence: `lib/screens/showcase.dart:90-100`. The title is year, make and model (not the car's own name), with no plate, VIN, costs or notes.
  - It does show fitted changed parts, Work done titles and before/after photos. Those can contain a plate in a picture, or private text typed into a title.
  - Proposal:
    - (1) A clear line on the presentation preview: "Photos and titles are shown as entered; nothing is blurred".
    - (2) Optional, needs approval because it adds a field: a "Leave out of presentation" switch on photos and Work done records.
    - No automatic image redaction.
- **UX-01 (Improvement).**
  - Proposal: a small "To review" strip on the car dossier with counts and links to the existing pages. It is hidden when every count is zero, and global tools stay in Settings. The queues are:
    - purchases not linked;
    - priced budget lines without work;
    - wishes that read as done;
    - older maintenance ticks;
    - possible duplicates.
  - No new data and no automatic changes.

## 6. Register housekeeping (ChatGPT §4)

The register `docs/audits/README.md` will get rows for ARC-03…15, AUD-18-01…06, UX-01/02 with these dispositions, plus a "Verified by" column that keeps developer-fixed, independently verified and owner-accepted separate.

Superseded checks to update:
- **V-1:** after Phase 4b, documents copied to the Library still keep their files in the car folder. These files must survive deleting that car, so the check should say "car folder empty except files the Library uses".
- **V-16:** the last sentence ("N of M planned jobs completed") is replaced by ADR-11: no percentage without a project; Mustang weighted by effort (V-19).
- **V-12 / V-18:** add the "partly undone" expectations from ARC-07.

## 7. Notes on the reconciliation figures in both reports

- Gemini's Porsche Harcamalar row (75 imported + 1 transformed) and Bakım_Planı row (39 + 1) total 147 rows. That agrees with the 2 transformed rows in Mehmet's report.
- "Unlinked purchases 0" for the Porsche needs a caveat, as ChatGPT says: it means none are flagged, not that every link is right.
- The Mustang's 174 flags are review items, not 174 missing parts.

## 8. What happens after approval

- One PR per approved batch, each with:
  - a version bump;
  - tests;
  - a change report in `docs/audits/` with the original IDs;
  - updated V-checks.
- Gemini can then verify against disposable data. A Firestore emulator suite is not in the repo today; the unit tests use a fake database. If emulator tests are wanted, that is a separate approval.
