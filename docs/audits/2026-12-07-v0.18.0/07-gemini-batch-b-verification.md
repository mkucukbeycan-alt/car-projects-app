# MK's Garage — Gemini Independent Verification of Batch B (v0.20.0)

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)
* **Target Release:** `v0.20.0` (`002e03a`, PR 51, branch `batch-b`, baseline `v0.19.0` / main `74a3717`)
* **Date:** 2026-12-07
* **Mode:** Read-only audit & QA verification (no repository edits or production/live data mutations performed)

## 1. Scope & Verification Basis

This review independently verifies Claude's Batch B implementation (`ARC-09` and `ARC-15`) against the v0.18.0 board audit findings, the board's re-import authority requirements, the owner's 17:24Z instructions, and the Batch B verification pack (`v0.20.0` change report, diff across `lib/` and `pubspec.yaml`, and `test/batch_b_test.dart`).

Static code inspection and test review confirm `flutter analyze` is clean and `210` tests pass (`196` prior tests plus `14` new tests in `test/batch_b_test.dart`). Integration tests run against `fake_cloud_firestore` rather than a Firestore emulator or live device/workbook UAT (`V-21`).

## 2. Independent Status Matrix

| Finding ID | Dev-Fixed | Gemini Verification Status | Key Technical & QA Observations |
| --- | --- | --- | --- |
| `ARC-09` | `v0.20.0` | Verified (with emulator/UAT caveat) | `settingsPlan` and `settingsWrites` use `xlSettings` as baseline, keep app-edited settings when unchanged in Excel, never overwrite `stopaj` on existing cars from the workbook, and prompt on Excel-only/conflict/no-baseline settings. `mergeLineLinks` preserves `costIds` only on unique normalized line matches, flags repeated texts as `ambiguous` without guessing, lists removed linked lines as `lost`, and marks risky Excel-only line changes as `DiffKind.linksAtRisk`. |
| `ARC-15` | `v0.20.0` | Verified (with emulator/UAT caveat) | `_match` exposes candidate plans (`alternatives` / `candidates`), excludes candidate IDs from `gone`, disables already-taken candidates in the UI, and blocks writing until picked or marked `addAsNew`. `_ImportPageState` caches the preview until target change or `Run the preview again`. `importApply` checks `current` and `keyTaken` at apply time, blocks/redirects `budget` and `lines[].costIds` dependencies, skips stale/undecided/duplicate/dependent rows, and reports them in `skipped` ("Left out"). |

## 3. QA & Integration Caveats Before Final Sign-Off

* **Fake Firestore vs. Real Firestore / Emulator**: `test/batch_b_test.dart` exercises `Store` against `fake_cloud_firestore`. Real Firestore offline queuing, concurrent write contention, and live workbook re-imports (`V-21` using disposable workbook copies) remain to be exercised.
* **Dependency Scope**: `importApply` currently enforces dependent-row blocking and redirection for `budget` and job-line `costIds` references; any additional cross-record references added in later phases should follow the same `blocked`/`redirect` pattern.