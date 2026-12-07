# Integration verification evidence, Track T (baseline v0.22.1)

Plan: [integration-verification-plan.md](../../integration-verification-plan.md) (approved by the board 19:42Z, doc [24](../../2026-12-07-v0.18.0/24-chatgpt-integration-plan-approval.md)).
Defects found: [defects.md](defects.md). Cross-app isolation: [BA-V5-isolation.md](BA-V5-isolation.md).

**Dev column only.** Claude ran these. Indep. (Gemini/ChatGPT) and Owner (Mehmet) stay open until they re-run or accept them.

## Setup

| | |
|---|---|
| App code under test | v0.22.1, commit `5626d32` (main `52d7238`, docs only since). **No file under `lib/` changed.** |
| Test code | `integration_test/emulator_main.dart`, `integration_test/scenarios.dart`, `tool/emulator/*` (this PR) |
| Backend | Firebase Local Emulator Suite: firebase-tools 15.38.1, Cloud Firestore emulator 1.22.0, Auth emulator; project `demo-garage` (emulator only); rules = repo `firestore.rules` |
| Client | Flutter 3.50.1 web build, Firebase JS SDK 13.3.0 (from npm, no CDN), headless Chromium via Playwright 1.63.0, Java 21 |
| Two devices | Two Firebase apps (`[DEFAULT]` = device A, `deviceB` = device B), each with its own Firestore SDK instance, cache and Auth session; each runs its own `Store`. Device B's changes reach A only through the emulator. No listener change is simulated. |
| Isolation per scenario | A fresh e-mail user is created and signed in on both devices, so each scenario starts with an empty account |
| Timing hooks | Only hooks that already exist in v0.22.1: `beforeImportWrite` (after the import's server check, before its writes), `onImportTx`, `commitBatch`, `syncWait`, `serverGet`. Offline = the SDK's own `disableNetwork()` on device A. |
| Storage | No Storage emulator: file deletion goes through the app's `FileStore` interface with a recording store (paths asked to be deleted are recorded). Storage paths are also checked statically in BA-V5. |

How to re-run: [tool/emulator/README.md](../../../../tool/emulator/README.md). Command for the recorded run:

```
node tool/emulator/run.js http://127.0.0.1:8090/ > emulator-run-final.jsonl
```

Raw output: [emulator-run-final.jsonl](emulator-run-final.jsonl) (recorded run), [emulator-run-2.jsonl](emulator-run-2.jsonl) (earlier full run, before BA-V3 offline / BB-V4 offline were added; same results except where noted). Run 2 logged one browser console error (an HTTP 400 answer to a request during BB-V2 ×5, source not identified); the recorded run has none.

## Results (recorded run)

| Item | Scenario | Result | What was observed |
|---|---|---|---|
| T0 | harness | **pass** | A car written on A is read by B through the emulator |
| BD-03 | leaveOut on two devices | **pass** | B switches leaveOut on, A then saves a caption: still on. B switches it off, A then tags parts: off, A's tags saved |
| BA-V4 / BB-V3 | link made on B after A's server check, before A's delete | **FAIL → [IV-01](defects.md#iv-01)** | Re-import with the Mega fuse row ticked for deletion; B links an inventory part to that purchase in the gap. A's run reports "confirmed, deleted 1"; the purchase is gone and the part points at a missing cost |
| BB-V2 | same new row imported on B between A's server check and A's write | **FAIL → [IV-02](defects.md#iv-02)** | Two cost records with source key `Harcamalar/No 9`, both runs "confirmed, written 1" |
| BB-V2 ×5 | same, 5 fresh cars | **FAIL → IV-02** | records per run `[1, 2, 2, 2, 2]`. Across four full runs: 16 duplicates in 24 attempts |
| BB-V1 | Batch B on real transactions, two devices | **pass** | Row changed on B after the preview left out ("not decided which record it is"); interest changed on B (0.30) left out and kept; the pump's app note "paid by card" kept |
| BB-V5 | import transaction settles after the screen gave up | **pass** | Screen: "2 record(s) not confirmed yet … do not import again until the app says the server answered". Then notice: "the server has now confirmed 2 more record(s)". Server: 2 records. After a restart (new `Store`), a second import of the same workbook: 2 records, no duplicates |
| BB-V5 (car) | the car settings part settles late | **pass** | Screen: "Not confirmed yet … No records were sent. Do not import again yet". Notice after settling: "confirmed the car settings. The records were not imported; run the import again". Second run: 1 record |
| BA-V3 (delete) | car deletion interrupted after batch 1, then rerun on B | **pass, with [IV-03](defects.md#iv-03)** | Rerun on B finishes (0 costs left, car gone, files cleaned). But the first run reported "failed / not saved" although 400 of 450 costs were already deleted on the server, and wrote no run log |
| BA-V3 (offline delete) | test car deleted while device A is offline (V-20 step 4, moved here) | **pass** | Offline: "pending", no file removed, message "The deletion has not reached the server yet, so its files are kept for now". Online: car gone, files log `waiting`; retry from the log removes the car file |
| BB-V4 (offline import) | Import pressed in flight mode (V-22 step 4, moved here) | **pass** | "Nothing was imported: the records could not be checked against the server … Nothing in the app changed"; nothing written after reconnecting |
| BA-V3 (update) | source-key run interrupted after batch 1 | **pass** | Log state `partial`, ok=[0] failed=[1]; 400 of 450 keyed on the server; undo on B removes all 400 keys |
| BA-V3 (copy) | interrupted document/spare copy | **not run** | Copy chunks are separate concurrent transactions; v0.22.1 has no hook to fail one, and adding one would change `lib/` (frozen). Covered only by `test/batch_a_test.dart` (fake Firestore). Listed as a gap |
| BA-V1 (ARC-03) | combine undo after B edited the surviving item | **pass** | Undo confirmed and B's note "Kayser AOS, ordered" kept; an edit between plan and apply makes the undo refuse ("One of the two items changed while you were deciding. Nothing was undone") |
| BA-V1 (ARC-04) | maintenance "back as an older entry" while B adds km to the Work done record | **A online: pass. A offline: FAIL → [IV-04](defects.md#iv-04)** | Online: job kept ("km changed"), km 95123. Offline: undo reports confirmed with no reason, and the enriched job is deleted when A reconnects |
| BA-V2 (ARC-07) | undo of an older-format copy run (no snapshots) | **FAIL → [IV-05](defects.md#iv-05)** (other cases pass) | d1 (linked to a second car) and d2 (old record edited, so the copy can't be proven untouched) kept and reported; d3 (untouched) removed; **d4, set as Factory-vs-now evidence on B while A was offline, deleted** |
| BA-V5 | car-app session next to diecast-shaped data | **pass** | Diecast `items`, `wish`, `meta/{settings,deposit,cats,photoUrls,kur}` identical after import, spare copy, doc copy and car delete; car delete asked to remove only its own unused file `users/{uid}/cars/x/a.jpg`, not the diecast images nor the PDF the library still uses. Static half: [BA-V5-isolation.md](BA-V5-isolation.md) |

Note on BA-V2: an earlier run (emulator-run-2) also showed d2 deleted. That was a harness error: device A still held the log with its snapshot in its cache, so A was not testing the old format. The scenario now waits until A reads the log without snapshots; d2 is then kept correctly.

## What this means for each item

| Item | Dev result |
|---|---|
| BA-V1 | ARC-03 confirmed on a real backend. ARC-04 holds online; offline it does not (IV-04) |
| BA-V2 | Uncertain records are kept and reported, as the board asked, except evidence links made on another device while this one was offline (IV-05) |
| BA-V3 | Interrupted update: correct (partial, undo works). Interrupted delete: recovers by rerun, but is mis-reported and not logged (IV-03). Interrupted copy: not reproducible without a hook (gap) |
| BA-V4 / BB-V3 | Defect (IV-01) |
| BA-V5 | No unintended overlap found, both directions, Firestore and Storage. Intentional shared paths and the owner-authorised cleanup documented; `meta/kur` is overwritten as a whole by either app (for D3) |
| BB-V1 | Confirmed on real transactions |
| BB-V2 | Defect (IV-02), as the plan said it would be if a duplicate appeared |
| BB-V5 | Confirmed: late settlement reported accurately, safe second import after restart. Supports D1 (a) |
| BD-03 | Confirmed with two devices |
