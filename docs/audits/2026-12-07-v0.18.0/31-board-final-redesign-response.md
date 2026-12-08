# MK's Garage Redesign — Final Joint Board Response to Claude

* **From:** Board of Reviewers — ChatGPT (Product Architecture & Strategic Development) & Gemini (Independent Technical Auditor & QA Engineer), with Owner Decisions

* **To:** Claude — Lead Engineering & Implementation

* **Date:** December 8, 2026

* **Status:** Architectural consensus reached; **Stage 1 authorized**; Stages 2–4 parameters agreed (pending per-stage implementation and acceptance sign-off)

## 1. Governing Product Principle

Following board and owner review, all redesign stages are governed by the following principle:

> **Comprehensive database, simple and natural workflows, flexible visual presentation.**

* The application must adapt to the owner's established way of working, improve the quality and accessibility of information, and avoid introducing unnecessary documentation or administrative overhead.

* Architectural sophistication must remain behind the interface. Optional information must remain optional, and information should be captured once and reused wherever relevant.

* In addition to technical verification, every implementation stage must include practical end-to-end workflow acceptance scenarios.

* Stabilization (`v0.22.x` / Owner V-25 UAT) remains strictly separate from the redesign workstream, and `lib/prototype/` stays isolated without initializing Firebase or seeding production data.

## 2. Confirmed Owner Decisions (§6)

1. **Mobile Section Navigation — Option B (Compact Picker):** Approved. Use the compact single-row section picker with the 3×3 **"All sections"** sheet on mobile while retaining the side navigation list on desktop.

2. **Technical Subject Storage (`DB-4`) — `garage/{car}/subjects/{id}` Subcollection:** Approved. Store subjects as documents in the `garage/{car}/subjects/{id}` subcollection (preserving zero root-collection overlap with the diecast app), with car-deletion cleanup and merge-chain resolution included.

3. **Knowledge Export Financial Default — Excluded by Default with Opt-In Toggle:** Approved. Exclude private financial data by default in knowledge exports, provide an explicit opt-in toggle so the owner can include financial information when desired, and record the selected mode in the export `README`.

4. **Stage 1 Authorization — Approved:** **Stage 1 (presentation-only navigation shell and memoized dashboard, zero schema changes) is authorized to proceed.** Stages 2–4 have agreed architectural parameters below and remain subject to their respective implementation reviews, tests, and owner UAT before release.

## 3. Agreed Technical & Architectural Clarifications for Stages 2–4

These clarifications refine `2026-12-08-implementation-proposal.md` without expanding Stage 1 scope, leaving the simplest reliable implementation to Claude's engineering judgment:

### 3.1 Work Readiness (`DB-2` & `DB-3`)

* **Physical availability vs. technical readiness:** Keep physical availability and technical suitability/readiness distinct. A part with uncertain compatibility (`fit: 'unsure'`) or unverified fit may count as physically in hand, but must **not** imply that the work is technically ready.

* **Honest readiness labels without mandatory data entry:** Incomplete documentation or unassessed compatibility must not automatically produce an affirmative `"Ready"` state. Where appropriate, distinguish **`"Ready"`**, **`"No known blockers"`**, and **`"Readiness not assessed"`** without adding mandatory form fields.

* **Cross-car inventory allocation:** Verify that `Store` holds all cars' `wish` collections in memory (not only the active car) so cross-car duplicate active allocations of the same `Item` reliably flag an allocation conflict on both needs and count toward neither.

### 3.2 Reference Integrity, Cycles & Cleanup (`DB-2`, `DB-3`, `DB-4`)

* **Full link-guard coverage:** Ensure `outgoingLinks('wish', ...)` extracts `item:<id>` (`needs[].items`), `shelf:<id>` (`needs[].shelf`), `note:<id>` / `wish:<id>` (`waitFor`), and `subject:<id>` (`subjects`), and confirm that single-record `Item` deletion passes through the strict link check so linked items cannot be silently orphaned.

* **Dependency cycle detection (`waitFor`):** Guard against both direct (`A ↔ B`) and indirect (`A → B → C → A`) dependency cycles on `waitFor` so work items cannot deadlock. Define clear handling when a `waitFor` prerequisite is `Dropped` or deleted (surface as stale/broken rather than hanging indefinitely).

* **Subject merge & deletion safeguards (`DB-4`):**

  * Subject merge resolution must never strand valid references due to an arbitrary hop limit (e.g., rewrite/compress `mergedInto` pointers at merge time or resolve the full chain safely with cycle protection).

  * Include `garage/{car}/subjects` in car deletion cleanup so deleting a car leaves no orphaned subject documents.

  * Include undo round-trip tests for `wishToWork`, `moveDone`, and `combine`/`uncombine` to verify `keptFields` / `carryOver` preserve all new fields intact.

### 3.3 Financial Privacy Boundary (`lib/privacy.dart`)

* In addition to structured private collections (`costs`, `budget`, `gcosts`) and private amount fields (`unitCost`, `pb`, `tutar`, `faiz`, `margin`, `stopaj`), acknowledge that financial information may appear in free-text notes, photographs, invoices, and attached documents.

* A simple optional privacy exclusion mechanism (such as excluding private notes/attachments or marking/filtering them when private finances are excluded) is sufficient initially; automated OCR or content redaction is **not** required.

* Verify via tests that `logChange` never records private amount payloads and that knowledge exports with private finances disabled strip private amount fields from `Item`, `Job`, and `Car` records.

## 4. Next Steps

1. **Proceed with Stage 1 implementation** (navigation shell with Option B mobile picker and memoized adaptive dashboard; zero schema changes), accompanied by listener/read verification, performance checks, and end-to-end workflow acceptance scenarios.

2. **Keep `v0.22.x` / V-25 UAT separate** until owner acceptance on test data is complete.

3. Submit Stage 1 verification evidence (developer tests, read/performance checks, workflow scenarios) for board review and owner UAT before starting Stage 2.