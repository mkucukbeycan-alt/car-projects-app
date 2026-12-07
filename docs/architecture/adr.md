# MK's Garage: architectural decisions and phased implementation plan

- **Status:** Phase 1 is in progress (it was accepted as immediate improvements). **Phases 2–7 wait for Mehmet's approval.**
- **Date:** 2026-12-07.
- **Supersedes:** the proposals in [2026-12-07-record-relationships-review.md](2026-12-07-record-relationships-review.md). That document stays unchanged as the original assessment.
- **Inputs:**
  - the original assessment (PR 30)
  - the independent reviews by ChatGPT and Gemini, relayed by Mehmet
  - Mehmet's decisions of 2026-12-07 12:50Z
  - the audit register in [../audits/README.md](../audits/README.md)
- **IDs kept:** every UAT (UAT-1…7, UAT-T1) and audit ID (DEF-, RSK-, IMP-, S2-, ARC-) keeps its meaning.

**Ground rules for every phase**
- No structural migration or bulk data change runs without Mehmet's explicit approval of that specific run.
- Each migration first shows a preview of what it would change. It is reversible: the old fields are kept until a later, separately approved clean-up.
- Nothing is re-imported, overwritten, deleted or reclassified automatically.
- Money keeps strict dates and Excel-parity formulas (DEF-02, IMP-01).
- No AI integration, and no unrelated features.

---

## Part A: architectural decisions

### ADR-1: Physical items and configuration are different records (UAT-1, UAT-2)

**Decision**

There are two record types, linked to each other.

| | **Configuration record** (existing build sheet, `garage/{car}/build`) | **Physical item** (new, `users/{uid}/items`) |
|---|---|---|
| Describes | A component position or feature **of a car**: what the car has, had from the factory, or does not have | **One physical object** you own: a fuse, a caliper, an engine |
| Examples | "Front brake calipers", "Steering wheel", "Rear spoiler: Not fitted", "Drive: AWD (factory)" | "Mega fuse 175 A #1", "Mega fuse 175 A #2", "Carbon 991 steering wheel" |
| Fields kept | unit, name, number, maker, tags, confidence, installation status (incl. Not fitted), factory info, system, position | — |
| New fields | `items: [itemId]`: the physical item(s) fitted in this position, optional | `carId` ('' = workshop), `state` (Ordered / In stock / Fitted / Removed / For sale / Sold / Scrapped / Lost), `location` (free text: "Workshop shelf B"), `slot` (config record id while fitted), `cost` and `unitCost` (purchase link), partNo, brand, name, note, `src`, `createdAt` |

- **One authoritative record per physical object.** Moving an item from the workshop to a car changes **fields** (`carId`, `state`, `slot`, `location`). The record never moves between collections, so every purchase, photo, document and job reference to it stays valid. This is Mehmet's decision 1.
- **Why a user-level collection:** an item can belong to no car, or move between cars. Firestore paths are fixed once a document is created, so an item kept under one car would have to be copied to change car, which breaks identity. Security is unchanged, because `users/{uid}/**` is already owner-only. Queries by `carId` and `state` are simple single-field queries.
- **Configuration records are not inventory.** "Not fitted", factory and absent components are never items and are never counted as stock (same rule as v0.9.6).
- **Existing data:**
  - **Spare parts (`users/{uid}/parts`)** become items **with the same document ids**. That is a copy into `items`; the old docs are kept, read-only, until a separately approved clean-up.
  - **Build-sheet records** stay configuration records. Items for fitted parts are created only when you want them, for example from a purchase. No bulk conversion.
  - **Shelf** stays for consumables and tools (litres, packs). It gets a `cost` link and is not split into units.

**Rejected alternative: build-sheet records as items.** It mixes "position on the car" with "object". It cannot represent a garage-wide spare without moving records, and a spare would disappear from the car's history when moved.

### ADR-2: Immutable identities and Excel source keys (RSK-01, Mehmet decision 2)

- **Every record's Firestore document id is permanent**, and all references use it. Ids are never derived from names, titles, dates or row positions **for new records**.
- **Imported records** get two new fields:
  - `srcKey`: where the row came from, e.g. `{file: "Proje_997_Cabrio", sheet: "Harcamalar", key: "No 102"}`. For sheets without a No column, the key is the row's content key.
  - `fp`: a fingerprint used to match rows, e.g. date + amount + currency for costs, and item + interval for maintenance.
- **Existing documents keep their ids**, including the old `x102`, `b5`, `m3`, `jm1`. Renaming documents would break references. From then on those ids are treated as opaque. Re-import matches rows by **`srcKey` + `fp`**, never by document id or position. This makes the position-based ids (`m…`, `jm…`) harmless without moving anything.
- **New imported rows** get auto ids.
- **Migration (Phase 2):** a one-time, previewed run writes `srcKey` and `fp` onto existing imported records. Rows it cannot match with certainty are listed for you. They are never guessed.

### ADR-3: Re-import is a reviewed three-way merge (RSK-01, Mehmet decision 3)

- Each imported row stores `xl`: a **baseline** of the values Excel gave at the last import.
- On re-import, field by field:
  - Excel changed and the app did not: take Excel's value.
  - The app changed and Excel did not: keep the app's value.
  - **Both changed:** a conflict, shown in the preview. **You choose**, and the default is keep.
- **First import after this change** (old rows have no baseline): the preview shows every field where Excel and the app differ, side by side. **Nothing is assumed authoritative.** Rows you don't decide stay untouched and stay listed.
- App-originated fields and all links are never written by an import.
- Rows gone from Excel are listed, not deleted. A row with app links is never deleted.
- A matched row whose fingerprint changed (e.g. No 102 now has another date or amount) is shown as "same purchase?" for confirmation.

### ADR-4: Historical dates (UAT-5.1, Mehmet decision 4)

- **Form:** an event date is `YYYY-MM-DD`, `YYYY-MM`, `YYYY` or empty (unknown). It is stored as a plain string, so there is no schema change. The creation time is never used as an event date.
- **Precision carries through:**
  - A year-only completion plus a 1-year interval gives "due **2026**", never 1 January 2026.
  - A month-only date gives "due **2026-05**".
  - The current maintenance due calculation is already year-based. It will keep each date's precision.
- **Sorting:** a partial date sorts at the start of its period, and ties keep their order.
- **Money stays strict:** costs, budget and garage costs use `isDay` only (DEF-02).
- **Used for:**
  - photo `taken`
  - document date
  - build-sheet fitted and removed dates
  - Factory vs now change date
  - job, maintenance and notebook dates
  - AI-record import (year-only dates kept)

### ADR-5: Maintenance has three layers (UAT-6, Mehmet decision 5)

| Layer | Record | Holds |
|---|---|---|
| **Policy** | MaintItem (existing) | What and how often: interval years / km (owner-defined text kept as written), `basis` (Manufacturer / Owner), `condition` (condition-based items), group |
| **Planned occurrences** | MaintItem `planned: [years]` | Years marked to be done. Imported from the **green** cells and editable. **Light pink** means no intervention planned, so nothing is stored. **Yellow** has no meaning (Mehmet, 7 Dec 2026: only a visual aid for the current and past years), so it is ignored. |
| **Actual events** | Job, shown as **Work done** | The one authoritative completion: historical date, km, linked policy items (`maint: [ids]`), parts/items, photos, documents, costs (job lines) |

- **One source of truth:** a policy item's "done" history is **derived** from the Work done records that link to it. Correcting a job's date or km therefore changes the next due date everywhere, with nothing else to update.
- **Legacy `done` entries** (Excel ticks, entries logged in the app) are shown as they are. A previewed migration in Phase 5 turns each one into a Work done record, or links it to an existing one, then marks it migrated. Approval is required.
- **Planned work statuses:** Open → Planned → In progress → Done / Dropped, on the existing WishItem.
  - **Wishlist** = Open items.
  - **Planned work** = Planned and In progress items.

  These are two views of one record type. Done links to its Work done record.
- **Separate actions stay separate policy items:** e.g. an oil top-up is condition-based; an oil and filter change is 1 year / 10,000 km.

### ADR-6: Factory vs now (UAT-5.2, 5.3, Mehmet decision 6)

- A spec line may reference **several** configuration records, `parts: [buildIds]`. Example: AWD → RWD references the front differential, the front drive shafts and the transfer components. The line's "Now" summary is curated. The detail is never typed twice: it is shown from the referenced records.
- `evidence: [ref]` points at existing documents or photos. New spec uploads are stored **once**, as Documents of kind "Spec sheet". The old `Car.specSheets` keep working and are listed with them.

### ADR-7: Search (UAT-3)

Search adds costs, budget lines, maintenance, documents, garage running costs and Factory vs now lines.
- Each result shows its kind, its car and the key detail, and opens the record.
- Costs appear only in the owner app. Presentation mode has no search.
- Links are shown on results ("→ 2 items"), never as duplicate results.

### ADR-8: Controlled review of imported records (Mehmet decision 7)

A "Review imported records" queue lists candidates. **Every change is your choice, one record at a time.**
- wishlist items that look like completed events
- AI-record rows that were skipped (maintenance tables, spares not on the shelf)
- year-only dates that were dropped
- build-sheet rows with an unclear status (ARC-01)
- purchases with no linked item

Source text and provenance (`from`, `src`, original row) stay on every record.

### ADR-9: One document store; car Documents are a filtered view (UAT-DOC-01, 7 Dec 2026)

**Finding (verified in code, v0.15.1).** Documents live in two places:
- `garage/{car}/docs` (CarDoc): papers uploaded under a car's Documents. One car each. Kinds: Registration, Insurance, Inspection, Spec sheet, Invoice, Manual, Other.
- `users/{uid}/library` (LibraryItem): manuals, catalogues, diagrams. Linked to many cars or to none (whole garage). Linked items already show in the car's Documents › Technical.
- Legacy `Car.specSheets` (photos of the spec sheet, before Phase 6).

The garage Library station counted `library` only. So Mehmet's 15 Porsche uploads (10+ manuals) showed as 0. Search already covers both stores. Evidence references use `doc:` and `lib:` prefixes.

v0.15.2 (PR 42) is an interim fix with no data change. The Library lists car Manual and Spec sheet documents where they are, and counts them.

**Decision (proposed):**
- `users/{uid}/library` becomes the **one** document store. It is the existing collection, so no new system is added.
- A document has a permanent id and the existing file fields (url, thumb, mime, link). It also has:
  - `kind`: the union of both kind lists. Existing values are kept as stored, never reclassified.
  - `tarih`, `due`
  - associations: `cars[]` (empty = general / whole garage), `parts[]` (build sheet and inventory ids), `jobs[]` (work done and planned work), `spec[]` (Factory vs now line keys), `tools[]` (shelf ids).
- A car's Documents page is the library filtered by `cars` contains that car. The garage Library shows everything, with kind and car chips.
- Counts are unique ids, never associations.
- Uploads from any module (car Documents, spec upload, Library, evidence picker) write to this store.
- Presentation mode keeps hiding private kinds (registration, insurance, invoices).
- Photos stay in the gallery (ADR-1, Phase 4); a photo is evidence, not a document.

**Migration (approved run only, per car, logged in `users/{uid}/migrations`, undoable):**
- Copy each `garage/{car}/docs/{id}` to `users/{uid}/library/{id}`, keeping the **same id**. All metadata and the same Storage url/thumb are kept, and no file is moved. Add `cars: [car]` and `legacy: 'garage/{car}/docs/{id}'`.
- Existing `doc:{id}` evidence references keep resolving, because the id is the same. No reference rewrite.
- If an id already exists in the library, report it and skip it.
- Readers hide a car doc once its library copy exists. The old car docs are deleted only after a second, separate approval.
- Undo deletes only the copies that the run created.

**Open question:** when a car is deleted (DEF-01), what happens to a document linked to that car only? Recommended: keep it as a general document, and ask in the delete dialog.

### ADR-10: Planned work, work packages and budget lines (UAT-JOB-01, 7 Dec 2026)

**Finding (verified in code, v0.15.1):**
- **To do** = planned-work items (`garage/{car}/wish`) with `must` and an active status. Budget lines (`garage/{car}/budget`) never appear in To do by themselves.
- A planned-work item has **one** optional `budget` id. Any number of items may point at the same budget line.
- The money stays only on the budget line and on the costs that point at it (`Cost.budget`). Linking more items therefore never duplicates an amount.
- Completion is already independent of budget use (DEF-04, Phase 7): progress counts planned-work statuses only.
- **The duplicates came from the app, not from the data model.** Phase 7's "Priced work not in planned work" could only *add a new* item for an unlinked budget line. It created "AOS Yenileme" and "Coolant System Yenileme" next to the AI-record items ("Replace AOS", water pump / thermostat / hoses). Linking the budget line to "Replace AOS" afterwards left two items for one piece of work.
- There is no parent/child relation, and no way to combine two items without deleting one (deleting loses notes, provenance and links).

v0.15.2 (PR 42), interim:
- "Link to an existing item…" is now the first choice for an unlinked budget line.
- Budget lines that more than one active item points at are listed (read-only) in the reconciliation and the review counts.
- Nothing is merged or deleted.

**Decision (proposed):**
1. **Budget lines stay as they are.** Several items may reference one line, and the amount counts once. Unlinked priced lines go to the review list as now. The review offers "link to an existing item" first and "add new" second.
2. **Work packages:** one level only: a package or a project holds tasks, and a task holds nothing (clarified for audit ARC-14, v0.21.0). An item may have `parent` (the id of another planned-work item). The editor offers as parent only items that are not themselves inside a package and are not the item or one of its tasks (`parentChoices`), so no cycle can be made.
   - To do shows the parent with its children, expandable and collapsible (collapsed by default).
   - A child keeps its own status, Work done link, notes and evidence.
   - The parent's status is the owner's; the app only *suggests* Done when every child is Done or Dropped.
   - A budget line may sit on the parent, on a child, or on both, and its amount still counts once.
3. **Progress (Phase 7 rule, refined):** a parent that has children is a container and is not counted itself; its children are. An item with no children counts as now. *Needs Mehmet's confirmation.*
4. **Combining duplicates (reviewed, one pair at a time).** The owner picks two items and chooses one action:
   - **Same work: combine.** The owner picks which item survives and its title. The other item is **kept**, with status `Merged` (terminal, hidden from To do and progress like Dropped) and `mergedInto: id`. The survivor gains:
     - notes appended with their source ("From *AOS Yenileme* (Budget, 7 Dec): …")
     - the budget link, if it has none
     - Work done, photo and document links as a union
     - `also[]` provenance: from, src, srcKey of the merged item. The survivor shows these as a "Combined from" section with the merged item and its budget line and Work done record as links (audit ARC-14, v0.21.0); display only, amounts count once
   - **Part of it: make child.**
   - **Different work: keep both.** Recorded as reviewed, so it is not suggested again.
   - Undo restores both items exactly.
   - Re-import (ADR-3) still matches the merged item by its own srcKey, so it is never recreated.
5. **No automatic merging.** Suggestions come only from structure (two active items on one budget line, or an item created from a budget line that another item already links), never from similar wording or translation (e.g. "Yenileme" vs "Replace").

**Open question:** progress counting for work packages (point 3).

### ADR-11: Vehicle status, project scope and progress (UAT-PROG-01, 7 Dec 2026)

**Finding (verified in code, v0.15.2).** The Porsche showed "6 of 34 planned jobs completed — 18%". The Phase 7 rule (`carProgress`) counts **every** planned-work item that is not Dropped:
- must do and nice to have alike;
- items that are really future maintenance (e.g. the 2027 major service, AOS / coolant renewals planned for it);
- duplicates (ADR-10).

The 63 Work done records are history and never counted, which is correct, but nothing showed that the car is restored and running. Its owner-set `condition` (Running / Under restoration / Off the road / Stored) already exists but played no part. The numerator must **not** become the Work done count: those records mix maintenance, purchases, grouped jobs and repeated history.

v0.15.3 (PR 44) is an interim fix, display only. No percentage anywhere. Cars show their condition and the outstanding work: "7 must do · 13 nice to have · 1 in progress".

**Decision (proposed):**
1. **Vehicle status is owner-defined:** the existing `condition` field (values kept as stored). It is shown first and is never calculated.
2. **Progress needs an explicit scope.** A *restoration project* is a planned-work package (ADR-10 `parent`) marked `project: true`, with a name and an optional target date.
   - Its children are the **milestones** (e.g. Body & paint, Engine refresh, Interior, Final assembly). Each has an optional weight, default 1.
   - Progress = weight of Done milestones ÷ weight of non-Dropped milestones.
   - A milestone that is itself a package counts by its own status only, so tasks under it do not each count.
3. **No project, no percentage.** Without an active project, the car shows status + outstanding counts (as in v0.15.3). A finished project shows "Completed {date}" instead of 100%.
4. **Only what the owner puts in the project counts** (clarified for audit ARC-06, v0.21.0). Progress counts the must-do milestones the owner placed in the project, and nothing else. Never counted:
   - anything outside the project, including must-do items;
   - nice-to-have milestones;
   - maintenance plan items: they live in their own collection and cannot be project milestones; future maintenance is maintenance status, not unfinished restoration;
   - Merged and Dropped items (ADR-10);
   - Work done history.
   Garage card, dossier, overview and wishlist all read one helper (`carProject` in lib/packages.dart, drawn by `projectBar`). Weights are effort in days (decided 15:44Z; missing = 1 day).
5. **Four independent indicators**, each on its own line, never combined:
   - restoration progress (project only)
   - documentation completeness
   - budget utilisation (Budget tab)
   - maintenance status: overdue / due soon from `dueOf`, and the next due
6. **Reconciliation first.** The reconciliation page lists, before any progress is shown:
   - shared budget lines and duplicate candidates (ADR-10)
   - planned work that looks like maintenance
   - must-do items with no status change for a long time
   Each item is reviewed by the owner, one at a time.

This replaces the "no manual progress system" rule of 6 Dec, but only for cars where the owner defines a project. The plain task count is retired.

---

## Part B: phased plan

Each phase is reviewed (ChatGPT and Gemini) and merged before the next starts.

### Phase 1: immediate improvements (in progress)

**Scope**
- Search coverage (ADR-7).
- Historical date field and precision rules (ADR-4), including the Factory vs now "defaults to today" bug.
- ARC-01: build-sheet paste recognises every status.
- ARC-02, together with S2-H3: replacement saved as one batch only on Save; no automatic Confirmed or today's date.
- UAT-T1 thumbnail verification with existing photos.

**Data change:** none. Only optional string values, and new paste results.

**Migration risk:** none.

**Regression tests**
- search finds a cost, a maintenance item and a document; no cost in the results without the owner view
- date parse, format and sort for all four forms
- due year from a year-only date
- `_place` for every status word, English and Turkish
- a cancelled replacement writes nothing
- a saved replacement writes both records
- the Factory vs now editor leaves the date empty unless you set it

**Acceptance**
- "Mega" finds both Mega fuse costs.
- A new spec change has no date until one is given.
- A pasted "Not fitted" stays Not fitted.
- Cancelling Replace leaves the old part unchanged.
- Thumbnails match their photos in the existing Porsche gallery (Mehmet checks).

### Phase 2: data-integrity foundations (approval needed)

**Scope**
- ADR-2: `srcKey` and `fp` on imported records, and the matching engine.
- ADR-3: the `xl` baseline and the three-way merge, with the first-import difference preview.
- A **reference checker**, shown in Settings: it lists every link pointing at a missing record (cost → budget, job line → cost, photo → part, wish → budget, …).
- A migration framework: preview → approve → run in batches → log. Each run records a `migrations/{id}` entry with counts and before-values, so it can be undone.

**Migration:** write `srcKey` and `fp` on existing imported rows. This is additive, no id changes, and needs one approval.

**Risks**
- Rows matched wrongly: mitigated by `fp`, and uncertain rows are listed, never matched.
- Batch limits: 400 per batch, already in place.
- Interrupted runs: each batch is idempotent.

**Regression tests**
- Re-import with rows inserted, removed and reordered keeps every link.
- An app-only edit survives.
- A two-sided edit is a conflict.
- A row without a baseline shows its differences.
- A renumbered No is flagged.
- The Excel totals still match.

**Acceptance**
- Re-importing both workbooks shows zero unexpected changes, and every difference is listed.
- The reference checker reports zero broken links, or lists them.

### Phase 3: physical inventory (approval needed)

**Scope**
- ADR-1: the `items` collection.
- "Create items from purchase", with quantity, unit cost and links.
- "Link purchase to item".
- Non-inventory flag on costs.
- "Purchases not yet linked".
- Assign / return / sell actions that change fields only.
- Workshop and car views of the same items.
- Config record → fitted item links.

**Migration:** spare parts copied to `items` with the same ids (previewed, approved). Old docs kept read-only.

**Risks**
- An item and a config record could disagree: the config record shows the item's state, and the item's state is authoritative.
- Allocated unit cost must never be added to totals: tested.

**Regression tests**
- Two items from the Mega fuse cost; the cost total is unchanged.
- An item moved from workshop to car keeps its id, photos and cost link.
- Re-import keeps item links.
- No item counts as both Fitted and In stock.

**Acceptance**
- The Mega fuse example works end to end: one fuse fitted to the Mustang, one on the shelf, both linked to the $10.53 purchase. The ledger is unchanged.

### Phase 4: photos and documents (approval needed)

**Scope**
- `taken` (from the picture's capture date when there is one; otherwise unknown).
- `roles {target: purpose}` overriding the default purpose, for config records and items.
- Before/after uses `roleFor`.
- The evidence reference picker, reused by Phase 6.

**Migration:** none needed. Optional, approved runs: "Read capture dates from stored originals" (phone only) and "Move spec sheets into Documents".

**Regression tests**
- Old photos show unchanged.
- One photo is After for part A and Before for part B.
- An upload never defaults to Before.

**Acceptance**
- The steering wheel / dashboard example from UAT-4 works with one stored photo.

### Phase 5: maintenance lifecycle (approval needed)

**Scope**
- ADR-5: `basis`, `condition` and `planned` years.
- A year grid like Bakım_Planı (green planned, ✓ done, pink none).
- Work done ↔ policy links.
- Derived done history.
- Open / Planned / In progress / Done / Dropped statuses.
- The review queue (ADR-8) for misclassified records.

**Migration:** legacy done entries become Work done records or links (previewed per item, approved). Re-reading the green cells and ticks from the workbook goes through the Phase 2 import preview.

**Risks**
- Duplicate service events when a Yapılanlar job and a tick describe the same service: the preview proposes the link and you confirm it.

**Regression tests**
- Correcting a Work done date moves the next due date.
- A year-only done with a 1-year interval gives due next year, not a day.
- Recurring items are never "completed".
- Top-up and change are independent.

**Acceptance**
- The 997 plan in the app matches the workbook's grid year by year.
- The oil top-up can be moved from the wishlist to Work done by review.

### Phase 6: Factory vs now (approval needed)

**Scope:** ADR-6. Multi-record references, evidence links, and "Now" shown from the referenced records.

**Migration:** none needed. Existing lines keep their text.

**Regression tests**
- The AWD → RWD line references three records.
- Removing a referenced record shows a broken-link warning, using the Phase 2 checker.

**Acceptance**
- Option codes and VIN decode, already in Documents, can be attached without uploading them again.

### Phase 7: progress and final reconciliation (approval needed)

**Scope**
- DEF-04, three separate indicators:
  - physical restoration progress: Planned work statuses only
  - documentation completeness
  - budget utilisation (Budget tab only)
- A **live-record reconciliation** against both workbooks and the AI records, using the Phase 2 engine and the ADR-8 queue. Each source row is shown as imported, transformed, omitted or conflicting.

**Regression tests**
- An over-budget line has no effect on progress.
- Progress changes only when a planned-work status changes.

**Acceptance**
- Mehmet, ChatGPT and Gemini sign off the reconciliation report against the live data.

### Phase 4b: one document store (UAT-DOC-01, ADR-9) (approved 16:02Z, built in v0.17.0)

**Scope**
- LibraryItem gains `tarih`, `due`, `parts`, `jobs`, `spec`, `tools` and the car document kinds.
- Car Documents become a filter of the library. Every upload path writes there.
- The Library count is unique documents.
- Phase 6 link: Factory vs now evidence and spec uploads use library ids; a spec line can list the documents that prove it.
- Data checks gets "Move car documents into the library" (per car, preview, undo).

**Migration:** the ADR-9 copy with the same ids. Old car docs are deleted only on a second approval.

**Regression tests**
- A copied document keeps its id, url, thumb, dates and note.
- `doc:` evidence still opens.
- One document linked to two cars counts once and shows in both cars.
- A general document (no car) shows in the Library only.
- Presentation mode hides private kinds.
- Undo removes only the copies the run created.

**Acceptance**
- The Library shows Mehmet's 15 Porsche documents once each.
- The Porsche Documents page looks as before.
- Search finds them.

### Phase 5b: work packages and duplicate review (UAT-JOB-01, ADR-10) (approved 15:41Z, built in v0.16.0)

**Scope**
- `parent` on planned work; expandable To do; the "all children done" suggestion.
- The combine / make child / keep both review with `Merged` and `mergedInto`, `also[]` provenance, undo.
- Phase 7 link: progress counts children rather than containers. The reconciliation lists budget lines on several items, and the items created from budget lines next to an earlier item on the same line.

**Migration:** none. New fields only; existing items stay top-level.

**Regression tests**
- One budget line on three items counts its amount once.
- A merged item keeps its notes and srcKey, and re-import does not recreate it.
- Undo restores both items.
- A parent with children is not counted in progress.
- Different-language titles are never suggested as duplicates unless they share a budget line.

**Acceptance**
- On the Porsche, "Replace AOS" / "AOS Yenileme" reviewed as one item.
- "Coolant System Yenileme" shown as a package with the water pump, thermostat and hose tasks under it.
- Nothing is lost.

### Phase 7b: progress against a defined project (UAT-PROG-01, ADR-11) (milestones given 16:14Z, built in v0.18.0)

**Scope**
- `project` flag and milestone `weight` on planned work.
- A "Start a restoration project" flow: pick or create milestones, and optionally move existing items under them (owner picks each).
- Project-scoped progress on the garage card, dossier and overview.
- Maintenance status line.
- A "Looks like maintenance" review: the owner links an item to a maintenance plan item or keeps it.

**Migration:** none. No project is created automatically; cars keep the v0.15.3 display until the owner defines one.

**Regression tests**
- Nice-to-have, maintenance and Merged items, and must-do items outside the project, never change progress (ARC-06 test, v0.21.0).
- Work done records never change progress.
- No project → no percentage.
- Weights: 1 of 2 milestones Done with weights 3 and 1 → 75%.
- Budget, documentation and maintenance indicators are unchanged by a project status change.

**Acceptance**
- The Porsche shows "Running" with outstanding counts and no percentage.
- A Mustang restoration project defined by Mehmet shows milestone progress that he agrees reflects the car.

---

## Open questions

1. **Yellow cells in Bakım_Planı:** answered 7 Dec 2026. They have no meaning (a visual aid for the current and past years) and are ignored.
2. **Phase 2 onwards:** approve the plan as a whole, or phase by phase?
3. **Work packages and progress (ADR-10):** count the children of a package instead of the package itself? Recommended: yes.
4. **Deleting a car (ADR-9):** keep documents linked only to that car as general documents? Recommended: yes, asked in the delete dialog.
5. **Restoration projects (ADR-11):** answered 7 Dec 2026. Weighted by effort in days; Mustang milestones: current V6 30, ignition 5, battery tray 1, lower ball joints 1, alignment 2, exterior trim 5 (44 days). No project for the Porsche.
