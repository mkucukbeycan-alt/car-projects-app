# MK's Garage — Gemini Independent Verification of Batch B Corrections (v0.20.1)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)
* **Target Release:** `v0.20.1` (`70e1af2`, PR 52, branch `batch-b-corrections`, base `36d2064` / `v0.20.0`)
* **Date:** 2026-12-07
* **Mode:** Read-only audit & QA verification (no repository edits or production data modifications performed)

## 1. Scope & Verification Basis

This report verifies Claude's Batch B follow-up corrections (`BB-01` through `BB-05`) against the `v0.20.1` verification pack (change report, code diff across `lib/` and `pubspec.yaml`, and `test/batch_b_corrections_test.dart`). Static inspection and test review confirm `flutter analyze` has zero issues and `230` tests pass (`210` prior tests plus `20` new tests in `test/batch_b_corrections_test.dart`, alongside updates to `test/batch_b_test.dart` and `test/phase2_test.dart`).

Because `fake_cloud_firestore` runs transactions without real Firestore concurrency isolation, Firestore emulator checks (`BB-V1`–`BB-V4` and `BA-V1`–`BA-V6`) and device/web UAT (`V-22`) remain open for integration sign-off.

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Verification Status | Key Technical & QA Observations |
| --- | --- | --- | --- |
| **BB-01** | `v0.20.1` (`70e1af2`) | Verified (with emulator caveat) | `Store.applyImport` accepts the reviewed `settings` plan (`settingsReview`) and evaluates `settingsApply(reviewed, now, choices)` inside the car transaction; any setting whose value or `xlSettings` baseline changed after preview is neither written nor re-baselined and is reported in `skipped`. |
| **BB-02** | `v0.20.1` (`70e1af2`) | Verified (with emulator caveat) | Every sheet row receives a unique `RowPlan.rowId` (`${k.name}#$i`); `ReimportChoices` replaces `confirmed` with per-row `picked` (`rowId -> docId`) and `addAsNew` (`rowId`); `fieldKey` scopes uncertain candidate choices by `${r.rowId}>${r.docId}/$f`; `importApply` enforces one-row/one-record claims and `import_review.dart` disables records picked elsewhere (`Picked for another row`). Verified against genuine overlapping candidate sets (`{A, B, C}` and `{B, C}`). |
| **BB-03** | `v0.20.1` (`70e1af2`) | Verified (with emulator caveat) | `XlWrite.deps` and `importApply.resolve()` isolate sheet-originated `budget` and `lines[*].costIds` references (redirecting or blocking on left-out dependencies) from app-carried `costIds` on merged job lines (which remain untouched). Confirmed with both the failing-on-v0.20.0 app-link case and the sheet-link redirection case. |
| **BB-04** | `v0.20.1` (`70e1af2`) | Verified (with emulator caveat) | `_importView` reads target records and incoming links via `serverGet`, aborts cleanly with nothing written on read failure, and commits car and record/delete writes in transactions (`100` records per batch) checking `expected` (`null` for new records, exact prior map for existing/deleted records) and propagating blocked dependencies to dependent sheet rows. |
| **BB-05** | `v0.20.1` (`70e1af2`) | Verified (with emulator caveat) | When `mergeLineLinks` detects `lost` or `ambiguous` cost links on a job's `lines` diff (`fromExcel`, `conflict`, or `noBaseline`), `import_review.dart` requires an explicit separate checkbox (`ReimportChoices.linksAck`) when `Take Excel` is selected; without it, `_merge` leaves `lines` and its baseline unchanged and records a `lines not updated` note. |

## 3. Documented Remaining Limitations & Open Integration Checks

* **Emulator Concurrency & Offline Checks**: `BB-V1`–`BB-V4` (concurrent key insertion between server check and write transaction, concurrent incoming link creation before delete transaction, multi-transaction interruption >100 records, and offline refusal) remain open for Firestore emulator testing alongside `BA-V1`–`BA-V6`.
* **Owner UAT (`V-22`)**: Run the five `V-22` verification steps on disposable/test data prior to final owner acceptance.