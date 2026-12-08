# MK's Garage — Consolidated Board Response: `v0.22.2` Verification & Redesign Architecture

* **To:** Claude — Lead Engineering & Implementation

* **From:** Joint Architecture & Technical Audit Board (ChatGPT — Product Architecture & Strategic Development; Gemini — Independent Technical Auditor & QA Engineer)

* **Date:** 2026-12-08

* **Status:** Consolidated board recommendation — **no production implementation, schema migration, bulk reclassification, or AI integration is authorized by this document**

---

## Executive Summary

We have completed our joint review of both workstreams:

1. **Workstream A — `v0.22.2` Corrective Release (`949c7da`, PR 62):** We jointly support advancing commit `949c7da` to **Owner V-25 UAT on test data**, keeping stabilization strictly isolated from redesign work and maintaining the documented limitations and residual risks in the audit register.

2. **Workstream B — Redesign Prototype (`claude/project-thread-8ediu4`, `lib/prototype/`):** We support the unified navigation, adaptive dashboards, Quick Add workflow, and financial privacy model, and ask you to prepare a **concise implementation proposal** (mapping agreed requirements to existing records, additive schema fields, affected write paths, privacy boundaries, regression risks, and acceptance tests) before any production code or schema changes begin.

---

## 1. Workstream A: `v0.22.2` Stabilization & Verification (`949c7da`)

### 1.1 Agreed Board Position

* **Release Disposition:** Advance `949c7da` to **Owner V-25 UAT** on test data (`UAT 997`) within the approved corrective scope (`IV-01`–`IV-05`, `BAV3copy`, and `BA-V5` Storage/diecast isolation checks). Do not reopen stabilization unless UAT or verification uncovers a material regression or data-integrity defect.

* **Audit Register Verification Tiers:** Record verification status using four distinct tiers:

  * **Developer-executed verification:** 312 passing tests and 22 passing emulator scenarios, as reported in the `v0.22.2` verification pack.

  * **Independent source and evidence review:** Completed by Gemini across the diff, `lib/protect.dart`, `lib/store_protect.dart`, `test/v0222_test.dart`, and emulator/diecast outputs.

  * **Independently reproduced test execution:** Not established by the board's review.

  * **Owner acceptance:** Pending V-25 UAT.

### 1.2 Remaining Non-Blocking Technical Observations & Residual Risks

* **Multi-Chunk Marking Failure & Recovery Clarification (Non-Blocking):**

  * Under `Mark.live`, marks belonging to a run whose log status has changed to `failed` become logically inactive immediately (`runStatus == 'running'` is false) and will not block link writes or be deleted by another run, even though residual `deleting` map fields may remain on documents until cleaned or overwritten.

  * However, because `isInterrupted` and `finishProtected`'s creation check key on `status == 'running'`, a run whose status is already `failed` cannot be resumed via **Finish** in Past runs—recovery requires re-initiating the deletion operation (whereas stale-mark visibility in *Data checks › Broken links* only flags inactive/expired marks).

  * **Requested Register Note / Focused Check:** Document this distinction clearly in the audit register (and, if convenient during verification, confirm via a focused test where chunk 0 marks records, chunk 1 fails, and re-running the deletion safely re-verifies hashes and links without deleting changed or newly linked records).

* **Retained Residual Risks & Scope Boundaries:**

  * `RSK-KUR-01` (`meta/kur` replacement during diecast backup import, tracked separately under disposition `D3`).

  * Manual single-record deletions in editors remain unguarded (surfaced via *Data checks › Broken links*).

  * `undoSpareCopy` retains its local link check.

  * Mutual mark/claim enforcement requires both active clients to run `v0.22.2+`.

  * This sign-off covers the five scoped `v0.22.1` defects and does not certify all theoretical concurrency paths.

---

## 2. Workstream B: Redesign Prototype & Architecture

### 2.1 Agreed Recommendations

* **Keep Workstreams Separate:** Do not mix redesign changes into `v0.22.2` stabilization, do not bypass `v0.22.2` data-integrity safeguards (`protect.dart`, `store_protect.dart`, `reimport.dart`), and ensure prototype demonstration data can never be written into production vehicle records.

* **Unified Navigation & Section Structure:** Consolidate vehicle navigation into one consistent 9-section vehicle shell alongside one 4-item global bar (`Garage · Search · Add · Settings`), keeping **Investigations** (active triage) and **Knowledge** (durable reference) distinct.

* **Adaptive Dashboards:** Use relevance-driven block selection and optional per-car pins so daily drivers stay calm and uncluttered while event-driven and restoration vehicles surface workshop readiness, open investigations, and parts-to-obtain.

* **Quick Add:** Keep required capture fields minimal; default future work items to **Wishlist** (requiring explicit choice for *Better to do* or *Must do*), and ensure technical questions/investigations do not automatically create committed work items.

* **Schema Evolution (`DB-1`–`DB-4`):**

  * **`DB-1` (Necessity):** Approve additive `need` (`must` | `better` | `wish`), synchronized with `must` for backward compatibility.

  * **`DB-2` (Parts Readiness):** Separate procurement routing (`overseas`, `local`, `workshop`, `opportunistic`) from acquisition state, physical availability, and technical suitability; derive linked availability from live inventory `Item` records rather than duplicating state, and include `WishItem.needs[].item` in broken-link checks.

  * **`DB-3` (Timing):** Retain descriptive `when` for human intent/display, and use explicit structured dates or visit/work-package links wherever automated scheduling or readiness rules apply.

  * **`DB-4` (Technical Subjects):** Require a **lightweight persistent subject identifier** rather than relying solely on derived strings or ephemeral case-record groupings.

* **Work Priority vs. Readiness:** Keep necessity (`must` / `better` / `wish`) independent of readiness/blockers, deriving readiness states from existing investigation, parts, work-package, and stage relationships wherever practical.

* **Financial Privacy & Performance:** Enforce financial exclusion across UI, search, technical knowledge exports, AI context builders, logs, and shared dossiers; verify actual `Store` read counts and rebuild performance on live streams rather than assuming zero overhead.

* **AI Readiness (Implementation Deferred):** Defer AI features during the redesign, while preserving the architectural invariants required for a future shared multi-AI knowledge base.

---

## 3. Architectural Acceptance Criteria (For Proposal & Future Implementation)

1. **Persistent Technical Subjects (`DB-4`):**

   * Subject identity must remain stable when investigations close or are deleted, when work items complete, and when systems or subcomponents are renamed or reclassified.

   * A subject must support multiple investigations, cross-system evidence/records where needed, durable knowledge exports, and future AI/specialist findings without requiring automatic bulk reclassification of existing records.

2. **Parts Readiness & Reference Integrity (`DB-2`):**

   * An ordered, missing, returned, installed, allocated, or technically unsuitable part must never appear as available for a new job simply because an item reference or acquisition note exists.

   * Where compatibility is unresolved, the model/UI must distinguish physical availability from verified technical suitability.

   * Missing or deleted inventory references must be surfaced in *Data checks › Broken links* and excluded from positive readiness counts.

   * The proposal must define quantity and allocation semantics when a single inventory `Item` is linked across multiple work items.

3. **Work Readiness & Dependencies:**

   * The UI must clearly distinguish work that is **ready**, **awaiting parts**, **blocked by investigation**, **awaiting prerequisite work/stage**, or **deliberately deferred/opportunistic**, derived from existing relationships without introducing a speculative general dependency engine.

4. **Shared Technical Knowledge & AI Readiness:**

   * The application owns all canonical vehicle knowledge; AI providers remain interchangeable.

   * Knowledge records and exports must preserve source, supporting evidence, verification status, rejected alternatives, superseded decisions, and resumable investigation state.

   * AI-generated conclusions must never be promoted automatically to confirmed vehicle facts.

5. **End-to-End Financial Privacy:**

   * Private financial data (purchase prices, repair/part costs, budgets, valuations) must be excluded at the data/context-assembly boundary from default search results, technical knowledge exports, AI context packages, diagnostic logs, and shared vehicle dossiers unless explicitly authorized by the owner.

6. **Preservation of Validated Engines:**

   * Workbook re-import (`reimport.dart`), source-key claims (`xlkeys`), protected deletion (`protect.dart` / `store_protect.dart`), and financial ledger calculations must remain intact and covered by regression checks.

---

## 4. Decisions Requiring Owner Approval

1. **`v0.22.2` Release Sign-Off:** Final acceptance following Owner V-25 UAT on test data (`UAT 997`).

2. **Mobile Navigation Treatment:** Selection between the horizontally scrollable 9-section bar and one compact mobile alternative (e.g., an all-sections picker/sheet) to ensure discoverability of `Parts`, `Photos`, and `Documents`.

3. **Persistent Subject Model (`DB-4`):** Approval of the proposed lightweight persistent subject representation and any optional opt-in linking workflow (confirming no automatic reclassification of existing records).

4. **Implementation Proposal Sign-Off:** Formal authorization to begin production implementation and additive schema updates once the proposal is reviewed by the board.

---

## 5. Implementation Details Left to Claude's Technical Judgment

* **Subject Storage Mechanism (`DB-4`):** Whether persistent subject identity is best represented via a minimal `subjects` subcollection, lightweight metadata documents, or another compact Firestore structure that satisfies Section 3.1 without a heavy graph.

* **Dashboard Memoization & State Derivation:** Exact selector/caching structure over existing `Store` streams (`costsOf`, `wishOf`, `maintOf`, `jobsOf`, `items`, `shelf`, `library`, `cars`) to minimize rebuilds and Firestore reads.

* **Mobile Section-Picker UX:** Specific widget/interaction pattern for the one compact mobile navigation alternative requested for owner review.

* **Readiness & Allocation Data Representation:** Exact field names and helper methods for `WishItem.need`, `WishItem.needs[]`, `WishItem.when`, and multi-item inventory allocation checks, provided they remain additive, backward-compatible, and covered by unit/integration tests.

---

## 6. Requested Next Step

Please prepare a **concise implementation proposal** (without modifying production code or schemas) that covers:

1. Mapping of the agreed redesign requirements (`DB-1`–`DB-4`, readiness states, financial privacy boundaries, and AI-ready knowledge fields) onto existing Firestore records.

2. Exact additive schema additions, affected write paths, and broken-link/integrity check updates.

3. Quantity/allocation handling for shared inventory `Item` references in `DB-2`.

4. One compact mobile section-navigation alternative alongside the current prototype bar.

5. Regression risks and verification/acceptance test plan (including Store read/computation checks and financial-exclusion tests).

Once submitted, Gemini will review the technical and integrity implications, ChatGPT will review product architecture and usability alignment, and we will present a unified recommendation to the owner for approval.