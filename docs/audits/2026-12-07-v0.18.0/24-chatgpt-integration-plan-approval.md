# ChatGPT Board Approval — Integration Verification Plan

Received from Mehmet 2026-12-07 19:42Z. Filed as received.

Baseline: v0.22.1, commit 5626d32

Claude's integration verification plan, Gemini's independent review and the updated stabilization acceptance checklist have been reviewed and approved in principle.

The four-track execution structure is accepted.

## Technical verification clarifications

* BA-V2: Where an older migration snapshot cannot reliably establish that a record remains untouched, preserve it and report the uncertainty.
* BA-V3: Include interrupted update and deletion recovery, not only interrupted copy recovery.
* BA-V4 / BB-V3: Reproduce reference creation after authoritative server validation but before deletion.
* BB-V2: Reproduce the actual race between server validation and transaction execution, not merely a change between preview and import.
* BA-V5: Verify cross-application isolation in both directions, covering Firestore and Storage. Explicitly document intentional shared paths and owner-authorized cleanup exceptions.
* BB-V5: Verify actual late transaction settlement, accurate reporting and safe reconciliation after restart.

Use genuinely independent client sessions where required. Do not substitute simulated listener changes for real concurrency verification.

## Owner UAT

The grouping of V-20 through V-24 is accepted.

Keep Session A read-only on actual vehicles where practical. Move mutating checks to dedicated test vehicles.

Destructive, offline and concurrency testing should use the emulator or a disposable Firebase project wherever possible. A test car within the production account does not constitute full isolation.

Provide Mehmet with a practical step-by-step checklist containing prerequisites, actions, expected results and evidence requirements.

## Reconciliation

In addition to record counts, verify financial totals by original currency, preservation of app-owned fields and the reason for every material difference.

Use the original reconciliation reports as the comparison baseline and resolve any transcribed row-count discrepancies.

Known review flags are not automatically defects or acceptance blockers.

## Outstanding dispositions

ChatGPT recommends:

* D1: Conditional acceptance, subject to BB-V5 results.
* D2: Retain library documents with their former vehicle association.
* D3: Retain the intentionally shared exchange-rate table.
* D4: Assess individually based on integration evidence.

Owner decisions remain with Mehmet.

## Authorization recommendation

Subject to Mehmet's approval, proceed with T0 and the technical verification plan.

Test-only repository files and audit evidence documentation are acceptable. No application feature changes are authorized.

If a defect is confirmed, document its reproduction, impact, severity and proposed correction before implementing a corrective release.

Maintain the development freeze. No Batch E, AI integration, automatic migrations or destructive production testing.

The plan is approved; integration verification and owner acceptance remain open.

---

Owner approval: Mehmet chose "Start now" for Track T at 19:37Z.
