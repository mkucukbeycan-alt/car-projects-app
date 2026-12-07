# ChatGPT Board Approval — v0.22.2 Corrective Release Specification

Received from Mehmet 2026-12-07 20:26Z, with Gemini's review ([28](28-gemini-v0222-proposal-review.md)). Filed as received. Owner authorisation: Mehmet chose "Authorise, strict offline links" at 20:23Z (subject to this board review).

Baseline: v0.22.1, commit 5626d32

Claude's corrective release proposal and Gemini's independent assessment have been reviewed.

The proposed v0.22.2 corrective release is accepted in principle, subject to Mehmet's authorization and the following clarifications.

## Approved scope

* IV-01 through IV-05.
* Shared protected-deletion mechanism.
* Per-car xlkeys subcollection as a narrowly scoped exception to the development freeze.
* onCopyChunk test hook.
* Remaining BA-V5 integration verification.
* Offline linking Option A (strict).
* Separate technical stabilization and product usability acceptance.

## Protected deletion safeguards

When resuming an interrupted deletion after its protection marker has expired, acquire fresh protection and repeat all authoritative validation.

The final deletion transaction must verify that the marker remains live and belongs to the correct run.

Test a new relationship created after marker expiration but before the interrupted operation resumes. The linked record must survive.

Ensure that cancellation, expiration and slow multi-chunk execution cannot result in conflicting deletion runs.

Do not report "Nothing was deleted" if earlier chunks were confirmed or a transaction remains unconfirmed. Apply the established confirmed, pending, failed and partial outcome semantics.

## Source-key claims

Preserve immutable record IDs and existing Batch B reconciliation behavior.

A source key must remain occupied while any valid record associated with that claim remains, including explicitly approved separate records in also.

Deleting or renumbering the primary record must not invalidate the claims of surviving members.

Review all existing source-key modification paths for potential bypasses.

Add regression coverage for primary-record deletion, primary-record renumbering, surviving approved duplicates, existing unclaimed records and interrupted imports.

## Offline linking

Option A is recommended.

Adding relationships requires authoritative verification.

Unrelated data entry must remain available offline where currently supported. A failed relationship operation must not silently discard the owner's entered information.

## Verification

Execute all proposed emulator scenarios and regression tests.

Complete actual diecast-app isolation testing and Storage emulator verification.

Retain the manual single-record deletion limitation explicitly. Do not claim universal deletion protection.

Record RSK-KUR-01 separately from the decision to retain shared exchange rates.

## Owner dispositions

ChatGPT recommends accepting D1, retaining library documents under D2, retaining shared exchange rates under D3, and correcting all five integration defects under D4.

Final authorization remains with Mehmet.

## Scope boundary

No UX redesign, AI integration, unrelated features, automatic migrations, bulk production data changes or finance formula changes.

Deliver one corrective release and its verification evidence for independent board review.

The revised UX architecture and AI Garage Assistant remain the next product development phase after technical stabilization.
