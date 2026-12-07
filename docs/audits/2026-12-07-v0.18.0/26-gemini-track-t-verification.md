# MK's Garage — Track T Independent Verification & Defect Audit Report (`v0.22.1`)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **App Baseline:** `v0.22.1` (commit `5626d32`, PR 58; `lib/` unchanged)

* **Track T Pack Commit:** `76d3835` (branch `integration-verification`, PR 60; test-only files under `integration_test/`, `tool/emulator/`, and `docs/audits/`)

* **Date:** 2026-12-07

* **Mode:** Independent QA & audit review (no repository edits or production data modifications performed)

## 1. Scope & Verification Basis

This report independently audits Claude's Track T emulator integration verification run (`emulator-run-final.jsonl`), defect log (`defects.md`, `IV-01`–`IV-05`), cross-app isolation report (`BA-V5-isolation.md`), and updated integration/UAT documentation for `v0.22.1` (`76d3835`).

The test harness ran the real `v0.22.1` Dart `Store` and `cloud_firestore` web SDK against the local Firestore and Auth emulators (`demo-garage`, loaded with `firestore.rules`) across two separate Firebase/Firestore/Auth client instances (`device A` and `device B`) with fresh per-scenario accounts and no `lib/` modifications.

## 2. Summary of Emulator Verification Results

### Passing Scenarios (Real Backend / Two-Client / Offline Guardrails)

* **`T0` (Harness)**: Verified two independent clients (`device A` and `device B`) communicating through the emulator rather than in-memory mocks.

* **`BD-03` (`leaveOut` across two devices)**: Verified `leaveOut` set on `device B` survives a subsequent caption edit on `device A`, and clearing `leaveOut` on `device B` survives a subsequent part-tag edit on `device A`, with tags/captions preserved.

* **`BB-V1` (Batch B concurrency on real transactions)**: Verified concurrent updates on `device B` (interest rate `0.30` and Work done/cost note `"paid by card"`) are preserved rather than overwritten by stale preview/import values.

* **`BB-V5` & `BB-V5car` (Late transaction settlement & restart safety)**: Verified slow record and car transactions report `"Not confirmed yet"` without falsely claiming `"Nothing was imported"`, emit a `Store.notice` once settled, and avoid duplicate imports across subsequent runs/restarts.

* **`BAV3off` & `BBV4off` (Offline delete & offline import)**: Verified deleting a car while offline queues deletion without removing files until online/retry, and pressing Import while offline makes no changes and reports failure accurately.

* **`BAV3upd` (Interrupted source-key update)**: Verified an interrupted source-key batch leaves a non-`done` (`partial`) run log and can be undone cleanly on `device B`.

* **`BAV1combine` (`ARC-03` combine undo with edits on `device B`)**: Verified combine undo preserves `device B`'s survivor note edits and refuses undo when an edit occurs between planning and applying undo.

* **`BA-V5` (`BAV5` + static isolation check)**: Verified diecast documents (`items`, `wish`, `meta/*` except intentionally shared `meta/kur`) remain unchanged, diecast images are untouched, and library-referenced car PDFs are retained during car deletion.

### Confirmed Defects (`IV-01`–`IV-05`) & Test Gap

| Defect / Gap ID | Scenario | Severity | Independent Audit Assessment |
|---|---|---|---|
| **IV-01** | `BAV4` (`BA-V4` / `BB-V3`) | Medium | Confirmed: re-import deletion uses pre-write link reads rather than atomic re-verification of links, allowing a purchase linked on `device B` in the gap to be deleted while an inventory part still references it. |
| **IV-02** | `BBV2` / `BBV2x5` (`BB-V2`) | Medium | Confirmed: concurrent imports of the same new workbook row can create duplicate records (`[1, 2, 2, 2, 2]` across the 5-car run; `16/24` across four runs) because source-key uniqueness is not enforced atomically inside the write transaction. |
| **IV-03** | `BAV3del` (`BA-V3` delete) | Low | Confirmed: an interrupted multi-batch car deletion can delete `400` of `450` costs while reporting `"failed"` / `"not saved"` and writing no run log until rerun. |
| **IV-04** | `BAV1maint` offline (`BA-V1` / `ARC-04`) | Medium | Confirmed: running maintenance undo while `device A` is offline can delete a moved Work done record whose `km` was updated on `device B`. |
| **IV-05** | `BAV2` offline (`BA-V2` / `ARC-07`) | Low–Medium | Confirmed: running undo of an older-format document copy while `device A` is offline can delete a library document newly linked as evidence on `device B`. |
| *Gap: `BAV3copy`* | Interrupted copy batch | Gap (unit-tested) | Interrupted concurrent copy chunks were not reproduced on the emulator without adding a new hook to frozen `lib/` code; covered in unit tests (`test/batch_a_test.dart`). |

## 3. QA & Governance Recommendations

* **Keep Development Freeze & Safe Operating Habits**: Maintain the freeze on `v0.22.1` (`5626d32`) while completing Track M (Owner UAT Sessions A & B on test data) and Track R (read-only reconciliation comparison for `Porsche` and `Mustang`). During manual UAT, use one device at a time while online to avoid triggering `IV-01`–`IV-05`.

* **Bundle Confirmed Fixes Only After Board/Owner Decision (`D4`)**: If a corrective release (`v0.22.2`) is authorized for `IV-01`–`IV-05`, require dedicated regression tests for each defect, verify no unintended side effects on single-device/online flows, and keep `Dev`, `Indep.`, and `Owner` columns strictly separated on the stabilization checklist.