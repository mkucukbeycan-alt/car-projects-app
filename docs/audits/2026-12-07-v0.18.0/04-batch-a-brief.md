# MK's Garage — Batch A Implementation & Verification Brief

**Target Baseline:** `v0.18.0` (`main` at `eabde36`)  
**Priority Scope:** **Batch A — Data Safety** (`ARC-03`, `ARC-04`, `ARC-05`, `ARC-07`, `ARC-08`, `ARC-11`, `ARC-12`, `ARC-13`, `AUD-18-01`) + **Document Retention** & **Integration Verification** guardrails from the board review.

Please implement **Batch A only** in a single dedicated PR/branch without modifying production owner data, without running unapproved bulk migrations on existing records, and without adding unrelated features or AI integrations.

---

## 1. Required Changes by Finding

### `ARC-03` — Merge Undo (`lib/packages.dart`, `lib/store.dart`, and undo UI)
- When combining wishlist/planned-work items, persist `keepAfter` alongside `keepBefore` on the merged record so undo knows what the survivor looked like right after the merge.
- On undo:
  - Refuse with a clear reason if the survivor was deleted or if the merged record has itself been merged again (chained merge).
  - Detect concurrent changes between opening undo/preview and executing undo.
  - Restore only fields that still match `keepAfter`.
  - Surface any fields changed since the merge and ask/let the owner choose whether to keep the current value or revert.
  - For legacy merges lacking `keepAfter`, prompt on every field where the current survivor differs from `keepBefore`.

### `ARC-04` — Maintenance Tick Undo (`lib/store.dart`)
- Compare against the full original migrated record (including any `km` originally present).
- Delete a `src == 'migrated' && lines.isEmpty` job on undo **only** when it is still untouched relative to its initial migrated state (same date and title, `maint == [m.id]`, unchanged initial `km`, no added `note`, and zero incoming references from wishes, photos, or evidence).
- Otherwise, preserve the job record, detach only `m.id`, report why the record was kept, and restore the original tick entry (preserving year-only `YYYY` dates).

### `ARC-05` & `ARC-12` — Confirmed Deletion, Server-Verified Shared Files & Durable Deferred Cleanup (`lib/store.dart`, `lib/screens/data_checks.dart`, etc.)
- Delete Storage files **only** when remote deletion is `confirmed` (never while `pending` or `failed`).
- Before deleting car files, query active file references from the server (library, other cars, and their photos/docs). If any server read fails, keep the files and report that cleanup can be retried.
- Ensure deferred Storage cleanup remains accessible from **Data checks** or the operation journal after a car record has been deleted—do not rely exclusively on a car editor that may no longer exist.
- Preserve documents associated with a deleted vehicle in the Library along with historical vehicle association metadata where appropriate; do not silently convert vehicle-specific administrative records into generic technical references.

### `ARC-07` — Spare & Document Migration Undo (`lib/store.dart`)
- Before removing copied inventory records on undo, check whether the item was subsequently fitted to a car, moved, linked to a purchase, or referenced by `BuildItem.items`.
- Before removing copied library items on undo, check whether the item was linked to another car, edited, or referenced via `lib:` in spec lines or photos.
- Remove only untouched, unreferenced copies; explicitly report retained items by name and mark the operation `"partly undone (N kept)"` when any record is retained.

### `ARC-08` — Multi-Batch Writes & Restart-Durable Status (`lib/store.dart`)
- Do not write `done` for pending writes; persist `pending` across app restarts until confirmed, and mark `partial` when a later batch fails after an earlier batch succeeds.
- Do not assume identical document IDs alone guarantee idempotent recovery: check whether already-written records were subsequently modified, retry only incomplete operations idempotently, and state clearly that multi-batch runs are not atomic across batches.

### `ARC-11` — Typed Incoming-Reference Deletion Guard (`lib/reimport.dart`, `lib/store.dart`)
- Build typed `kind:car:id` incoming references across all collections, including inventory/shelf purchase links (`costCar` + `cost`, including cross-car links), `Job.maint`, and wish `job` links.
- Block deletion in preview with clear reasons, and **revalidate** typed incoming references at execution/apply time to catch concurrent changes between preview and deletion.

### `ARC-13` — Transactional Document Copy & Conservative Legacy Removal (`lib/integrity.dart`, `lib/store.dart`)
- Execute document copy inside a Firestore transaction that re-reads target library IDs and skips any newly created collisions, reporting them as clashes.
- When removing old car document records after copying, remove only records whose fields match the library copy (ignoring `cars`/`legacy`), keeping differing records and reporting them explicitly.

### `AUD-18-01` — `jobTotal` Currency Consistency (`lib/screens/jobs.dart`)
- Use `v.inCur(car.currency)` for linked ledger costs in `jobTotal` for currency-conversion consistency across vehicle currencies.

---

## 2. Integration Verification & Deliverable Requirements

1. **Disposable-Data Integration / Emulator Harness**: Add integration/emulator-capable test coverage on disposable test data (never touching live owner records) for:
   - Pending writes subsequently rejected (`ARC-05`, `ARC-08`)
   - Partial multi-batch failure and recovery after restart (`ARC-08`)
   - Undo following subsequent record enrichment (`ARC-03`, `ARC-04`, `ARC-07`)
   - Concurrent changes between preview/undo and execution (`ARC-03`, `ARC-11`, `ARC-13`)
   - Shared-file reference preservation & server-read fallback (`ARC-05`, `ARC-12`)
   - Cross-application inventory isolation (`inventory` vs. `items`)
   - Linked-record deletion protection (`ARC-11`)
2. **Unit & Regression Tests**: Add unit tests covering all Batch A edge cases and `AUD-18-01`.
3. **Audit & Housekeeping Artifacts**:
   - Bump version for the Batch A PR.
   - Add a Batch A change report in `docs/audits/` referencing original IDs (`ARC-03`, `ARC-04`, `ARC-05`, `ARC-07`, `ARC-08`, `ARC-11`, `ARC-12`, `ARC-13`, `AUD-18-01`) and keeping `developer-fixed`, `independently verified`, and `owner-accepted` statuses separate.
   - Update superseded V-checks in `docs/audits/README.md` (including `V-1`, `V-12`, and `V-18` where applicable).