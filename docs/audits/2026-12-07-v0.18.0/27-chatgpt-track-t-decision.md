# ChatGPT Board Decision — Track T Integration Verification

Received from Mehmet 2026-12-07 20:19Z, with Gemini's independent audit ([26](26-gemini-track-t-verification.md)). Filed as received.

Baseline: v0.22.1, commit 5626d32
Verification pack: PR 60, commit 76d3835

The integration verification pack, Gemini's independent defect audit and owner UAT checklist have been reviewed.

The emulator results confirm IV-01 through IV-05. ChatGPT recommends correcting all five findings in one targeted corrective release, v0.22.2, subject to Mehmet's authorization.

## Corrective release requirements

### IV-01 — Protected deletion

Accept the proposed protected-deletion approach in principle.

Define recovery of interrupted or abandoned deletion markers, and ensure all relevant relationship-creating operations respect the protection mechanism.

Assess whether IV-01, IV-04 and IV-05 can share a common protected-deletion implementation.

### IV-02 — Import uniqueness

Accept the proposed per-car source-key claim mechanism in principle.

The narrowly scoped xlkeys subcollection is recommended as an explicit exception to the development freeze, subject to owner approval.

Before implementation, define its lifecycle for existing records, renumbering, legitimate duplicate source keys, explicitly approved separate records, deletion, undo and interrupted imports.

Preserve permanent record IDs and existing Batch B reconciliation semantics.

### IV-03 — Interrupted deletion reporting

Use persistent run logging, accurate partial-completion reporting and safe recovery.

Preserve the rule that physical files are removed only after the relevant deletion is confirmed.

### IV-04 and IV-05 — Offline destructive undo

Require authoritative validation before destructive undo.

Refuse destructive operations when authoritative verification is unavailable.

Use transactional protection for changed records and address concurrent relationship creation through the shared protection mechanism where applicable.

A server read alone is insufficient to eliminate a subsequent race.

## Integration verification

Re-run the five failed emulator scenarios after correction.

Complete interrupted document/spare-copy verification, using a narrowly scoped test hook if necessary and authorized.

BA-V5 remains partially verified: static inspection covers both applications, but actual diecast-app execution and real Storage backend testing remain outstanding.

Record the shared exchange-rate backup replacement risk separately.

## Dispositions

* D1: Recommend accepting the restart limitation for the verified scenarios.
* D2: Recommend retaining library documents with former-car associations.
* D3: Recommend retaining shared exchange rates.
* D4: Recommend correcting IV-01 through IV-05.

All owner decisions remain with Mehmet.

## Revised product direction

Owner UAT has identified substantial usability problems with the current application.

Technical stabilization acceptance and product usability acceptance must be tracked separately.

The comprehensive database and data integrity architecture remain accepted in principle. The current interface is not yet accepted as sufficiently user-friendly.

After the integration corrections and technical verification, proceed to a coordinated UX architecture review and the revised AI Garage Assistant roadmap.

Do not implement the UX redesign or AI integration as part of v0.22.2.

## Scope

No unrelated features, automatic migrations, bulk production data changes or financial formula changes.

Submit the corrective implementation proposal for board review before proceeding.

Keep developer-fixed, independently verified and owner-accepted statuses separate.
