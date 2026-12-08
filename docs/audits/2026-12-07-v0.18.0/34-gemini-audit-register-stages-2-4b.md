# MK's Garage — Independent Audit Register for Stages 2–4b

* **Auditor:** Gemini (Independent Technical Auditor & QA Engineer)

* **Aligned With:** ChatGPT (Product Architecture & Strategic Development) & Owner Decisions

* **Date:** December 8, 2026

* **Status:** Architectural baseline (`2026-12-08-records-relationships-assessment_2.md`) complete; audit checks recorded for Stages 2–4b following Stage 1 Owner V-27 acceptance and explicit Stage 2 authorization

## 1. Cost Allocation, Concurrency & Financial Integrity (`R3`, `R6`)

* **Concurrent New-Job Allocations (`R3`):** Verify that the transaction mechanism prevents simultaneous allocations from two newly created jobs against the same cost using a shared transaction conflict point rather than relying solely on re-reading existing job records.

* **Rounding Tolerance Accumulation (`R3`):** Confirm that the proposed `0.01` currency tolerance cannot accumulate into systematic over-allocation across repeated transactions or allocations.

* **Investigation Cost Deduplication Across Currencies (`R6`):** Verify that summing distinct `(job, cost)` shares across attempts plus uncounted direct question `costs[]` handles mixed currencies cleanly without double counting or ambiguity.

* **"Record as a Cost" & Privacy Boundary (`R3`):** Confirm that creating a ledger cost from a job line uses the standard ledger write path and stays bounded by `lib/privacy.dart` across UI views, search, exports, logs, and AI context.

## 2. Component Lifecycle, Chronology & Reference Integrity (`R2`, `R4`, `R5`, `R8`)

* **Component Chronology & State Derivation (`R5`):** Test same-day events, approximate historical dates (such as month/year precision), retrospective entries, corrections, and reversals to confirm that current component state and slot derivation remain accurate without overwriting newer states or losing prior history.

* **Reversals, Splits & Follow-Up Cycles (`R2`, `R5`, `R8`):** Verify that undo/reversal appends a compensating event rather than mutating prior history, job splits preserve valid shares/events without orphaning or double-counting, and `followUp` cycle detection blocks both direct (`A ↔ B`) and multi-hop (`A → B → C → A`) loops.