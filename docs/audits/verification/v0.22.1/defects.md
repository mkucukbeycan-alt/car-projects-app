# Defects confirmed in integration verification (v0.22.1)

Found on the Firestore emulator with two independent clients ([README](README.md)). Per the board's 19:42Z approval, each is documented **before** any correction: reproduction, impact, severity, proposed correction. **No fix is implemented.** A corrective release needs the owner's go and board review; until then the freeze holds.

Severity scale used: **High** = data that should stay is lost or a total is wrong without any warning, in normal use. **Medium** = the same, but only with two devices or an offline device at the same moment, or recoverable from a visible warning. **Low** = wrong wording or a missing record of what happened, no data lost.

Common cause of IV-01, IV-04, IV-05: the app decides "nothing links to this / this is untouched" from a reading taken earlier (a server read in IV-01, the device's own cached copy in IV-04/05) and does not check it again in the same atomic write that deletes. A link or edit that lands in between is not seen. IV-02 is the same pattern for "this source key is not used yet".

---

## IV-01

**Re-import deletes a purchase that another device linked after the server check** (BA-V4 / BB-V3, audit ARC-11 follow-up)

- **Reproduction** (scenario `BAV4`): Mustang has purchases No 5 "Mega fuse 175A" and No 6. The workbook loses row 5 and the owner ticks its deletion in the import preview. Device A starts the import: it reads the car's records and the links to them from the server (none for No 5). Before A writes (hook `beforeImportWrite`), device B creates inventory part `i1` with `costCar: m, cost: <No 5 id>`. A then runs its write transactions.
- **Observed:** A reports `confirmed, deleted 1`. Purchase No 5 is gone; part `i1` still points at it.
- **Expected:** the purchase is kept and listed as "used by …"; B's link survives.
- **Code:** `lib/store.dart` `applyImport`: the delete list is filtered with `view.links` (read before the hook) and the write transaction checks only that the purchase itself is unchanged (`_sameMap(s.data(), exp)`), not what links to it. Firestore client transactions cannot run the link queries.
- **Impact:** the purchase's amount drops out of the car's totals; the physical part loses its cost (Data checks › Broken links shows "Part: … purchase <id>"). Needs two devices (or two tabs) acting within the same seconds, and the owner must already have ticked that row for deletion.
- **Severity: Medium.**
- **Proposed correction (needs approval; touches `lib/`):** two-step delete. (1) A transaction marks each record still unchanged with `deleting: <runId>`. (2) The links to the marked records are read again from the server. (3) Delete, in a transaction, only records still marked with this run and with no link; clear the mark on the rest and list them as "used by …". Every action that creates a link to a cost, job, wish or library item (fit part, make parts from a purchase, put on the shelf, link to budget line, Work done link, evidence) reads the target in a transaction and refuses while it carries a `deleting` mark. This adds one field, no new collection. Regression: this emulator scenario plus a unit test per link-creating action.

## IV-02

**The same new workbook row imported on two devices at once becomes two records** (BB-V2)

- **Reproduction** (scenarios `BBV2`, `BBV2x5`): an empty car; the same one-row workbook (No 9 "Ignition coil", 40) is imported on A, and on B in the gap between A's server check and A's write.
- **Observed:** two cost records with source key `Harcamalar/No 9`, each device reporting `confirmed, written 1`. 16 times in 24 attempts across four full runs; the other 8 attempts left one record (why the second write did not land there is not explained yet; it does not change the finding).
- **Expected:** one record; the second device lists the row as "key taken".
- **Code:** `applyImport` → `importApply(keyTaken: …)` checks the key against the server read taken before the hook. New rows get a random id (`newId`), and the transaction only checks that this random id does not exist yet, so it cannot see the other device's record.
- **Impact:** the purchase is counted twice in the car's totals until noticed. The next re-import shows the row as ambiguous ("not decided which record it is", ARC-15), so it does surface, but nothing warns earlier. Needs two imports of the same workbook running at the same moment. The board's interim rule (no concurrent imports on production data) already avoids it.
- **Severity: Medium.**
- **Proposed correction (needs approval):** option (a) one claim document per source key, `garage/{car}/xlkeys/{hash of kind + key}`, created inside the same transaction as the new record (`t.get` must show it missing), so a second device's transaction fails and its row is listed as "key taken". This is a new sub-collection under the car (not a root collection, so no clash with the diecast app), which the 19:26Z board message does not currently authorise. Option (b) derive the new record's id from the car and source key at creation; the id stays immutable afterwards, but this departs from the ADR rule that ids never come from content. Recommendation: (a). Regression: this scenario must give exactly 1 in 20 repeats.

## IV-03

**An interrupted car deletion is reported as "not deleted" although part of it was deleted, and leaves no run log** (BA-V3, deletion)

- **Reproduction** (scenario `BAV3del`): a car with 450 costs; device A deletes it and the second write batch fails (`commitBatch` hook: "connection lost").
- **Observed:** `deleteCar` returns `failed`; the screen (`car_editor.dart`) would show "The car was not deleted: Deleting the car was not saved to the server: Bad state: connection lost". On the server 400 of the 450 costs are already deleted; the car and 50 costs remain; no `migrations` log was written (the log is in the last batch), so Data checks › Past runs shows nothing. Deleting again (on B) finishes correctly.
- **Expected:** "The deletion stopped part way: 400 of 452 records were deleted. Delete the car again to finish." and a run log showing partial.
- **Code:** `Store.deleteCar` writes everything through `_commit` in batches of 400 with the log in the last one; `DeleteOutcome` documents "failed (then nothing was deleted)", which is not true for multi-batch deletes.
- **Impact:** no record the owner wanted to keep is lost (the owner had confirmed deleting the car), but the message is wrong: if the owner then decides to keep the car, most of its costs turn out to be gone most of its costs gone without explanation, and there is no log to show what happened. Needs a car with more than 400 records (costs, photos, notes etc. together) and a connection drop during the delete.
- **Severity: Low.**
- **Proposed correction (needs approval):** write the `car-files` log first (state `running`), record each batch as ok/failed in it (as `_commitLogged` already does for other runs), report `partial` with counts when some batches landed, change the screen message, and fix the `DeleteOutcome` comment. Files are still removed only after the whole deletion is confirmed (ARC-05 unchanged).

## IV-04

**"Back as an older entry" on an offline device deletes a Work done record that another device has edited** (BA-V1, ARC-04)

- **Reproduction** (scenario `BAV1maint`, second half): a maintenance entry moved to Work done (job `src: migrated`). Device A goes offline. Device B adds the odometer (km 95123) to that job. On A the owner taps undo; A reconnects.
- **Observed:** A reports `confirmed` with no reason to keep; the job, with B's km, is deleted on the server.
- **Expected:** the job is kept with the reason "km changed" (as happens when A is online — that half passes), or the undo refuses while offline.
- **Code:** `Store.undoMoveDone` evaluates `keepMovedJobReasons` against `jobsOf(car)`, the device's cached copy, and the delete is a plain batch, not a transaction that re-reads the job.
- **Impact:** a service record's later details (km, cost lines, notes) entered on another device are lost. Needs one device offline and the other editing that exact job.
- **Severity: Medium.**
- **Proposed correction (needs approval):** do the undo in a transaction that reads the job (and the maintenance item) from the server, re-runs `keepMovedJobReasons` on what it read, and only then deletes; offline, the transaction fails and the screen says "needs a connection, nothing changed". Incoming links (wish.job, library jobs, other maintenance items) re-read from the server before the transaction, as in ARC-11.

## IV-05

**Undo of a document copy on an offline device deletes a library document that another device has just used as evidence** (BA-V2, ARC-07)

- **Reproduction** (scenario `BAV2`): a document copy run in the old log format (no snapshots). B links d1 to a second car and edits d2's old car record (A sees both). A goes offline; B sets d4 as Factory-vs-now evidence. A runs undo; A reconnects.
- **Observed:** d1 and d2 kept and reported ("linked to another car", "edited since the copy"), d3 removed (correct); **d4 deleted**; the evidence line now points at a missing document (Data checks › Broken links).
- **Expected:** d4 kept and reported "used as evidence", or the undo refuses while offline.
- **Code:** `Store.undoDocCopy` checks `_libUsedAsEvidence` and the other reasons against the cached `cars`/`library`, then deletes in a plain batch.
- **Impact:** the copy is removed but the original car document record remains, so the file and its details survive; what is lost is the evidence link and any edit made on the copy. Needs one device offline and the other linking that document.
- **Severity: Low to Medium.**
- **Proposed correction (needs approval):** read the library items, the cars' spec lines and the old car records from the server at the start of the undo (failing with "needs a connection" when offline), and delete each copy in a transaction that re-reads it and checks it is unchanged. Same pattern as IV-04; the two can ship together.

---

## Proposed corrective release (for decision, not started)

One release, "v0.22.2 integration corrections", containing IV-01, IV-02 (a), IV-03, IV-04, IV-05, each with the emulator scenario as its regression test plus unit tests, and the register updated with these IDs. It adds one field (`deleting`) and, for IV-02 (a), one per-car sub-collection; no migration of existing data, no finance formula change. Alternatively the owner may accept any of them as a documented limitation (disposition D4): IV-02 is already avoided by the "no concurrent imports" rule, and IV-04/IV-05 need an offline device at the same moment.
