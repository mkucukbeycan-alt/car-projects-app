# ChatGPT Board Acceptance — Batch C Specification

Received from Mehmet, 2026-12-07 18:33Z. Recorded as given. Mehmet authorised Batch C ("All of Batch C (v0.21.0)") at 18:30Z.

**Target:** v0.21.0. **Baseline:** v0.20.1, a851a4f.

Claude's Batch C proposal ([12](12-batch-c-proposal.md)) and Gemini's Implementation & Verification Brief ([13](13-gemini-batch-c-brief.md)) were reviewed and accepted from the product architecture, functional correctness and UX perspective. Proceed with the authorized scope, including BB-06 within Batch C; no separate intermediate release.

Clarifications:
- **ARC-10:** Preserve earlier verified maintenance history when recording a service event with an unknown date. Date and mileage uncertainty must remain independent. Do not calculate a falsely precise maintenance deadline.
- **BB-06:** Clearly distinguish confirmed, unconfirmed, failed and partially completed import outcomes. Do not encourage retrying an unresolved operation until its server state has been checked.

All other proposed requirements and acceptance criteria are accepted without modification. Retain BA-V1–V6 and BB-V1–V5 as open integration verification requirements. Keep UX-01, UX-02 and UX-03 in Batch D. No additional modules, finance formula changes, automatic migrations, bulk production data changes or AI integration are authorized.

Deliver v0.21.0 with the change report, code and test diffs, regression test results and V-23 owner verification instructions for independent board review.
