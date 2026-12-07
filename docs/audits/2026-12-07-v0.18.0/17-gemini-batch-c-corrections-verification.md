# MK's Garage — Gemini Independent Verification of Batch C Corrections (v0.21.1)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Target Release:** `v0.21.1` (`a95b8d4`, PR 55, branch `batch-c-corrections`, base `6c733b0` / `v0.21.0`)

* **Date:** 2026-12-07

* **Mode:** Read-only audit & QA verification (no repository edits or production data modifications performed)

## 1. Scope & Verification Basis

This report independently verifies Claude's Batch C follow-up corrections (`BC-01`, `BC-02`, and `BC-03`) against the `v0.21.1` verification pack (change report, code diff across `lib/` and `pubspec.yaml`, and `test/batch_c_corrections_test.dart`).

Static inspection and test review confirm `flutter analyze` has zero issues and `255` tests pass (`247` prior tests plus `8` new tests in `test/batch_c_corrections_test.dart`). No new Firestore collections or stored fields, migrations, record rewrites, finance formula changes, or AI features were introduced.

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Independent Status | Key Technical & QA Observations | 
| ----- | ----- | ----- | ----- | 
| **BC-01** | `v0.21.1` (`a95b8d4`) | Verified | `undatedDone` collects linked `Job` records without a valid historical date; `Due.undated` preserves the dated due calculation without inventing dates; `dueText` appends `"uncertain: N service(s) with no date"`; and `_MaintEditorState` lists undated records with km (if present) and `"not used for the due date; it may be more recent"`, with tap-to-open navigation into `JobEditor`. | 
| **BC-02** | `v0.21.1` (`a95b8d4`) | Verified | `packageSummary` excludes both `merged` and `Dropped` children to align with `taskCount` (`countable`), formatting `"N tasks · K done"` and appending `"· D dropped"` separately so dropped items do not inflate task counts or remain hidden. | 
| **BC-03** | `v0.21.1` (`a95b8d4`) | Verified (with emulator caveat) | `Store.applyImport` records confirmed car-level changes in `ImportOutcome.saved` (new car name, confirmed Excel car settings, and newly added project tags—excluding routine `importFile`/`importedAt` metadata), marks runs `ImportRun.partial` when `written + deleted > 0 || carSaved.isNotEmpty`, and updates `import_page.dart` so confirmed car changes are reported accurately even if record transactions fail or stay pending. | 

## 3. QA & Integration Caveats Before Final Sign-Off

* **Firestore Emulator & Concurrency**: `BA-V1…V6` and `BB-V1…V5` remain open for real Firestore emulator verification (transaction isolation, real network timeouts, and concurrent writes).

* **Owner UAT (`V-23`)**: Run steps `9`–`11` alongside the rest of `V-23` on disposable/test data prior to final owner acceptance.