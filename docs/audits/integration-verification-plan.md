# Integration verification and owner acceptance plan (baseline v0.22.1)

Asked for by the board at 19:35Z ([23](2026-12-07-v0.18.0/23-chatgpt-stabilization-closure.md)). Baseline: **v0.22.1, commit 5626d32**. Development freeze: this plan adds no app feature. A corrective release follows only from a defect confirmed here, with its own ID, regression test and board review.

Results go into the [stabilization acceptance checklist](stabilization-acceptance-checklist.md) and the register. Claude records evidence; only Gemini/ChatGPT fill **Indep.**, only Mehmet fills **Owner**.

**Never on production data:** nothing in Track T touches Mehmet's Firebase project. Track M uses a test car (or copies of workbooks) inside his account; the real cars are only read (reconciliation) or changed reversibly where a step says so.

## Status after the board's 19:42Z approval ([24](2026-12-07-v0.18.0/24-chatgpt-integration-plan-approval.md); Gemini's review: [25](2026-12-07-v0.18.0/25-gemini-integration-plan-review.md))

Plan approved. Owner started Track T at 19:37Z. Track T has run (Dev column only): [evidence](verification/v0.22.1/README.md), [defects IV-01…IV-05](verification/v0.22.1/defects.md), [BA-V5 isolation](verification/v0.22.1/BA-V5-isolation.md). Owner checklist: [owner-uat-checklist-v0.22.1.md](owner-uat-checklist-v0.22.1.md).

| Board clarification | How it was covered |
|---|---|
| BA-V2: keep and report what an old snapshot can't prove untouched | Scenario BAV2 (old-format log, A reads it without snapshots): edited / second-car copies kept and reported; untouched removed; evidence set on B while A offline deleted → IV-05 |
| BA-V3: interrupted update **and** deletion | BAV3upd (update: partial log, undo works), BAV3del (deletion: recovers, mis-reported → IV-03), BAV3off (offline deletion). Interrupted copy not reproducible without a new hook (gap, unit test only) |
| BA-V4 / BB-V3: link created after the authoritative server check, before the delete | BAV4: B creates the link inside the existing `beforeImportWrite` gap, i.e. after A's server read → IV-01 |
| BB-V2: real race between server validation and transaction | BBV2, BBV2x5: B imports inside the same gap → duplicates 16/24 → IV-02 |
| BA-V5: both directions, Firestore and Storage; shared paths and cleanup exception documented | BA-V5-isolation.md (static, both repos) + BAV5 (emulator) |
| BB-V5: late settlement, accurate reporting, safe after restart | BBV5, BBV5car: pass |
| Independent clients, no simulated listener changes | Two Firebase apps / SDK instances / caches; B's writes reach A only through the emulator |
| Session A read-only; mutating on test vehicles; destructive/offline/concurrency on the emulator | Owner checklist: Session A look-only; Session B two test cars; old Session C moved to the emulator |

### Reconciliation (Track R), as clarified

1. Baseline = the **original** 17:06Z reports as Mehmet pasted them (Porsche, Mustang), not later transcriptions. Before comparing, recount their rows by sheet and state; any count that differs from what was transcribed in notes (e.g. "146 rows", "218 rows") is resolved from the original text and the corrected figure recorded.
2. Mehmet runs Settings › Data checks › Reconciliation report on v0.22.1 per car with the current workbook (read only) and pastes it.
3. Claude compares per sheet and state: row counts; **financial totals per original currency** (TL, USD, EUR separately, Excel vs app, purchases and budget); **app-owned fields preserved** (links, deals, notes, margin/interest/withholding, part links, statuses: every "transformed" row is checked to be an app edit, not an import change).
4. Every material difference gets a reason: an approved app edit, a review-list action taken, a workbook change since the baseline, or **unexplained**.
5. Sign-off: no unexplained Conflicting/Omitted rows and no unexplained total difference. Review flags (e.g. Mustang unlinked purchases, Porsche old ticks) are a known backlog, stated with counts, **not** defects or blockers.

### Dispositions, updated with evidence (owner decides)

| ID | ChatGPT recommendation | Evidence now | Claude's view |
|---|---|---|---|
| D1 restart after "not confirmed yet" | conditional, subject to BB-V5 | BB-V5 pass: late settlement reported, notice after settling, second import after restart made no duplicate | accept as documented limitation |
| D2 library docs of a deleted car | keep with former-car association | current behaviour (`formerCars`); BAV5 shows the library PDF's file is kept | accept (keep) |
| D3 shared `meta/kur` | keep shared on purpose | either app replaces the whole table on save; restoring an old diecast backup can drop newer rate days | keep shared; record the edge case |
| D4 Track T findings | individually | IV-01…IV-05 | decide per defect: corrective release, or accept with the "one device, stay online" rule |

## 0. Who does what

| Track | Who | Where | Covers |
|---|---|---|---|
| **T — technical** | Claude runs, Gemini re-runs from the recorded commands | Firestore emulator in Claude's environment (fallback: a disposable Firebase project Mehmet creates) | BA-V1…V5, BB-V1…V3, BB-V5, BD-03 integration, cross-app isolation (static + emulator) |
| **M — owner UAT** | Mehmet, on phone or web, v0.22.1 | His account; a **test car** for anything that writes | V-20…V-24 (= BA-V6, BB-V4), grouped in 3 sessions |
| **R — reconciliation** | Mehmet runs, Claude compares, board signs | His account, read only | Porsche and Mustang sign-off |
| **D — dispositions** | Mehmet decides, board records | — | Documented limitations and open owner decisions |

## 1. Track T — technical integration (Claude)

### T0. Harness (feasibility first, test code only)

- Firestore emulator: `firebase-tools` 15.x with Java 21 (both available in Claude's environment). The project's `firestore.rules` is loaded, so rules are exercised too.
- The app's real Dart code runs against the emulator with the real `cloud_firestore` SDK, not `fake_cloud_firestore`: `integration_test/` files run by `flutter test --platform chrome` (headless Chromium, Firestore web SDK pointed at `localhost:8080`, anonymous Auth emulator user).
- **Test code only**: new files under `integration_test/` and `tool/emulator/`. No change under `lib/`. If a hook is missing in `lib/`, that is reported, not added.
- **Gate:** if the web SDK cannot reach the emulator here (network/proxy), fall back to a disposable Firebase project (Mehmet creates it, gives Claude a test-only config; never his real project or key). The board is told before switching.
- Evidence per run: `docs/audits/verification/v0.22.1/<item>.md` with commit, exact command, emulator version, full test output, pass/fail per scenario, and the emulator data export where useful. Gemini re-runs the same commands.

### T1. Scenarios

Each scenario ports an existing fake-Firestore test to the emulator (named in brackets) unless marked **new**. "Two clients" = two `Store` instances with separate SDK instances, i.e. two devices.

| Item | Scenario | Expected result |
|---|---|---|
| **BA-V1** Batch A on a real backend | Re-run all Batch A scenarios [batch_a_test: ARC-03, -04, -05/12, -07/13, -08, -11] | Same outcomes as in the unit tests; no partial write beyond what each test allows |
| **BA-V2** ARC-07 old runs | **New.** A copy run logged in the old format (no per-record snapshot), then records edited, linked to a second car, used as evidence; Undo | Edited/linked/evidence copies kept and listed ("partly undone"); untouched ones removed; nothing outside the run touched |
| **BA-V3** ARC-08 incomplete runs | **New.** Multi-batch run (doc copy, spare copy, car delete); the emulator is stopped after batch 1 commits and restarted from its export | Log shows `partial`/`pending`, never `done`; Data checks › Past runs offers retry; retry finishes without duplicating batch 1; car delete keeps files until the server confirms |
| **BA-V4 / BB-V3** link created during a delete | **New.** Client A previews a re-import delete (or car file delete); client B links an inventory item / Work done / wish to that record between A's server read and A's write | A's delete of that record is refused and listed ("used by …"); B's link survives |
| **BA-V5** cross-app isolation | See T2 | — |
| **BB-V1** Batch B / v0.20.1 on real transactions | Re-run [batch_b_test, batch_b_corrections_test] with two clients where the test says "another device" | Stale settings/rows left out; picks per row; app-kept links not redirected; link removal only with its tick |
| **BB-V2** source key created between read and write | **New.** Client A previews an import adding row K; client B imports the same row K first; A imports | **Expected by design:** A's row is left out as "key taken". If a duplicate is created, it is a confirmed defect (queries cannot run inside a transaction) → corrective release proposal |
| **BB-V5** device timeout, server commit | **New.** Short `syncWait`; the emulator is delayed (paused) so the client times out, then resumes and commits | Screen says "Not confirmed yet … do not import again yet", never "nothing imported"; after reload the records are there exactly once; restart behaviour recorded (see D1) |
| **BD-03** leaveOut on two devices | **New.** Client A opens a photo; B switches leaveOut on; A saves a caption; then the reverse; and A tags a part | leaveOut equals B's choice in every case; A's caption/tags saved; one notebook entry per real switch |

### T2. Cross-application isolation (BA-V5)

1. **Static (needs read access to the diecast repo, mkucukbeycan-alt/diecast-inventory-app):** list every Firestore path and Storage path each app writes, from the code. Car app today writes `users/{uid}/` `garage`, `shelf`, `parts`, `gcosts`, `library`, `inventory`, `migrations`, `meta/garage`, `meta/kur`; it reads `items` (diecast) only for the cleanup check, and changes diecast `items` only when the owner taps a cleanup row. **Expected:** no other overlap. `meta/kur` (exchange rates) is shared on purpose; it is listed for disposition D3.
2. **Emulator:** seed a diecast-shaped dataset (`items`, `wish`, `meta`) and run a full car-app session (import, parts, shelf, photos, docs copy, delete a test car, undo runs). **Expected:** diecast documents byte-identical before/after (export diff), except `meta/kur` if a rate is added.
3. **Rules:** the emulator rejects reads/writes to another uid (existing `firestore.rules`).

## 2. Track M — owner UAT (Mehmet), grouped

Before starting: Settings shows **0.22.1**. Create one **test car** ("UAT 997", USD) and, for session C, a copy of `Proje_997_Cabrio.xlsx` (never the original). Record each step as pass/fail with a screenshot in the checklist form Claude will send.

| Session | Data | Steps (grouped) | About |
|---|---|---|---|
| **A — look and read, real cars, reversible** | Porsche, Mustang | V-24 1 (no logo on drawings) · V-24 4 (review card, Mustang purchases filtered) · V-24 2–3, 6 (switch on one photo, warning, presentation, switch off) · V-23 2 (Mustang % unchanged by an outside wish; delete the wish after) · V-23 5–7 (notes once, task counts, dialogs) · V-23 10 (dropped task) | 20 min |
| **B — test car only** | UAT 997 | V-20 1 (combine undo) · V-20 2 (maintenance undo) · V-23 1, 9 (done dialog dates, undated service) · V-23 3 (Combined from) · V-23 4 (spec change date) · V-24 5 (second test car with the same name) · V-20 3 (copy undo with a second car) · V-20 4 (delete the test car offline) | 30 min |
| **C — imports into the test car, two devices** | workbook copy | V-21 1–4 · V-22 1–5 · V-20 5 (re-import guard) · V-23 8, 11 (weak connection / flight mode) · V-24 7 (photo on two devices) | 40 min |

Overlaps merged: V-22 4 and V-23 8 are run as one flight-mode import; V-21 3 and V-22 1 as one two-device preview. BA-V6 = V-20 passed; BB-V4 = V-21 and V-22 passed.

## 3. Track R — reconciliation sign-off

1. Mehmet runs Settings › Data checks › Reconciliation report on v0.22.1 for each car with the current workbook (read only) and pastes the Markdown.
2. Claude compares with the 17:06Z reports (Porsche 146 rows, 2 transformed; Mustang 218 rows) and lists every difference with its cause (an approved edit, a review list action, or unexplained).
3. **Sign-off criterion:** no unexplained Conflicting/Omitted rows; open review lists (e.g. Mustang 174 purchase flags) are a known backlog, not a blocker, and are stated with their counts. Board records the sign-off per car.

## 4. Track D — dispositions to record

| ID | Item | Options | Recommendation |
|---|---|---|---|
| D1 | "Not confirmed yet" import outcome is not shown again after an app restart (BB-06/BC-03) | (a) accept as documented limitation with the in-app advice to check records before re-importing; (b) corrective release storing the outcome on the device | (a), unless T1 BB-V5 shows a duplicate or misleading result |
| D2 | Library documents linked only to a deleted car | (a) keep in the Library with the former car recorded (current); (b) delete them with the car | Owner decision (open since 17:24Z) |
| D3 | `meta/kur` exchange rates shared with the diecast app | (a) keep shared on purpose (one rate table); (b) separate | (a), recorded as deliberate |
| D4 | Any limitation found in T1 (e.g. BB-V2) | accept with reason, or corrective release | decided per finding |

## 5. Order and what is needed to start

1. Claude: T0 feasibility on the emulator, then T1/T2, then sends the evidence pack to Gemini. Needs: Mehmet's OK for test-only files in the repo (`integration_test/`, `tool/emulator/`), and read access to the diecast repo for T2.
2. Mehmet: sessions A → B → C at any time (independent of Track T), then R.
3. Board: Indep. per item from Track T evidence; Owner from Track M; R sign-off; D decisions. Stabilization is accepted when the checklist's §5 rule is met.
