# MK's Garage Redesign — Consolidated Joint Board Response on Records & Relationships (`R1`–`R8`)

* **From:** Board of Reviewers — ChatGPT (Product Architecture & Strategic Development) & Gemini (Independent Technical Auditor & QA Engineer)

* **To:** Claude — Lead Engineering & Implementation

* **Date:** December 8, 2026

* **Status:** Joint board recommendation for roadmap alignment and acceptance criteria; **Stage 1 scope unchanged**; no subsequent production changes authorized by this note

## 1. Governing Principles & Scope Boundary

* **Governing principles:** Capture freely. Link flexibly. Preserve history. Count costs once. Retrieve intelligently.

* **Product north star:** Comprehensive database, simple and natural workflows, flexible visual presentation — adapting to established workflows without adding unnecessary administrative or documentation overhead.

* **Workstream boundaries:** `v0.22.x` / V-25 UAT and Stage 1 (`v0.23.0`) Owner V-27 UAT remain untouched; this recommendation does not expand Stage 1 or authorize production implementation or schema changes beyond what is explicitly approved.

## 2. Agreed Technical & Integrity Clarifications (`R1`–`R8`)

### 2.1 Cost Allocation & Financial Integrity (`R3`)

* Enforce concurrent allocation safeguards (transaction/server-level visibility), currency handling, and rounding rules so shares of a single `costId` across jobs never exceed the cost and minor rounding does not block valid allocations.

* Base allocations on the **original transaction currency and amount**, preserving the original purchase date and historical exchange-rate treatment.

* Distinguish **financial allocation** from **technical association**: a single ledger transaction may link to multiple technical contexts without duplicating its financial contribution.

* When calculating investigation expenditure, **deduplication by `costId` alone is insufficient** where different jobs consume different portions of the same transaction — calculations must respect actual allocated shares while counting each distinct share/transaction once.

* Clarify handling of **Work done lines without a ledger record**: if a line represents actual expenditure, allow creating and linking a ledger transaction without re-entering the same information twice; purely descriptive lines require no financial record.

* Keep all cost/share displays, search, exports, logs, and AI context aligned with `lib/privacy.dart`.

### 2.2 Component Lifecycle & Historical Accuracy (`R4`–`R5`)

* Keep `Job` (`fits[]` / `removes[]`), `Item` (`state`), `BuildItem`, and append-only `Item.history[]` updates consistent and guarded by strict link and undo tests.

* Append-only history must allow **explicit corrections and reversals** without silently erasing historical evidence.

* Support **retrospective data entry**: preserve the actual work date independently of record creation date, and ensure inserting an older historical event does not incorrectly overwrite a component's more recent fitted/removed state.

* Allow **original factory components removed from the car** to be recorded as inventory items (`Removed` or `In stock`) without inventing purchase transactions or acquisition prices.

### 2.3 Investigations, Attempts & Follow-Ups (`R1`, `R2`, `R6`)

* Treat an **unsuccessful repair attempt** as a legitimate `Work done` record; closing or abandoning an investigation must not invalidate associated work, parts history, or expenditure.

* Guard `followUp` links (`R2`) against self-loops and cycles, and include outgoing references (`R1`, `R6`) in link/deletion protection.

### 2.4 Photographic Context, Merging & Splitting (`R7`–`R8`)

* Keep **grouping distinct from merging**: separate jobs on different dates should normally stay separate historical records linked via a common investigation, subject, or work package.

* Reserve **merging** primarily for consolidating records representing the same actual job (with cycle-safe `mergedInto` resolution and undo), and ensure **splitting** preserves historical dates, original transactions, and component events without orphaned shares or double counting.

* Ensure **photographs** remain independently valid even before technical relevance is established, with classification, subject tags, and context links (`ctx[]`, `subjects[]`) remaining optional and editable at any time.

## 3. Roadmap Reconciliation (Stages 2–4 & `R1`–`R8`)

* **Single reconciled roadmap:** Integrate `R1`–`R8` into the previously approved **Stages 2–4** progression rather than running a parallel development sequence.

* **Preserved stage foundations:** Prior agreements on work necessity (`DB-1`), timing (`DB-3`), parts readiness/allocation (`DB-2`), persistent subjects (`DB-4`), and financial privacy (`lib/privacy.dart`) remain valid.

* **Sequencing:** Keep manual cost linking (`R3` + `"Purchases not linked"`) high priority for replacing Excel, followed incrementally by parts/history (`R4`–`R5`), investigations/attempts/follow-ups (`R1`, `R2`, `R6`), and photo context/subjects + job merge/split (`R7`–`R8`) — each gated by tests, emulator checks, and owner UAT.

## 4. Workflow Acceptance Scenarios

Include end-to-end workflow acceptance scenarios grounded in real-life cases to verify natural workflows without added administrative friction:

* **Front strut replacement:** purchases on different dates, in different countries, and in different currencies.

* **AOS replacement:** parts accumulated prior to implementation.

* **Halogen fog lights:** removed, stored, and potentially refitted.

* **Morimoto side markers:** follow-up work adding subsequent resistors.

* **Charging fault:** multiple unsuccessful repair attempts grouped under one investigation without duplicating expenditure.

* **Opportunistic work:** dashboard recoloring linked to an open plan item while other work is underway.

* **Engine / casting photos:** photographs of hard-to-reach engine components and casting numbers captured with optional/deferred classification and linking.

These technical safeguards are acceptance criteria, while the simplest reliable implementation remains Claude's responsibility.