# MK's Garage — Supplementary Verification of Batch B (v0.20.0)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Target Release:** `v0.20.0` (`002e03a`, PR 51, branch `batch-b`, baseline `74a3717`)

* **Date:** 2026-12-07

* **Mode:** Read-only supplementary audit & QA verification (preserves `batch-b-gemini-verification-v0_20_0.md`; no repository edits or production data modifications)

## 1. Executive Summary

| ID | Verdict | Severity | Summary |
|---|---|---|---|
| **BB-01** | Confirmed | Medium-High | `Store.applyImport` recomputes `settingsPlanFor(p, old)` against live car data and applies `choices.fields['car/faiz'] == true` without verifying that the car's setting did not change after the preview. |
| **BB-02** | Confirmed | Medium | `choices.confirmed` stores target `docId`s rather than `(inId, docId)` pairs; the duplicate-row regression test passes via 1-to-1 `same` matching (`cands.length == 1`) rather than multi-row candidate disambiguation. |
| **BB-03** | Not a defect | Low / Not a Defect | `_merge` preserves non-Excel/app-owned fields on matched records, and `resolve()` only redirects planned/unresolved IDs (`budget`, `lines[].costIds`) or blocks rows dependent on left-out records. |
| **BB-04** | Confirmed (with nuance) | Medium-High | Apply-time `current` (`_xlRecord`) and `keyTaken` (`_xlRecords`) read in-memory `Store` listener state rather than server snapshots or a transaction, leaving a window for un-synced or mid-commit remote changes. |
| **BB-05** | Partially confirmed | Medium | `mergeLineLinks` never guesses on repeated or missing line text and surfaces warnings via `DiffKind.linksAtRisk` and UI text, but taking Excel (`pick == true`) replaces `lines` under a single field choice and drops unresolved `costIds`. |

---

## 2. Detailed Findings (`BB-01` through `BB-05`)

### BB-01 — Stale Financial Settings Decisions

* **Verdict:** Confirmed
* **Source File & Line References:**
  * `lib/store.dart`: `Store.applyImport` computes `final old = car(id);` and calls `settingsWrites(settingsPlanFor(p, old), choices)`, spreading `...settings` into the car document write without checking whether `old?[field]` changed since the preview.
  * `lib/reimport.dart`: `settingsPlan` evaluates `SettingCase` (`same`, `appOnly`, `excelOnly`, `conflict`, `fill`) against `car?[f]`, `excel[f]`, and `car?['xlSettings']`; `settingsWrites` returns `take = true` for `excelOnly` or `conflict` whenever `choices.fields[s.choiceKey] == true`.
  * `lib/screens/import_page.dart`: `_ImportPageState` caches `settingsReview` at preview time while `choices.fields` stores boolean choices.
* **Concrete Reproduction Scenario / Counterexample:**
  1. Car `p` has `faiz = 0.40` and `xlSettings = {'faiz': 0.40}`. Workbook has `faiz = 0.42`.
  2. Preview marks `faiz` as `SettingCase.excelOnly` (`needsChoice == true`). The owner chooses *Take Excel* (`choices.fields['car/faiz'] = true`).
  3. Before import executes, another device updates `faiz` on car `p` to `0.45`.
  4. Import runs. `applyImport` evaluates `settingsPlanFor(p, old)` against the updated `old` (`faiz: 0.45`). Because `choices.fields['car/faiz'] == true` is still set, `settingsWrites` can still emit `faiz: 0.42` and overwrite `0.45` without a fresh review.
* **Severity Assessment:** Medium-High — silent overwrite of a newer remote financial setting after an earlier approval risks corrupting valuation/cost settings.
* **Recommended Correction & Regression Test:**
  * Record the previewed `app` value alongside the setting choice and skip/report the setting if `old?[s.field]` changed between preview and apply.
  * Add a test in `test/batch_b_test.dart` changing `faiz` from `0.40` to `0.45` after selecting *Take Excel* (`0.42`) and verifying `0.45` is not silently overwritten without re-review.

### BB-02 — Candidate Confirmation Identity

* **Verdict:** Confirmed
* **Source File & Line References:**
  * `lib/reimport.dart`: `_match` builds `RowPlan`s with `inId` and `docId`, populates `alternatives` (`RowPlan.candidates`), and `importApply` checks `choices.confirmed.contains(c.docId)` and `choices.addAsNew.contains(r.inId)`.
  * `lib/screens/import_review.dart`: Candidate checkboxes update `ch.confirmed` by `c.docId` and compute `taken` from `same` and `matched` rows.
  * `test/batch_b_test.dart`: `'reordered and duplicate rows: no wrong link, no duplicate'` constructs two identical rows `d` and two `AppRecord`s `d1`, `d2`, adds `'d1'` to `confirmed`, and checks writes to `['d1', 'd2']`.
* **Concrete Reproduction Scenario / Counterexample:**
  * **Overlapping candidate sets**: If incoming row `R1` (`inId: 'r1'`) has candidates `['a', 'b']` and incoming row `R2` (`inId: 'r2'`) has candidates `['a', 'c']`, `choices.confirmed` is keyed only by `docId` rather than `(inId, docId)`, and `taken` does not block `a` for `R2` solely because `R1` selected `a`.
  * **Duplicate-row test counterexample**: In `test/batch_b_test.dart`, each of the two rows `d` matches `exact` with a single candidate (`cands.length == 1`, `uncertain: false`), so both rows execute as `RowStatus.same` rather than disambiguating two multi-candidate `uncertain` rows via a single confirmation.
* **Severity Assessment:** Medium — `docId`-only confirmation tracking lacks explicit `(incomingRowId, candidateDocId)` scoping, and the duplicate-row test validates 1-to-1 `same` matching rather than multi-row candidate ambiguity.
* **Recommended Correction & Regression Test:**
  * Scope candidate confirmation to `(inId, docId)` and prevent a candidate confirmed for one row from remaining available to another uncertain row.
  * Add a regression test with two multi-candidate `uncertain` rows sharing candidates and assert that confirming only one leaves the other undecided and skipped.

### BB-03 — Existing Reference Redirection

* **Verdict:** Not a defect (for existing app associations on matched records; `redirect` applies only to planned/unresolved row IDs)
* **Source File & Line References:**
  * `lib/reimport.dart`: `_owned` extracts only `xlFields[k]!`, and `_merge` preserves existing app record fields outside the selected Excel/merged fields.
  * `lib/reimport.dart`: `importApply` sets `redirect[r.docId]` only inside the `RowStatus.uncertain` branch (to `id` when `addAsNew`, or `c.docId` when `picked.length == 1`), and `resolve()` rewrites `budget` and `lines[*]['costIds']` only when referencing blocked or redirected planned IDs.
* **Concrete Reproduction Scenario / Counterexample:**
  * When an incoming Excel row matches an existing app `Job` or `Cost` record that already holds app-originated fields or associations not targeted for overwrite/redirection, `_merge` retains those fields and `resolve()` does not arbitrarily re-point unrelated existing app links; when a dependent imported row references an uncertain/redirected row (`b1 -> bb`) or a blocked row, `resolve()` redirects to the chosen target or skips the dependent row.
* **Severity Assessment:** Not a defect (Low) — `resolve()` appropriately prevents dangling/wrong links from blocked or redirected planned rows without clobbering unrelated existing app state.
* **Recommended Correction & Regression Test:**
  * No functional change required; add a regression test confirming an existing app-side association on a matched target record stays intact during import.

### BB-04 — Concurrency Protection

* **Verdict:** Confirmed (with architectural nuance between fake-DB tests and real Firestore/emulator behavior)
* **Source File & Line References:**
  * `lib/store.dart`: `Store.applyImport` passes `current: (k, docId) => _xlRecord(id, k, docId)` and `keyTaken: (k, key) => _xlRecords(id, k).any((d) => '${d['srcKey'] ?? ''}' == key)`, reading from in-memory `Store` listener maps (`costsOf`, `budgetOf`, `maintOf`, `jobsOf`), and commits via `_commit` (`WriteBatch`).
  * `test/batch_b_test.dart`: The integration test awaits `settleDown()` after updating `x1` in `FakeFirebaseFirestore` before running `applyImport`.
* **Concrete Reproduction Scenario / Counterexample:**
  1. Preview runs against `x1`.
  2. A remote update to `x1` or a remote write with `srcKey = 'Harcamalar/No 9'` occurs in Firestore, or between validation and commit, before `Store`'s listener has delivered the update to memory.
  3. Because `_xlRecord` and `_xlRecords` read local listener state rather than server reads/transactions at apply time, an un-synced remote edit or concurrent write can slip past `stale(r)` / `keyTaken(...)`.
* **Severity Assessment:** Medium-High — in-memory listener checks do not guarantee protection against un-propagated remote changes or real multi-device/emulator contention.
* **Recommended Correction & Regression Test:**
  * Verify target/key records against server/transactional reads at apply time where feasible, and add a Firestore emulator / un-settled remote-change test to separate listener-level coverage from server/emulator guarantees.

### BB-05 — Unresolved Cost-Link Removal

* **Verdict:** Partially confirmed
* **Source File & Line References:**
  * `lib/reimport.dart`: `mergeLineLinks(excelLines, appLines)` carries `costIds` only when normalized text appears once in linked app lines and once in Excel lines, flagging repeated texts as `ambiguous` and removed linked lines as `lost` without guessing; `_row` marks Excel-only line changes with `!mergeLineLinks(...).safe` as `DiffKind.linksAtRisk`; `_merge` replaces `data['lines']` with `mergeLineLinks(...).lines` when `pick == true`.
  * `lib/screens/import_review.dart`: Displays a warning listing `lost` and `ambiguous` lines when `d.field == 'lines'` and `!m.safe`, paired with the `Later` / `Keep app` / `Take Excel` segment.
* **Concrete Reproduction Scenario / Counterexample:**
  1. An app `Job` has duplicate `"Bolt"` lines (`costIds: ['c1']` on one) or a removed linked line `"Clamp"` (`costIds: ['c2']`).
  2. `mergeLineLinks` refuses to guess (`ambiguous` / `lost` populated; `costIds` omitted on ambiguous/lost lines).
  3. In the review UI, choosing *Take Excel* on the `Lines` diff accepts Excel's line list and discards unresolved `costIds` on `lost`/`ambiguous` lines under that single field decision rather than per-link confirmation.
* **Severity Assessment:** Medium — the no-guessing rule and warning text are sound, but single-toggle *Take Excel* acceptance still drops unresolved `costIds` without an explicit per-link confirmation step.
* **Recommended Correction & Regression Test:**
  * Keep `mergeLineLinks`'s no-guessing rule intact, require explicit acknowledgment when `lost` or `ambiguous` cost links exist before overwriting `lines` with *Take Excel*, and test mixed unambiguous + ambiguous/removed linked lines together.