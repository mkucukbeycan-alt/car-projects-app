# MK's Garage — Gemini Independent Verification of Batch A (v0.19.0)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)
* **Target Release:** `v0.19.0` (`1cb8de0`, PR 49, branch commit `93e21f8`, baseline `v0.18.0` `eabde36`)
* **Date:** 2026-12-07
* **Mode:** Read-only audit & QA verification (no repository edits or production/live data mutations performed)

## 1. Scope & Verification Basis

This review verifies Claude's Batch A implementation against the v0.18.0 board audit findings (`ARC-03`, `ARC-04`, `ARC-05`, `ARC-07`, `ARC-08`, `ARC-11`, `ARC-12`, `ARC-13`, and `AUD-18-01`), the board's additional Batch A safeguards, and the owner's 17:24Z instructions.

Verification is based on static inspection of the `v0.19.0` change report, code diff (`lib/`, `packages/garage_money/`, `pubspec.yaml`), and `test/batch_a_test.dart` (`flutter analyze` clean; `196` tests passing, including `29` new Batch A tests using `fake_cloud_firestore` and `Store` test hooks). A live/emulator Firestore run and real-device UAT were not executed directly in this session.

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Verification Status | Key Technical & QA Observations |
|---|---|---|---|
| `ARC-03` | `v0.19.0` | Verified (with emulator caveat) | `combineData` stores `keepAfter`; `undoCombinePlan` blocks missing survivors, chained merges, and later merges into survivor; `undoCombine` runs a transaction checking `keepNow`/`dropNow` and preserves un-reverted post-merge edits. |
| `ARC-04` | `v0.19.0` | Verified (with emulator caveat) | `keepMovedJobReasons` checks `src`, `tarih`, `title`, `lines`, `maint`, `km`, standard notes, `type`, extra fields, and incoming links; untouched/unlinked jobs are deleted and ticks (including year-only) restored, while modified/linked jobs stay and only lose `m.id`. |
| `ARC-05` | `v0.19.0` | Verified (with emulator/offline caveat) | Storage cleanup runs only after confirmed deletion; `SyncState.pending` keeps files and logs a `car-files` entry retryable via `retryCarFiles` from Data checks › Past runs. |
| `ARC-07` | `v0.19.0` | Verified (with emulator caveat) | `undoSpareCopy` and `undoDocCopy` verify snapshot/field state and incoming links (`build`, `photos`, `library`, other cars, spec `lib:` evidence, and old car doc existence), retaining modified/linked copies and reporting `partly undone (N kept)`. |
| `ARC-08` | `v0.19.0` | Verified (with emulator/offline caveat) | `_commitLogged` writes batch index `i` to `ok` inside each batch and records `failed` on error; `MigrationLog.state` computes `done`, `pending`, `partial`, or `failed` without writing `done` while pending, and documents non-atomicity across >400-op runs. |
| `ARC-11` | `v0.19.0` | Verified (with emulator caveat) | `incomingLinks` builds `refKey(kind, car, id)` across costs, wishes, job lines, job/maint links, inventory/shelf `costCar`+`cost` links across cars, and library `jobs`; enforced in both `import_review.dart` and `Store.applyImport`. |
| `ARC-12` | `v0.19.0` | Verified (with emulator/server caveat) | `_serverFilesInUse` checks `serverGet(carsRef)` (`_StillThere` guard) plus server reads of other cars' photos/docs and `libraryRef`, combined with `libraryRef.where('cars', arrayContains: id)` and `formerCars` metadata. |
| `ARC-13` | `v0.19.0` | Verified (with emulator caveat) | `_copyRun` executes 200-item Firestore transactions re-reading target IDs to skip clashes without overwriting; `removeCopiedCarDocs` only deletes car doc records field-equal to the library copy (ignoring `cars` and `legacy`). |
| `AUD-18-01` | `v0.19.0` | Verified | `Value.inCur(String c)` added to `garage_money` and used in `jobTotal`, verified across `EUR` and `USD` cars with a `TL`-denominated linked cost (non-live for current cars as noted). |

## 3. QA & Integration Caveats Remaining Before Final Sign-Off

* **Fake Firestore vs. Real Firestore / Emulator**: `test/batch_a_test.dart` uses `fake_cloud_firestore` and hooks (`commitBatch`, `syncWait`, `serverGet`). Real Firestore offline queuing, `Source.server` behavior, and transaction contention should still be exercised against a Firestore emulator or disposable test project.
* **Cross-App Isolation Coverage**: The test suite verifies spare copy isolation from diecast `items`; full cross-app isolation regression remains a priority emulator/integration scenario alongside the other board scenarios.
* **Owner UAT (`V-20`)**: Execute the five V-20 checks on disposable/test data first and confirm exact wording/UX behavior on device or web.