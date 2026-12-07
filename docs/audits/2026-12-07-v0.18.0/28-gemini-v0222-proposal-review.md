# MK's Garage — Gemini Review of `v0.22.2` Corrective Release Proposal

* **Reviewer:** Gemini (Independent Technical Auditor & QA Engineer)

* **Baseline Under Review:** `v0.22.1` (commit `5626d32`)

* **Proposal Scope:** `v0.22.2` corrective release (`IV-01`–`IV-05`, `onCopyChunk` test hook, `BA-V5` emulator/Storage remainder, and `RSK-KUR-01`)

* **Date:** 2026-12-07

* **Mode:** Read-only architectural & QA review (no repository edits or production data modifications performed)

## 1. Overall Assessment

The proposed `v0.22.2` corrective release is well-structured, tightly scoped to confirmed emulator defects (`IV-01`–`IV-05`) and test gaps, and explicit about what requires owner and board authorization before implementation begins. Keeping UX redesign, AI features, automatic migrations, bulk data rewrites, finance formula changes, and new root collections out of scope preserves the discipline of the stabilization freeze.

## 2. Technical & QA Review by Area

### `Store.protectedDelete` & Link Guards (`IV-01`, `IV-04`, `IV-05`)

* **Strengths:** Writing a `running` migration log first, marking targets in transactions, querying authoritative incoming links *after* marks are confirmed, and deleting only marked, unchanged, unlinked records closes the race window between read and delete. Pairing this with transactional link-creation checks (`outgoingLinks` vs. `incomingLinks`), 10-minute stale-mark expiration, and **Finish** / **Cancel** recovery actions in **Past runs** plus visibility in **Broken links** handles crashes cleanly.
* **QA Watchpoints:** Verify that slow multi-chunk operations do not falsely trip the 10-minute staleness check, and confirm that editors still allow offline edits to non-link fields when **Option (a)** (refusing *adding* a link while offline) is chosen.

### Per-Car `xlkeys` Claims (`IV-02`)

* **Strengths:** Scoping claims to `users/{uid}/garage/{car}/xlkeys/{id}` (SHA-1 of `kind|srcKey`) inside the same transaction as record creation/update avoids root-collection collisions, preserves content-independent record IDs, self-heals when referenced records are missing or changed, and cleans up with the car.
* **QA Watchpoints:** Because this introduces a new sub-collection under each car, treat it as an explicit scope exception requiring owner and board approval. Test renumbering, explicitly approved separate records (`also`), and deletions carefully so updating or removing one record never accidentally invalidates another valid record's claim.

### Interruptible Car Deletion (`IV-03`) & Test Hook

* **Strengths:** Writing the `car-files` log first (`running`), tracking batch progress via `_commitLogged`, reporting `partial` counts accurately, and adding a `@visibleForTesting` `onCopyChunk(int n)` hook directly address `IV-03` and the `BAV3copy` emulator test gap.
* **QA Watchpoints:** Confirm that files are still deleted only after the full deletion is confirmed and only for unreferenced paths inside the deleted car's folder.

### Cross-App Isolation Remainder (`BA-V5`) & `RSK-KUR-01`

* **Strengths:** Adding a diecast emulator harness under `tool/emulator/diecast/` (including a backup import that replaces `meta/kur`) and exercising real `FirebaseFileStore` operations against the Storage emulator closes the remaining Track T gaps. Logging `RSK-KUR-01` separately from disposition `D3` keeps the risk clear.

## 3. Summary of Required Authorizations & Next Steps

Before coding `v0.22.2`, ensure clear decisions are recorded for:

1. Overall authorization of the `v0.22.2` corrective release and its scoped `lib/` changes (~600–800 lines plus tests).
2. Exception approval for the per-car `xlkeys` sub-collection (`IV-02`).
3. Approval of the `@visibleForTesting` `onCopyChunk` test hook (`BAV3copy`).
4. Selection of **Option (a)** (recommended) vs. **Option (b)** for adding links while offline (§1.5), alongside owner/board decisions on `D1`–`D4`.