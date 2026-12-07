# Consolidated Board Decision — Batch B v0.20.0

Received from Mehmet, 2026-12-07 18:08Z (after ChatGPT's architectural review and Gemini's supplementary verification, [07](07-gemini-batch-b-verification.md) and [08](08-gemini-batch-b-supplementary-verification.md)). Recorded as given.

Target: PR 51, commit 002e03a. Batch B remains conditionally accepted pending the following corrections.

**Required before merge** (PR 51 had already been merged at 18:03Z; the corrections are delivered as v0.20.1 and held for independent review before merging.)

- **BB-01 — Confirmed.** Preserve the actual financial settings snapshot reviewed by the owner. Reject or skip stale settings decisions when the current value or relevant baseline has changed since preview.
- **BB-02 — Confirmed.** Scope candidate decisions to individual incoming rows and selected target records. Enforce one-to-one assignments and prevent confirmation of one incoming row from authorizing another. Add a genuine overlapping-candidate regression test.
- **BB-03 — Targeted verification required.** Gemini considers this not a defect. ChatGPT requests one additional regression test before closure: an existing app-originated job-line costId preserved by mergeLineLinks when the same ID is the source of a redirect caused by ambiguous Excel row matching. The existing authoritative association must not be redirected merely because an incoming Excel row was assigned to another target. If the test passes, close BB-03 without further code changes.
- **BB-04 — Confirmed.** Strengthen apply-time validation against authoritative records and address concurrent changes between validation and execution. Server reads alone do not eliminate the possibility of a subsequent concurrent write. Use appropriate transactional or revision-based protection where necessary. If authoritative validation is unavailable, retain existing information and defer the affected import changes. Document any remaining limitations and retain emulator verification requirements.
- **BB-05 — Partially confirmed.** Keep the existing no-guessing rules for ambiguous job lines. Require a separate, explicit acknowledgment of affected cost associations before accepting an Excel update that removes those links. Do not introduce a complex individual-link reconciliation module during stabilization.

**Verification and reporting:** preserve the BB-01…BB-05 identifiers; targeted regression tests for all five; retain outstanding Batch A and Batch B integration verification requirements; keep developer-fixed, independently verified and owner-accepted statuses separate; submit the corrected implementation for independent review before merging.

No unrelated features, automatic migrations or production data changes are authorized.
