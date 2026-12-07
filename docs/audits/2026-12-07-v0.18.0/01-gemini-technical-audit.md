# MK's Garage — Independent Technical Audit Report (`v0.18.0`)

* **Repository:** `https://github.com/mkucukbeycan-alt/car-projects-app` (`main` at commit `eabde36`)
* **App Version:** `0.18.0`
* **Audit Scope:** Full `v0.18.0` source bundle (Parts 1–4), ChatGPT Board Audit (`ARC-03`–`ARC-15`, `UX-01`, `UX-02`), and Live Reconciliation Reports (`Proje_997_Cabrio.xlsx` & `Proje_FM2.xlsx` as of `2026-12-07`)
* **Auditor Role:** Independent Technical & QA Auditor (Gemini) — working alongside Claude (Implementation Owner), ChatGPT (Product Architecture & UX Board), and the Garage Owner (UAT & Approval)

---

## 1. Executive Summary & Audit Posture

`v0.18.0` advances **MK's Garage** into a mature, multi-car, multi-currency restoration and maintenance platform backed by explicit architectural decisions (`ADR-1` through `ADR-11`), sync settlement guards (`S2-M4`), TCMB rate fetch controls (`RSK-03`), and workbook-to-app reconciliation (`reconcile.dart` / `reimport.dart`).

Across the two live vehicle datasets (`07' Porsche 911 (997.1) Carrera 4S Cabrio` and `74' Ford Mustang II`), workbook row reconciliation reports **365 accounted-for Excel rows (`363` imported, `2` transformed), `0` conflicting rows, `0` omitted rows, and `0` app-only workbook rows**, alongside **414 AI-sourced records** and **215 open review flags**.

At the same time, static inspection of the `v0.18.0` source bundle and the ChatGPT Board Audit identifies **high-impact data-integrity and state-consistency risks** in destructive/undo workflows (`ARC-03`, `ARC-04`, `ARC-05`, `ARC-07`, `ARC-08`, `ARC-11`, `ARC-13`), shared/re-import edge cases (`ARC-06`, `ARC-09`, `ARC-10`, `ARC-12`, `ARC-14`, `ARC-15`), screen-level logic/lifecycle issues (`AUD-18-01` through `AUD-18-06`), and presentation/review UX boundaries (`UX-01`, `UX-02`).

**Audit Verdict:** **Conditional Acceptance.** Product architecture and UI direction are sound, and non-destructive entry can continue with backups; however, **undo/merge/migration/deletion/batch paths (`ARC-03`–`ARC-05`, `ARC-07`–`ARC-08`, `ARC-11`, `ARC-13`) and `jobTotal()` currency handling (`AUD-18-01`)** require targeted fixes and independent integration/emulator verification before new modules or deep AI integrations are layered on top.

---

## 2. Architectural & Codebase Findings (`v0.18.0`)

### 2.1 High-Severity / Data-Integrity & State Findings

#### `ARC-03` — Merge Undo Overwrites Later Edits (`lib/store.dart:622–635`, `lib/packages.dart:134–161`)
* **Observation:** `undoCombine` / `uncombineData` restores `keepBefore` via full document replacement (`set`) on survivor and merged records. Edits made to the survivor after a merge (notes, status, links) can be clobbered on undo.
* **QA & Verification Focus:** Test merge -> edit survivor -> undo; test chained merges, deleted survivor, and concurrent edits. Require conflict detection or inverse/revision-checked restoration rather than blind snapshot overwrite.

#### `ARC-04` — Maintenance Undo Can Remove Enriched History (`lib/store.dart:574–597`)
* **Observation:** Undoing a migrated maintenance tick deletes generated jobs based on `src == 'migrated' && lines.isEmpty`, without checking whether the owner subsequently added mileage, dates, notes, or additional links.
* **QA & Verification Focus:** Verify that editing a migrated job or linking it to another policy/cost preserves the enriched record and only detaches/reverses the original tick association, preserving year-only dates (`YYYY`) intact.

#### `ARC-05` — Storage File Cleanup Before Remote Deletion Confirmation (`lib/store.dart:759–850`, esp. `827–845`)
* **Observation:** File cleanup only aborts on `SyncState.failed`, allowing `SyncState.pending` writes to proceed to Storage deletion. If the Firestore deletion is later rejected or fails, records can point to deleted or orphaned files.
* **QA & Verification Focus:** Simulate pending-then-rejected remote deletes; confirm Storage removal only happens after confirmed remote deletion and complete reference verification, with safe retry and explicit error reporting.

#### `ARC-07` — Document & Spare Migration Undo Risks Later Edits (`lib/store.dart:1265–1275, 1409–1429`)
* **Observation:** Undoing spare copy deletes copied inventory records, and document undo relies on legacy/original existence checks rather than checking post-copy edits or incoming links.
* **QA & Verification Focus:** Test copying a document or spare (including fitted or purchase-linked spares), mutating metadata/links, and running undo; report skipped/conflicted records explicitly rather than claiming full rollback.

#### `ARC-08` — Multi-Batch Writes Can Partially Succeed (`lib/store.dart:1458–1475`)
* **Observation:** Operations split into batches of up to 400 commit independently via `Future.wait`, and migration completion flags can advance even when writes are pending or partially failed (`1377–1403`).
* **QA & Verification Focus:** Test >400-operation sets with a simulated second-batch failure and restart; verify accurate reporting (`confirmed` / `pending` / `partial` / `failed`) and idempotent recovery without claiming atomic all-or-nothing commits.

#### `ARC-11` — Incomplete Incoming-Reference Deletion Guard (`lib/store.dart:962–970, 989–1002`; `lib/reimport.dart:519–532`)
* **Observation:** `linkedIds` tracks budget links and job-line `costIds`, but omits newer typed references such as physical purchase links and maintenance/service associations, and bare IDs can collide across cars or collections if not typed.
* **QA & Verification Focus:** Enforce typed `(collection, carId, docId)` reference checks both in import previews and atomically at commit time across all deletion paths.

#### `ARC-13` — Stale Document-Copy Preview Can Overwrite Collisions (`lib/integrity.dart:306–329`; `lib/store.dart:1377–1403, 1431–1450`)
* **Observation:** Copy previews surface ID collisions, but execution uses unconditional `set`, and removing source records checks legacy identity rather than verified content/reference parity.
* **QA & Verification Focus:** Test concurrent creation/edit after preview generation and duplicate IDs across cars; abort or force re-preview on collision, and only remove legacy copies after verified remote persistence.

#### `AUD-18-01` — `jobTotal()` Assumes Car Currency Is Only `'EUR'` or `'USD'` (`lib/screens/jobs.dart:20–35`)
* **Observation:** For linked ledger costs (`l.costIds.isNotEmpty`), `jobTotal` sums `car.currency == 'EUR' ? v.eur : v.usd`, whereas unlinked lines (`l.tutar != null`) convert via `m.convert(l.tutar!, l.pb, car.currency, j.tarih)`. If `car.currency == 'TL'`, linked costs fall back to `v.usd` instead of `v.tl` / `v.inCur(car.currency)`.
* **Recommendation:** Replace the ternary with `v.inCur(car.currency)` (matching `_CostsTab` in `lib/screens/workshop.dart`) and add a unit test for `car.currency == 'TL'` with linked costs.

---

### 2.2 Medium-High & Medium-Severity Findings

#### `ARC-06` — Central Maintenance Exclusion in Restoration Progress (`lib/packages.dart:188–215`, `lib/models.dart:954–1015`, `ADR-11`)
* **Observation:** Milestone calculation filters out `merged`, `dropped`, and non-`must` items, but `WishItem` lacks an explicit maintenance association check enforced centrally in progress calculation.
* **Recommendation:** Ensure maintenance-linked work is excluded centrally in one shared helper and covered by tests across `PlanTab`, `CarOverview`, and `DossierPage` without relying on fragile title heuristics.

#### `ARC-09` — Re-Import Ownership Granularity & Financial Settings (`lib/reimport.dart:33–57, 333–359, 483–515`; `lib/store.dart:974–1035`)
* **Observation:** Accepting Excel job rows replaces the whole `lines` array (potentially overwriting app-added cost links), and financial parameters (`faiz`, `margin`, `stopaj`) are written outside per-row choices.
* **Recommendation:** Preserve or explicitly surface conflicts on nested cost links when job lines change, and confirm expected parity/authority for financial settings on re-import.

#### `ARC-10` — Historical Maintenance Quick-Log Precision & Odometer Prefill (`lib/screens/maint.dart:50–102`)
* **Observation:** `askDone` offers exact or year-only dates (no month/year or unknown option) and pre-populates `car.km` even for historical entries.
* **Recommendation:** Align date precision options with the shared historical date picker (`hdate.dart`) and avoid silently pre-filling current odometer readings on past entries unless confirmed.

#### `ARC-12` — Shared File Protection Relies on Loaded State (`lib/store.dart:857–892`)
* **Observation:** `_filesInUse` inspects in-memory loaded collections, which can miss unloaded/cold-start/offline references or files still residing in an original car folder after library migration.
* **Recommendation:** Guard vehicle/document deletions when reference completeness cannot be verified, and explicitly document/test sole-car-to-library promotion semantics.

#### `ARC-14` — Merge Link Union & Package Hierarchy Depth (`lib/packages.dart:31–39, 102–151`; `lib/models.dart:954–1015`)
* **Observation:** Combining wishlist items transfers at most one budget and one job when missing on the survivor rather than unioning links without double-counting, while hierarchy enforces a single parent level under `ADR-10`/`ADR-11`.
* **Recommendation:** Union/preserve navigable links safely without double-counting totals, and enforce/document the exact supported hierarchy depth (`project -> milestone/task`) with cycle and orphan guards.

#### `ARC-15` — Source Identity Ambiguity & Stale Re-Import Plans (`lib/reimport.dart:235–290`; `lib/store.dart:974–1035`)
* **Observation:** Matching uses current app fingerprint and source key, picking the first candidate with an `uncertain` flag when ambiguous.
* **Recommendation:** Require explicit disambiguation when multiple candidates match, and invalidate or re-validate stale import plans if underlying records change between preview and apply.

#### `AUD-18-02` — `SpecEditor` Leaves Stale `l.tarih` In-Memory When `Now` Is Cleared (`lib/screens/spec.dart:176–184, 381–393`)
* **Observation:** `toMap()` omits `tarih` when `now` is blank on save, but `l.tarih` is not cleared in state when `now` becomes empty, so typing a new `now` value later can resurrect an old changed date.
* **Recommendation:** Reset `l.tarih = ''` in `onChanged` when `v.trim().isEmpty`.

#### `AUD-18-03` — Multi-System Open Notebook Items Repeat Under Multiple Headers (`lib/screens/notebook.dart:177–194`)
* **Observation:** `_bySystem` adds an open `NoteEntry` to every bucket in `{n.system, ...n.also}`, causing one item to appear multiple times under **To do** while the counter reflects unique open items.
* **Recommendation:** Keep cross-system visibility clear while avoiding confusion over item counts (e.g., render under primary system with secondary system chips, or clarify multi-system grouping).

#### `AUD-18-04` & `AUD-18-06` — Package Tile Duplication & `mustCount` Semantics (`lib/screens/notebook.dart`, `lib/screens/plan_page.dart:62–72`)
* **Observation:** `WishTab` uses `WishPackageTile` while `PlanTab` builds a separate `ExpansionTile` with budget/active filtering; in `PlanTab`, `mustCount` counts active `must` items without children while parent packages appear if any child is `must`.
* **Recommendation:** Consolidate package tile rendering into a shared widget and verify/test `mustCount` vs. visible package rows.

#### `AUD-18-05` — Un-disposed Dialog `TextEditingController`s (`lib/screens/maint.dart`, `lib/screens/rates.dart`)
* **Observation:** Controllers created inside `askDone` (`km`) and `RateActions.add` (`u`, `e`) are not disposed after `showDialog` returns.
* **Recommendation:** Dispose local dialog controllers in a `finally` block or immediately after `await showDialog(...)`.

---

### 2.3 UX & Privacy Findings (`UX-01`, `UX-02`)

#### `UX-01` — Contextual Review Entry Points (`lib/screens/inventory.dart`, `lib/screens/maint.dart`, `lib/screens/reconcile.dart`, `lib/screens/dossier.dart`)
* **Observation:** Duplicate review and specific triage queues are reachable via reconciliation/maintenance/inventory screens, but lack a compact car-scoped review summary in `DossierPage` / adjacent views (collapsing when zero, keeping global migrations in Settings).
* **Recommendation:** Add a lightweight, car-scoped review count strip linking directly to existing review pages without duplicating state or mutating data automatically.

#### `UX-02` — Presentation Mode Content Boundary (`lib/screens/showcase.dart:89–100, 130–179, 200–245`)
* **Observation:** Presentation mode hides structured cost, invoice, and private note fields, but still renders owner-entered car names, component names, job titles, and before/after photos (which could contain plates, personal notes, or sensitive strings).
* **Recommendation:** Provide clear owner control/preview over presented items and disclose that free-text titles and photos are not automatically redacted.

---

### 2.4 Verified Strengths & Positive Controls
* **Read-Only Reconciliation & Non-Destructive Pasting (`reconcile.dart`, `PasteRecordPage`)**: Reconciliation inspects workbook rows without mutating live records (except explicit one-by-one user actions), and `PasteRecordPage` deduplicates against existing records so re-pasting is safe.
* **Sync Settlement & Late-Error Reporting (`maint.dart`, `sync.dart`)**: `logDone` awaits `settle(...)` with `onLateError`, separating confirmed, pending-offline, and failed writes.
* **TCMB Rate Fetch Resilience (`rates.dart`)**: Handles browser CORS limits via an initial probe (`tcmbUrl(null)`), fetches weekdays in bounded parallel chunks (`parallel = 4`), supports cancellation, and preserves existing historical rates.
* **Duplicate Search & Privacy Guards (`search.dart`, `overview.dart`)**: Deduplicates `SparePart` hits already copied into `st.items`, excludes `'Changes'` from default empty-query browsing, and keeps asking-price margin controls owner-scoped.

---

## 3. Live Data Reconciliation Audit (`2026-12-07`)

Reconciliation confirms **row-level alignment** between the source workbooks and live app records as of `2026-12-07`, with **zero conflicts, zero omitted rows, and zero app-only workbook rows**. Note that record counts reflect stored entries/flags rather than unique real-world events or missing physical parts.

### 3.1 `07' Porsche 911 (997.1) Carrera 4S Cabrio` (`Proje_997_Cabrio.xlsx`)

| Sheet | Imported | Transformed | Conflicting | Omitted | App only |
|---|---:|---:|---:|---:|---:|
| Bütçe (budget) | 10 | 0 | 0 | 0 | 0 |
| Harcamalar (costs) | 75 | 1 | 0 | 0 | 0 |
| Bakım_Planı (maintenance plan) | 39 | 1 | 0 | 0 | 0 |
| Yapılanlar (work done) | 21 | 0 | 0 | 0 | 0 |

* **Excel Accounted For:** `147` rows (`145` imported + `2` transformed).
* **AI-Sourced Records:** `27` Wishlist, `129` Notebook, `42` Work done (`198` total AI records; `63` total Work done records combined with Excel).
* **Transformed Rows (2):**
  * `Harcamalar` — `No 75 · Kaporta - boya avans`: `budget` updated in app from blank to `b1`.
  * `Bakım_Planı` — `Tente hidrolik sistemi yağlanması`: `years` updated in app from blank to `2`.
* **Open Review Queues:**
  * Wishlist items reading like work done: `0`
  * Older maintenance ticks not yet Work done: **`29`** *(Action required: review in `MaintReviewPage`, linking to existing `Work done` records where matched rather than creating duplicates).*
  * Priced budget lines with no planned work: `0`
  * Possible duplicate planned work (same budget line): `0`
  * Unlinked purchases: `0`

### 3.2 `74' Ford Mustang II` (`Proje_FM2.xlsx`)

| Sheet | Imported | Transformed | Conflicting | Omitted | App only |
|---|---:|---:|---:|---:|---:|
| Bütçe (budget) | 27 | 0 | 0 | 0 | 0 |
| Harcamalar (costs) | 191 | 0 | 0 | 0 | 0 |
| Bakım_Planı (maintenance plan) | 0 | 0 | 0 | 0 | 0 |
| Yapılanlar (work done) | 0 | 0 | 0 | 0 | 0 |

* **Excel Accounted For:** `218` rows (`218` imported + `0` transformed).
* **AI-Sourced Records:** `26` Wishlist, `174` Notebook, `16` Work done (`216` total AI records).
* **Open Review Queues:**
  * Wishlist items reading like work done: **`2`** *(Action required: confirm whether completed or still open in `MaintReviewPage`).*
  * Older maintenance ticks not yet Work done: `0`
  * Priced budget lines with no planned work: **`10`** *(Action required: link restoration work budget lines to planned work for `DEF-04` progress accuracy; leave non-work purchases unlinked).*
  * Possible duplicate planned work (same budget line): `0`
  * Purchases not linked to a part or the shelf: **`174`** *(Action required: classify across installed/spare parts, shelf consumables/tools, labor, or shipping—including multi-quantity items such as `Mega Fuse 175 Amp (2 adet)` as one purchase linked to traceable part records without double-counting cost).*

### 3.3 Combined Baseline Summary (`2026-12-07`)
* **Total Excel Rows Accounted For:** `365` (`37` budget, `267` costs, `40` maintenance, `21` Excel work done; `2` transformed; `0` conflicting/omitted/app-only).
* **Total AI-Sourced Records:** `414` (`53` wishlist, `303` notebook, `58` work done).
* **Total Open Review Flags:** `215` (`29` Porsche legacy ticks + `186` Mustang flags across unlinked purchases, budget lines, and wishlist-as-work-done items).

---

## 4. Verification Matrix & Action Plan (Claude, Gemini, Owner)

1. **Claude (Implementation & Code Evidence):**
   * Audit and fix `AUD-18-01` (`jobTotal` currency handling for `'TL'`) and `ARC-03`–`ARC-05`, `ARC-07`–`ARC-08`, `ARC-11`, `ARC-13` (destructive/undo/batch/reference/collision safety), followed by `ARC-06`, `ARC-09`, `ARC-10`, `ARC-12`, `ARC-14`, `ARC-15`, `AUD-18-02`–`AUD-18-06`, `UX-01`, and `UX-02`.
   * Provide exact file/line evidence, regression tests, and migration notes for each change.
2. **Gemini (Independent Technical & QA Verification):**
   * Independently verify fixes against disposable test fixtures and Firestore emulator/integration scenarios covering pending-then-rejected writes, >400-op batch partial failures, stale previews, concurrent edits, cross-app inventory/diecast isolation (`inventory` vs. `items`), and currency totals.
   * Re-check live reconciliation reports and audit register consistency without modifying production owner data.
3. **Owner (UAT & Data Hygiene):**
   * Keep source `.xlsx` workbooks untouched and verify production backups before running destructive/undo/migration paths.
   * Work through the `29` Porsche legacy maintenance ticks and the `186` Mustang review items (`174` unlinked purchases, `10` budget lines, `2` wishlist-as-work-done items), and validate presentation mode privacy and existing image thumbnails.