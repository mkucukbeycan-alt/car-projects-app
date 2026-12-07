# MK's Garage — Independent Review of Integration Verification Plan (`v0.22.1`)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Baseline:** `v0.22.1` (commit `5626d32`, PR 58)

* **Date:** 2026-12-07

* **Mode:** Read-only QA & audit review (no repository edits or production data modifications performed)

## 1. Executive Assessment

The **Integration Verification and Owner Acceptance Plan (`v0.22.1`, commit `5626d32`)** and updated **Stabilization Acceptance Checklist (`v0.18.0 -> v0.22.1`)** establish a clear, disciplined closure path under a development freeze. All four stabilization batches (`v0.19.0`, `v0.20.0`/`v0.20.1`, `v0.21.0`/`v0.21.1`, and `v0.22.0`/`v0.22.1`) are captured with separate **Dev**, **Indep.**, and **Owner** tracking, while enforcing non-destructive ground rules and prohibiting new features unless a confirmed defect requires a targeted corrective release.

## 2. Strengths of the Plan

* **Real Backend & Rules Execution (Track T):** Running `integration_test/` suites with real Firestore transactions, `firestore.rules`, and separate client instances (`Store`/SDK pairs) exercises transaction isolation, security rules, and multi-device state updates that `fake_cloud_firestore` cannot replicate.

* **Targeted High-Risk Scenarios:** Scenarios such as `BA-V2` (legacy copy-run undo), `BA-V3` (incomplete multi-batch run recovery & retry), `BA-V4 / BB-V3` (concurrent link creation during deletion), `BB-V2` (source key race between read and write), `BB-V5` (client timeout with late server settlement), and `BD-03` (two-device `leaveOut` and field-level edits) focus directly on concurrency and timing edge cases.

* **Low-Risk Owner UAT Grouping (Track M):** Organizing `V-20` through `V-24` into three sessions—read/reversible checks on real cars (Session A), mutating checks on a `"UAT 997"` test car (Session B), and two-device import checks on a workbook copy (Session C)—protects production data and avoids redundant test runs.

* **Explicit Reconciliation & Disposition Gates (Tracks R & D):** Requiring read-only reconciliation comparison per car (`Porsche` and `Mustang`), documenting restart behavior for unconfirmed imports (`D1`), and recording owner/board decisions on deleted-car library documents (`D2`), shared exchange rates (`D3`), and any Track T findings (`D4`) keeps remaining open items transparent.

## 3. QA Watchpoints & Verification Notes

* **`T0` Headless Browser / Emulator Connectivity:** Because `flutter test --platform chrome` runs in headless Chromium against `localhost:8080`, verify web-SDK connectivity early and switch to the disposable Firebase project fallback if browser/network constraints block emulator access.

* **`BB-V2` Mid-Flight Race Fidelity:** Ensure the test harness reproduces an actual race where client A reads/previews row key `K` before client B commits `K`, rather than only testing pre-existing keys, so transaction/query limitations are verified accurately.

* **Audit Trail & Column Discipline:** Store per-item evidence under `docs/audits/verification/v0.22.1/<item>.md` (commit, exact command, emulator version, pass/fail breakdown, and relevant export diffs) so Gemini can independently verify/re-run them, and keep **Dev**, **Indep.**, and **Owner** columns strictly separate until each acceptance criterion in checklist §5 is satisfied.