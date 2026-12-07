# MK's Garage — Gemini Independent Verification of Batch D Corrections (`v0.22.1`)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Target Release:** `v0.22.1` (`5626d32`, PR 58, branch `batch-d-corrections`, base `v0.22.0` / PR 57)

* **Date:** 2026-12-07

* **Mode:** Read-only audit & QA verification (no repository edits or production data modifications performed)

## 1. Scope & Verification Basis

This report independently verifies Claude's Batch D follow-up corrections (`BD-01`, `BD-02`, and `BD-03`), backward-compatibility coverage for pre-`v0.22.0` photos, and alignment with the Batch D specification and consolidated stabilization acceptance checklist (`v0.18.0 -> v0.22.1`).

Static inspection and test review confirm `flutter analyze` has zero issues and `279` tests pass (`271` prior tests plus `8` new tests in `test/batch_d_corrections_test.dart`, alongside updated assertions in `test/batch_d_test.dart`). No new Firestore collections, migrations, bulk data rewrites, finance formula changes, or AI features were introduced.

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Independent Status | Key Technical & QA Observations | 
| ----- | ----- | ----- | ----- | 
| **BD-01** | `v0.22.1` (`5626d32`) | Verified | `UnlinkedPurchasesPage` now accepts `carId`, passes `chipLabel: (id) => st.car(id)?.title ?? id` to `Searchable`, and filters by `car == chip` rather than matching car titles, preventing same-titled cars from showing each other's unlinked purchases or selecting duplicate chips. | 
| **BD-02** | `v0.22.1` (`5626d32`) | Verified | `presentationWarning` now clearly separates fields never displayed (registration/plate and VIN fields, costs, invoices, and notes) from content inside photos or free-text titles that is not automatically redacted or blurred. | 
| **BD-03** | `v0.22.1` (`5626d32`) | Verified (with emulator caveat) | `Store.updatePhoto` performs targeted field-level updates (`FieldValue.delete()` when clearing `leaveOut`), `PhotoPage` writes `leaveOut` and logs a notebook entry only when `leaveOut != p.leaveOut`, and part tagging/removal in `build_sheet.dart` updates only `items`, protecting concurrent `leaveOut` settings and avoiding stale full-document overwrites. | 

## 3. Remaining Open Gates Before Full Stabilization Sign-Off

* **Firestore Emulator & Concurrency**: `BA-V1…V6` and `BB-V1…V5` remain open for real Firestore emulator verification (transaction isolation, real network timeouts, and concurrent writes).

* **Owner Acceptance Checks (`V-20…V-24`)**: Owner UAT checks (`V-20` through `V-24`, including `BD-01`–`BD-03` steps `5`–`7` of `V-24`) remain open on disposable/test data.

* **Additional Open Items**: Restart persistence of `"not confirmed yet"` import outcomes, per-car reconciliation sign-off (Porsche and Mustang), and owner disposition of library records tied to deleted cars remain tracked on the stabilization acceptance checklist.