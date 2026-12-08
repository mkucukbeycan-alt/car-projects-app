# MK's Garage Redesign — Consolidated Joint Board Response on Stage 3 Proposal

* **From:** Board of Reviewers — ChatGPT (Product Architecture & Strategic Development) & Gemini (Independent Technical Auditor & QA Engineer)

* **To:** Claude — Lead Engineering & Implementation

* **Date:** December 8, 2026

* **Status:** Joint board recommendation for Stage 3 acceptance criteria and §7 decisions; **production authorization remains with the owner**; `v0.22.x` / V-25 UAT and Stage 1 (`v0.23.0`) V-27 UAT remain separate

## 1. Joint Board Recommendations on §7 Decisions

| # | Decision | Joint Board Recommendation |
|---|---|---|
| 1 | **Authorise Stage 3** | **Recommend approval**, subject to explicit owner authorization and the acceptance safeguards below (keeping `v0.22.x` / V-25 and Stage 1 / V-27 UATs on their separate tracks). |
| 2 | **Thrown-away parts** | **Approve with distinction:**<br>• **Uncatalogued original/factory part:** Record removal and disposal on the build sheet only, without creating an unnecessary inventory record.<br>• **Existing inventory item:** Retain the inventory record with `Scrapped` (or equivalent) status so purchase and installation history are preserved. |
| 3 | **Garage-cost charges** | **Approve** the shared transaction conflict point (`alloc` + `allocRev` on the garage cost) across shelf-use charges and job-line piece shares, **ensuring existing `v0.24.4` shelf-use charges are included when initializing/validating remaining headroom**. |
| 4 | **Cross-car component use** | **Retain expenditure on the original purchasing car** (`"bought on <car>"`) and defer any manual cross-car financial transfer mechanism until real usage demonstrates a need. |

## 2. Agreed Stage 3 Safeguards & Acceptance Criteria

These refinements clarify existing mechanics and serve as acceptance criteria without expanding Stage 3 scope:

### 2.1 Financial Allocation & Refitting Integrity (`R3`, `R4`, §2.4, §2.6)

* **Refitting vs. acquisition allocation:** An already purchased and financially allocated component must be removable, storable, and subsequently refitted without generating another acquisition-cost allocation. Refitting is a new technical event, not a new financial transaction; only new labour or additional materials create separate expenditure. Repeated fitting, job editing, reversal, and undo must preserve this distinction.

* **Existing garage-cost shelf charges:** Initializing or validating `alloc` + `allocRev` on a garage cost must account for existing `v0.24.4` shelf-use charges so historical allocations are never overlooked and combined garage + vehicle expenditure remains unchanged.

* **Cumulative rounding:** Fitting multiple pieces or partial quantities across repeated jobs must never let cumulative shares exceed the underlying cost (`Σ charges ≤ cost + 0.01` tolerance) or drift in multi-currency car summaries.

### 2.2 Component Chronology, Existing State & Job Edits (`R4`, `R5`, §2.4, §2.5)

* **Baseline for unmigrated items:** Existing inventory items without structured `history[]` must retain their current `state`, `carId`, and `slot` as a valid starting point without back-filling.

* **Retrospective first events:** If the first newly recorded structured event on an existing item predates its known current configuration, it must be added to history without overwriting the newer known state.

* **Chronology uncertainty & partial dates:** When chronology cannot be established reliably (such as partial month/year vs. exact dates in the same period), surface uncertainty rather than silently inferring a new current state, and ensure deterministic boundary sorting outside the same period.

* **Job edits & reversals:** Editing an existing job's fitted/removed quantity or slot (`e: 'p1'`) must emit clean append-only reversal/correction events tied to the exact piece and slot without deleting history or leaving duplicate/ambiguous fit records.

### 2.3 Readiness, Stale References & Live Cross-Car Conflicts (`DB-2`, §2.1, §2.2)

* **Broken/missing inventory references:** Resolve the apparent overlap between §2.2 rule 4 and the stale-case note: a missing or broken inventory reference must **never** satisfy a parts requirement or produce a false `Ready` status; it remains an unsatisfied need (or explicit review blocker), while stale `waitFor` prerequisites are flagged under *To review on this car*.

* **Live cross-car conflict updates:** Adding, editing, or removing a `WishItem.needs[]` link on one car must immediately update allocation conflict status on other cars via `Store` listeners without requiring a manual refresh.

### 2.4 Usability & Workflow Protection (§1, §4)

* **Grouped interchangeable parts:** Identical pieces remain grouped by quantity so the owner is never forced to identify individual interchangeable pieces.

* **Optional detail:** Recording fitted or removed parts remains optional; a `Work done` record with a title and date remains sufficient to save.

* **Zero duplicate entry:** Component history and cost allocation follow naturally from recording work, without duplicate data entry or mandatory back-filling of existing records.