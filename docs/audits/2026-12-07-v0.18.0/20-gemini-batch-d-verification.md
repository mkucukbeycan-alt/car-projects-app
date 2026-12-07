# MK's Garage — Gemini Independent Verification of Batch D (v0.22.0)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Target Release:** `v0.22.0` (`ca239b5`, PR 57, branch `batch-d`, base `0769d97` / `v0.21.1`)

* **Date:** 2026-12-07

* **Mode:** Read-only audit & QA verification (no repository edits or production data modifications performed)

## 1. Scope & Verification Basis

This report independently verifies Claude's Batch D implementation (`UX-01`, `UX-02`, and `UX-03`) against the `v0.22.0` verification pack (change report, code diff across `lib/` and `pubspec.yaml`, and `test/batch_d_test.dart`). Because ChatGPT's corrected Batch D specification was not present in the build input, this review evaluates the implementation against the `v0.22.0` pack's stated scope, the original `UX-01`–`UX-03` requirements, and the session's ground rules.

Static inspection and test review confirm `flutter analyze` has zero issues and `271` tests pass (`255` prior tests plus `16` new tests in `test/batch_d_test.dart`). Only one optional field (`leaveOut: true` on photo records when enabled) is introduced; no new Firestore collections, migrations, bulk data rewrites, finance formula changes, or AI features were added.

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Independent Status | Key Technical & QA Observations | 
| ----- | ----- | ----- | ----- | 
| **UX-01** | `v0.22.0` (`ca239b5`) | Verified (pending spec diff check) | `reviewFlags` in `lib/reconcile.dart` provides a shared flag count helper for both `reviewQueue` and `carReviewFlags` (`lib/screens/review_strip.dart`). `ReviewStrip` hides when no flags are non-zero, displays a non-mutating disclaimer, opens existing per-car pages (including `UnlinkedPurchasesPage(carTitle: car.title)` with `Searchable.chip` pre-selected), and makes zero record mutations when rendered or opened. | 
| **UX-02** | `v0.22.0` (`ca239b5`) | Verified (pending spec diff check) | `CarPhoto.leaveOut` and `photoData` store `'leaveOut': true` only when enabled and clear it when disabled; `PhotoPage` logs a `Photos` change in the notebook only when `leaveOut` changes on save; `PhotoTile` renders a `visibility_off_outlined` badge; `showcaseOf(..., presentation: true)` filters out `leaveOut` photos before pairing without substituting unrelated photos; `_One` tags excluded items `"NOT IN PRESENTATION"` in non-presentation views; and `startPresentation` shows `presentationWarning(n)` before opening `ShowcasePage(presentation: true)`. | 
| **UX-03** | `v0.22.0` (`ca239b5`) | Verified (pending spec diff check) | `BayPicture` in `lib/bay_picture.dart` removes the manufacturer badge from body-style vehicle drawings while keeping `LogoBadge` on plaques, dossier headers, and car cards/pickers. | 

## 3. QA & Integration Caveats Before Final Sign-Off

* **Comparison Against Corrected Batch D Spec**: Once ChatGPT's corrected Batch D specification is compared against `v0.22.0`, verify whether any additional UI/UX adjustments are needed in a follow-up pass.

* **Open Integration & UAT Checks**: `BA-V1…V6`, `BB-V1…V5`, and owner UAT steps (`V-20…V-23`, including `V-23` steps `1`–`11`, plus `V-24` on disposable/test data) remain open for integration and owner verification.