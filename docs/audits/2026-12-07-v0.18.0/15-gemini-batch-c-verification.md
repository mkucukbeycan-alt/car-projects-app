# MK's Garage — Gemini Independent Verification of Batch C (v0.21.0)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Target Release:** `v0.21.0` (`e7ff0d7`, PR 54, branch `batch-c`, baseline `d5b413d` / `v0.20.1`)

* **Date:** 2026-12-07

* **Mode:** Read-only audit & QA verification (no repository edits or production data modifications performed)

## 1. Scope & Verification Basis

This report independently verifies Claude's Batch C implementation (`ARC-06`, `ARC-10`, `ARC-14`, `AUD-18-02`, `AUD-18-03`, `AUD-18-04/06`, `AUD-18-05`, and `BB-06`) against the Batch C authorization brief, ground rules, `v0.21.0` change report, code diff, and `test/batch_c_test.dart`.

Static inspection and test review confirm `flutter analyze` has zero issues and `247` tests pass (`230` prior tests plus `17` new tests in `test/batch_c_test.dart` and one updated heading assertion in `test/phase5b_test.dart`). No new Firestore collections, migrations, bulk data rewrites, finance formula changes, or AI features were introduced.

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Independent Status | Key Technical & QA Observations |
| ----- | ----- | ----- | ----- |
| **ARC-06** | `v0.21.0` (`e7ff0d7`) | Verified | ADR-11 point 4 clarified so only must-do milestones placed in the project count (excluding outside must-dos, nice-to-haves, maintenance items, Merged/Dropped items, and Work done history); `carProject` behavior verified for project-only counting and `null` return when no project exists. |
| **ARC-10** | `v0.21.0` (`e7ff0d7`) | Verified | `askDone` uses `pickHistDate`; `kmPrefill` pre-fills `carKm` only when `date == today`, clears pre-filled km when switching away from today, keeps unknown/partial dates (`YYYY`, `YYYY-MM`) without fabricating deadlines, and avoids updating car odometer from undated records. |
| **ARC-14** | `v0.21.0` (`e7ff0d7`) | Verified | `combinedFrom` and `_combinedFrom` expose `also[]` items with tappable budget and Work done links as display-only without double-counting totals; `canNest` and `parentChoices` enforce one-level nesting and reject self-nesting, items with children, depth > 1, and stored loops. |
| **AUD-18-02** | `v0.21.0` (`e7ff0d7`) | Verified | `specChangeDate` immediately clears `tarih` when `now.trim().isEmpty` both during editing (`onChanged` in `lib/screens/spec.dart`) and on save, preventing old dates from reappearing when retyping. |
| **AUD-18-03** | `v0.21.0` (`e7ff0d7`) | Verified | `groupByMainSystem` groups open notebook items once under their main system in `systems` order; `_NoteTile` displays `'also ...'` labels for secondary systems, and `_match` searches both `system` and `also`. |
| **AUD-18-04/06** | `v0.21.0` (`e7ff0d7`) | Verified | `taskCount` and `packageSummary` unify task counting and summary text (`"M tasks · K done"`) across `WishTab`, `WishPackageTile`, and `PlanTab` (`"Must-do tasks"` and `"Must do (N tasks)"`). |
| **AUD-18-05** | `v0.21.0` (`e7ff0d7`) | Verified | `disposeAfterDialog` defers controller disposal by `1` second so closing animations complete cleanly; verified in unit and repeated open/close widget tests with zero exceptions. |
| **BB-06** | `v0.21.0` (`e7ff0d7`) | Verified (with emulator/restart caveat) | `ImportRun` (`confirmed`, `partial`, `pending`, `failed`), updated `import_page.dart` dialogs/snackbars, and `Store.notice` on `CarsPage` distinguish unconfirmed slow transactions from failures and surface late completion/refusal notices. |

## 3. QA & Integration Caveats Before Final Sign-Off

* **Firestore Emulator & Concurrency**: `BA-V1…V6` and `BB-V1…V5` remain open for real Firestore emulator verification (transaction isolation, real network timeouts, and concurrent writes).
* **Restart Persistence for Unconfirmed Imports**: As documented in `v0.21.0`, `Store.notice` reports late settlement while the app session stays open; after a cold restart, the owner should check the car and re-run the preview as instructed in `V-23`.
* **Owner UAT (`V-23`)**: Run the eight `V-23` checks on disposable/test data before recording final owner acceptance.