# Stabilization acceptance checklist (v0.18.0 board audit → v0.22.1)

**Status 19:35Z (board, [23](2026-12-07-v0.18.0/23-chatgpt-stabilization-closure.md)):** stabilization **development closed**. Batches A, B, C and D are accepted at the architectural and source-review level, subject to their documented integration limitations. **Baseline for integration verification: v0.22.1, commit 5626d32.** Development freeze: no Batch E, no new features; only confirmed defects found in §2 or §3 justify a corrective release. Integration verification (§2) and owner acceptance (§3) are **not** complete. How they will be run: [integration-verification-plan.md](integration-verification-plan.md).

Consolidated for the board and the owner, 2026-12-07. Source of truth: the register [README.md](README.md); this page only gathers what is still needed to accept the stabilization. Status columns stay separate: **Dev** = developer-fixed (Claude), **Indep.** = independently verified (Gemini) / board-accepted (ChatGPT), **Owner** = owner-accepted (Mehmet). Only Mehmet fills the Owner column.

Ground rules still in force: no automatic migrations, no bulk production data changes, no new collections, no finance formula changes, no AI integration. Until BA-V1/BB-V1 are done, avoid concurrent imports and destructive reconciliation on production data; run owner checks on test data or a disposable Firebase project where the step says so.

## 1. Findings by batch

### Batch A — data safety (v0.19.0)

| ID | Finding | Dev | Indep. | Owner |
|---|---|---|---|---|
| ARC-03 | Undo of a combine overwrites later edits | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-04 | Maintenance undo deletes an enriched Work done record | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-05 | Car files removed while the deletion is pending | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-07 | Copy undo ignores later changes | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-08 | Multi-batch runs; `done` written while pending | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-11 | Re-import deletion guard misses newer links | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-12 | Shared-file protection uses loaded records | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| ARC-13 | Stale copy preview can overwrite; Remove old unchecked | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |
| AUD-18-01 | jobTotal currency ternary | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open |

### Batch B — re-import authority and identity (v0.20.0, corrected v0.20.1)

| ID | Finding | Dev | Indep. | Owner |
|---|---|---|---|---|
| ARC-09 | Re-import overwrites margin/interest; job lines all-or-nothing | **v0.20.0**, corrected v0.20.1 | verified (static); conditionally accepted, see BB-01…05 | open |
| BB-01 | Settings applied from a plan worked out again at apply time, not the one reviewed | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open |
| BB-02 | Candidate picks by record id, not by row; no one-to-one rule | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open |
| BB-03 | App-kept job-line link redirected by an ambiguous-row pick | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open |
| BB-04 | Apply-time checks on the device copy; no protection between check and write | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture, with documented integration limits) | open |
| BB-05 | Link removal accepted with "Take Excel" alone | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open |
| ARC-15 | Ambiguous source match; stale import plan | **v0.20.0**, corrected v0.20.1 | verified (static); conditionally accepted, see BB-01…05 | open |

### Batch C — correctness (v0.21.0, corrected v0.21.1) — development closed 19:04Z

| ID | Finding | Dev | Indep. | Owner |
|---|---|---|---|---|
| ARC-06 | Maintenance exclusion in progress not central | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| ARC-10 | Maintenance quick log date precision, km prefill | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z); see BC-01 | open |
| ARC-14 | Combine moves one budget/job; hierarchy depth | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| AUD-18-02 | Spec editor keeps a stale change date | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| AUD-18-03 | Multi-system note listed under each system | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| AUD-18-04/06 | Package tile duplication; must-do count | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z); see BC-02 | open |
| AUD-18-05 | Dialog controllers not disposed | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| BB-06 | Import reported a definitive "nothing imported" / "not written" after a local timeout | **v0.21.0** | verified (Gemini, static, emulator/restart caveat); accepted (ChatGPT, 19:04Z); see BC-03 | open |
| BC-01 | Undated service events not signalled; not reachable from the maintenance item | **v0.21.1** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| BC-02 | Package row counted dropped tasks, counters did not | **v0.21.1** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open |
| BC-03 | Car part saved, records refused or unanswered: reported as not saved / without the saved part | **v0.21.1** | verified (Gemini, static (emulator caveat)); accepted (ChatGPT, 19:04Z) | open |

### Batch D — presentation and review entry points (v0.22.0, corrected v0.22.1)

| ID | Finding | Dev | Indep. | Owner |
|---|---|---|---|---|
| UX-01 | Car-scoped review entry points | **v0.22.0**; BD-01 v0.22.1 | verified (Gemini, static); accepted (ChatGPT, 19:35Z); see BD-01 | open |
| UX-02 | Presentation content boundary | **v0.22.0**; BD-02/03 v0.22.1 | verified (Gemini, static); accepted (ChatGPT, 19:35Z); see BD-02, BD-03 | open |
| UX-03 | Manufacturer logo drawn on the vehicle illustration | **v0.22.0** | verified (Gemini, static); accepted (ChatGPT, 19:26Z) | open |
| BD-01 | Unlinked purchases filtered by car title; two cars with the same title mix | **v0.22.1** | verified (Gemini, static); accepted (ChatGPT, 19:35Z) | open |
| BD-02 | Warning must separate the plate/VIN fields (never shown) from photo/title content (not redacted) | **v0.22.1** | verified (Gemini, static); accepted (ChatGPT, 19:35Z) | open |
| BD-03 | An unrelated photo edit wrote back an older leaveOut | **v0.22.1** | verified (Gemini, static; emulator caveat); accepted (ChatGPT, 19:35Z), integration open | open |

## 2. Open integration verification (independent: Gemini or a disposable-project run)

| Item | Covers | Status | Done |
|---|---|---|---|
| BA-V1 | Firestore emulator or disposable-project integration run of the Batch A scenarios | Dev: emulator run 20:15Z — ARC-03 pass; ARC-04 pass online, **fails offline (IV-04)**. Indep. open | ☐ |
| BA-V2 | ARC-07: safe undo of older runs whose original snapshot cannot be reliably reconstructed | Dev: emulator — uncertain copies kept and reported; **evidence set on another device while offline is lost (IV-05)**. Indep. open | ☐ |
| BA-V3 | ARC-08: safe recovery of incomplete update and deletion runs | Dev: emulator — update run pass; deletion recovers but **mis-reported, no log (IV-03)**; offline deletion pass; interrupted copy not reproducible without a hook (gap). Indep. open | ☐ |
| BA-V4 | ARC-11: concurrent creation of a reference while a deletion is applied | Dev: emulator — **defect IV-01** (link made after the server check is deleted). Indep. open | ☐ |
| BA-V5 | Full cross-application isolation (car app vs diecast app collections) | Dev: static both repos + emulator — no unintended overlap; `meta/kur` shared on purpose, `items` cleanup owner-only ([BA-V5-isolation](verification/v0.22.1/BA-V5-isolation.md)). Indep. open | ☐ |
| BA-V6 | Owner acceptance checks V-20 | open | ☐ |
| BB-V1 | Firestore emulator or disposable-project run of the Batch B and v0.20.1 import scenarios (transactions with real isolation) | Dev: emulator — pass. Indep. open | ☐ |
| BB-V2 | New row whose source key is created between the server read and the write (queries cannot run in a transaction) | Dev: emulator — **defect IV-02** (duplicates 16 of 24). Indep. open | ☐ |
| BB-V3 | Link created between the server read and a chosen delete (with BA-V4) | Dev: emulator — **defect IV-01** (with BA-V4). Indep. open | ☐ |
| BB-V4 | Owner acceptance checks V-21 and V-22 | open | ☐ |
| BB-V5 | A transaction that times out on the device but completes on the server must not be reported as a definitive "nothing imported" / "not written"; pending, confirmed, partial and failed must stay distinguishable (ChatGPT 18:27Z). | Dev: emulator — pass (late settlement reported, notice, no duplicate after restart). Indep. open | ☐ |

## 3. Owner acceptance checks (Mehmet, on test data where stated)

### V-20 (Batch A, v0.19.0)

- ☐ 1. Combine undo
- ☐ 2. Maintenance undo
- ☐ 3. Copy undo
- ☐ 4. Car deletion files
- ☐ 5. Re-import guard

### V-21 (Batch B, v0.20.0)

- ☐ 1. Settings
- ☐ 2. Links at risk
- ☐ 3. Stale preview
- ☐ 4. Candidates

### V-22 (Batch B corrections, v0.20.1)

- ☐ 1. BB-01
- ☐ 2. BB-02
- ☐ 3. BB-03
- ☐ 4. BB-04
- ☐ 5. BB-05

### V-23 (Batch C, v0.21.0 + v0.21.1)

- ☐ 1. ARC-10
- ☐ 2. ARC-06
- ☐ 3. ARC-14
- ☐ 4. AUD-18-02
- ☐ 5. AUD-18-03
- ☐ 6. AUD-18-04/06
- ☐ 7. AUD-18-05
- ☐ 8. BB-06
- ☐ 9. BC-01
- ☐ 10. BC-02
- ☐ 11. BC-03

### V-24 (Batch D, v0.22.0 + v0.22.1)

- ☐ 1. UX-03
- ☐ 2. UX-02 switch
- ☐ 3. UX-02 presentation
- ☐ 4. UX-01
- ☐ 5. BD-01
- ☐ 6. BD-02
- ☐ 7. BD-03

Full steps and expected results are in each change report's "How to verify" section, linked from the register's V-list.

## 4. Also outstanding

- Restart persistence of a "not confirmed yet" import outcome (documented limitation, BB-06/BC-03): after an app restart the outcome is not shown again; check the records before importing again.
- Reconciliation sign-off per car (Porsche, Mustang) with the board, from the reconciliation reports.
- Owner decision pending: library documents linked only to a deleted car (kept in the library with the former car recorded until decided).

## 5. Acceptance

The stabilization is accepted when every row in §1 has Indep. verified and Owner accepted, every item in §2 is done, and every box in §3 is ticked, or an item is explicitly waived by the board and the owner with the reason recorded in the register.
