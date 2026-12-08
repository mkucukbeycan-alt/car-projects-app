# MK's Garage redesign: implementation proposal

Prepared 8 December 2026 for the board, answering [its consolidated response](../audits/2026-12-07-v0.18.0/30-board-consolidated-response-v0222-redesign.md) §6.

**Status: a proposal. No production code or schema has been changed.** The prototype (`lib/prototype/`, branch `claude/project-thread-8ediu4`, PR 64) stays isolated, uses demonstration data and never initialises Firebase. Stabilization (v0.22.x, V-25) stays separate.

Baseline: `main` at v0.22.4. Every change below is **additive and optional**. A record without the new field reads exactly as today. Nothing is reclassified, merged or migrated automatically.

---

## 1. Requirements mapped onto existing records

| Requirement | Existing record (collection) | What is added | Read when absent |
|---|---|---|---|
| Necessity (DB-1) | `WishItem` (`garage/{car}/wish`) | `need`: `must` / `better` / `wish` | from `must`: true → `must`, false → `wish` |
| Parts readiness (DB-2) | `WishItem`; inventory `Item` (`users/{uid}/inventory`, ADR-1) | `WishItem.needs[]` (§2.2); optional item state `Returned` | free-text `parts` shown as today; no readiness claim |
| Timing (DB-3) | `WishItem`; work packages (`WishItem` with children, ADR-10) | `when` (text), `whenKind`, `due` (historical-date format), `visit: true` on a package | no date, never overdue |
| Technical subjects (DB-4) | new subject records (§2.4); `subjects: [id]` on records | subject record + optional link list | the record belongs to no subject; derived grouping by system/subcomponent still shown |
| Investigations | `NoteEntry` kind Question / Diagnostic, status Open / Settled | `subjects`, `evidence`, `supersedes` (§2.5) | as today |
| Durable knowledge | `NoteEntry` (Decision: `why`, `alt` = rejected alternatives, `outcome`, `confidence`, `from` = source); `SpecLine` (ADR-6); `BuildItem` | `evidence`, `supersedes`, `subjects` | as today |
| Readiness and blockers | `WishItem` + linked notes, items, packages, projects | `waitFor` (§2.3); `sequential: true` on a restoration project (ADR-11) | ready unless parts or timing say otherwise |
| Dashboard pins | `Car` | `pins: [blockId]` | relevance order only |
| Financial privacy | `costs`, `budget`, `gcosts`; amount fields on other records | no field; one filter at the assembly boundary (§4) | — |

There are no new root collections under `users/{uid}`, so nothing can overlap the diecast app.

## 2. Exact additive schema and affected write paths

### 2.1 DB-1 necessity: `WishItem.need`

- Values: `must`, `better`, `wish`. A getter `needOf(w)` returns `need`, or `must`/`wish` from the old flag.
- **Write rule:** every save that sets `need` also writes `must = (need == 'must')`. Existing counts, the open-work strip and the progress rules (ADR-11: nice-to-have never counts) read `must` and stay correct.
- Quick Add's future-work default is `wish`. Choosing `better` or `must` is an explicit tap.
- Re-import: wish items are not workbook-owned (`xlFields` has no wish kind), so re-import never touches `need`.

### 2.2 DB-2 parts readiness: `WishItem.needs[]`

One list entry per part the work needs:

```
needs: [
  { k: 'n1',                  // stable key inside the item, never reused
    name: 'Water pump', partNo: '…',
    qty: 1,                   // default 1
    route: 'overseas' | 'local' | 'workshop' | 'opportunistic' | '',
    items: ['<inventory id>', …],   // physical parts allocated to this need
    shelf: '<shelf id>',      // optional: a consumable on the shelf (not reserved)
    fit: 'ok' | 'unsure' | 'no',    // technical suitability; absent = not checked
    note: '…' }
]
```

**Route** (where it will come from) is kept separate from **acquisition and physical state**. That state is never stored on the need: it is read live from the linked inventory `Item.state`, so there is no second copy that could drift.

| Linked `Item.state` | Counts as |
|---|---|
| `In stock`, `Removed` | physically available |
| `Ordered` | ordered, not available |
| `Fitted` on another car or slot | not available |
| `For sale`, `Sold`, `Scrapped`, `Lost`, `Returned` (new) | not available, flagged |
| item missing (deleted) | **broken link**: listed in Data checks, never counted |

**Technical suitability** is independent of availability. `fit: 'no'` never counts as available, whatever the item's state. Not checked or `unsure` counts as in hand, but the work shows "1 part: fit not checked".

**Allocation.** An inventory `Item` is one physical object (ADR-1); a purchase of 2 becomes 2 items ("Make parts"). So quantity is counted in items: a need with `qty: 2` is met by 2 available allocated items.

- An item may be allocated to **one active need at a time**, across all work items and all cars.
- If the same item appears in two active needs (two devices, or an old link), both needs show **"allocation conflict"** and **neither** counts it until the owner removes one link. Nothing is resolved automatically.
- When the work is Done or Dropped, its allocations stop counting.
- When an item becomes `Fitted` through "Work done", it satisfies the need of that work only.
- **Shelf consumables** have free-text quantities ("0.5 L"). They are shown as "on the shelf" and are never reserved or counted as a quantity.

**Integrity and protection:**

- `brokenLinks` adds `wish.needs[].items` and `wish.needs[].shelf`.
- `outgoingLinks('wish', …)` adds `item:<id>` keys, so a link to an item being deleted is refused (strict links, v0.22.2).
- The knowledge export lists them under `to` / `from`.

**Prospective quotes are private.** A price for planned work stays in `budget` (an existing private collection, linked by `WishItem.budget`); `needs[]` holds no amounts.

### 2.3 DB-3 timing and readiness

- `when`: free text for display ("before the spring service").
- `whenKind`: `visit` / `season` / `opportunistic` / `date` / `''`.
- `due`: historical-date format (`lib/hdate.dart`: day, month or year). A year-only date never creates a precise deadline (owner, 7 Dec).
- **Next workshop visit = an existing work package** (ADR-10 parent) with `visit: true` and a `due`. Work joins the visit by its existing `parent` field. There is no new visit record.

**Blockers.** One optional list on the work item:

```
waitFor: [ {kind: 'note', id}, {kind: 'wish', id} ]
```

It holds only direct links: an open investigation, or prerequisite work. There is no chaining engine. A prerequisite's own blockers are not followed.

A restoration project (ADR-11) may set `sequential: true`. A milestone then waits for every earlier milestone, by `ord`, to be Done.

**Derived readiness.** Nothing is stored; the first rule that applies gives the state, and every other reason is listed under it:

1. **Deferred / keep an eye out:** `whenKind == 'opportunistic'`, or `need == 'wish'` with no `due`. Never overdue.
2. **Blocked by investigation:** a `waitFor` note that is still Open.
3. **Awaiting prerequisite work or stage:** a `waitFor` work item not Done, or an earlier milestone in a sequential project.
4. **Awaiting parts:** any need not met. That is: no item linked and the route is not `workshop`; an item linked but ordered or not available; `fit: 'no'`; an allocation conflict; or a broken link.
5. **Ready.**

`outgoingLinks('wish')` adds the `waitFor` targets, and `brokenLinks` checks them.

### 2.4 DB-4 persistent technical subjects

**Recommended storage: a small subcollection `garage/{car}/subjects/{id}`:**

```
{ title, system, sub,            // descriptive only; renaming systems never changes the id
  state: 'open' | 'quiet' | 'closed',
  summary, createdAt,
  mergedInto: '<id>' }           // set when the owner merges two subjects; never deleted
```

Records join a subject with an optional `subjects: [id]` list. The list can go on wish items, notes, jobs, photos, documents, build items, inventory items, maintenance items and spec lines. It follows the existing `also` pattern.

- **Identity is the document id.** It survives closing or deleting an investigation, completing work, and renaming or reclassifying systems.
- **A subject is never deleted.** It is closed or merged, with `mergedInto`, and readers follow that one hop.
- **Linking is opt-in.** Quick Add suggests a subject as a removable chip. Existing records are never linked in bulk. A "Suggest records for this subject" list may propose matches by system and subcomponent; each one needs a tap.
- **Cross-system:** a subject has one home system, and its records can come from any system.
- **AI and specialist findings:** a finding is a `NoteEntry` with `from` set to its source and confidence Hypothesis. It joins the subject by its link list, and nothing about the subject changes.

**Conflict with the owner's brief.** The 7 December brief asked for no new collections. If the owner keeps that rule, the alternative is a `subjects` array inside the car document, with the same fields per entry. It works for dozens of subjects. The costs: editing one entry needs a read-modify-write transaction; protected deletion cannot mark an entry (acceptable, since subjects are never deleted); and the car document grows with each subject. **The owner chooses.** The links on records are the same in both cases.

### 2.5 AI-ready knowledge fields

These go on `NoteEntry`, all optional:

- `evidence`: a list of `photo:` / `doc:` / `lib:` references. It reuses `lib/screens/evidence.dart`, which already does this for spec lines.
- `supersedes: noteId`: a later decision replaces an earlier one, which stays visible as superseded.
- `subjects`.

Already present: `why`, `alt` (rejected alternatives), `outcome`, `confidence` (Confirmed / Hypothesis / Unknown), `status` (Open = resumable investigation), `from` (source).

**Rule:** nothing sets `confidence: 'Confirmed'` except the owner's own tap. Text that an AI imports defaults to Hypothesis, and agreement between AIs never promotes it.

### 2.6 Write paths affected

All writes keep going through the existing Store methods. They are listed here because each must carry the new fields over.

| Write path | Change |
|---|---|
| `Store.saveWish` (`saveDoc` = full `set`) and the wish editor | add `need`, `needs`, `when`, `whenKind`, `due`, `waitFor`, `subjects`, `visit`, `sequential` to `keptFields` (`lib/edit.dart`), so editors that don't show them never drop them; `must` written in step with `need` |
| wish link saves | go through `saveLinked` (strict, v0.22.2) when `needs[].items` or `waitFor` gains a target |
| `wishToWork`, `moveDone`, combine/uncombine (`packages.dart`), undo plans | carry the new fields; combine keeps both items' `needs` (no dedupe by wording) |
| inventory `fitItem` / `unfitItem` / item delete | no change to stored needs; readiness re-derives; item delete goes through the strict-link check |
| notebook saves | `evidence`, `supersedes`, `subjects` kept by `carryOver` |
| subject create / close / merge | new small Store methods, logged with `logChange` |
| `Car` save (merge write) | `pins` kept by the existing merge |
| knowledge export | the new fields are exported raw; links added to `to` / `from` |
| re-import (`reimport.dart`), `xlkeys`, protected deletion, finance (`garage_money`, `calc.dart`) | **unchanged**; regression suite must stay green |

## 3. Mobile section navigation: two options for the owner

- **A. Scrolling strip (current prototype).** All nine names are in one horizontal strip under the car header. Parts, Photos and Documents sit off screen on a 412 px phone until you scroll.
- **B. Compact picker (new, prototype `?nav=picker`).** One row shows the current section with ▾, a Home shortcut and **All sections**. "All sections" opens a sheet with the nine sections as a 3 × 3 grid, so every section is one tap away and none is hidden.

Recommendation: **B**. Every section stays discoverable, it is the same tap count as the strip for sections off screen, and it keeps the header small. The desktop keeps the side list in both options.

Screenshots in project files `designs/redesign/`:

- `50-nav-strip-phone.png` (A)
- `51-nav-picker-phone.png` (B)
- `52-nav-picker-sheet-phone.png` (B, sheet open)

## 4. End-to-end financial privacy

One function at the data-assembly boundary, `lib/privacy.dart`, defines what is private:

- the `costs`, `budget` and `gcosts` collections;
- amount fields elsewhere: `Item.unitCost`/`pb`, job-line `tutar`/`pb`, car `faiz`, `margin`, `stopaj`, the rate tables;
- links to costs, shown only as "N linked costs" with no amount.

Each consumer calls it:

| Consumer | Today | Proposed |
|---|---|---|
| Search | Costs, Budget and Garage running costs are listed by default | private kinds off by default; "Include private finances" switch, off again on leaving |
| Knowledge export (v0.22.3) | includes `costs`, `budget` and all amount fields (owner asked for purchases, 21:29Z) | "Include private finances" option, **default off**; README states which it was |
| Presentation mode, shared dossier | costs, notes, plate and VIN already excluded | unchanged; uses the same filter |
| Notebook change log | costs not logged | add a test that no change entry contains an amount |
| Diagnostic and error messages | show the exception text only | test: no amount in a `SyncError` message |
| Future AI context builder | — | must use the filter; finances only on explicit owner request |

## 5. Regression risks and verification plan

| Risk | Guard |
|---|---|
| An editor drops new fields on save (full `set`) | unit test per editor path: save without the field, then the field is still there |
| `must` and `need` drift | test: every `need` write sets `must`; old records read correctly |
| An unavailable, unsuitable, ordered, returned, missing or conflicting item counted as ready | table-driven tests over every `Item.state` × `fit` × allocation case |
| One item counted for two needs | test: same item in two active needs gives a conflict on both and ready on neither |
| Broken links not found | `brokenLinks` tests for `needs.items`, `needs.shelf`, `waitFor`, `subjects` |
| A link to a record being deleted | protected-deletion tests extended to item and subject targets (emulator scenario) |
| Re-import, claims, deletion or finance changed | full existing suite (318 tests) and the 23 emulator scenarios stay green; finance golden totals per car unchanged |
| Subject identity lost | tests: close or delete the case note, rename the system, merge two subjects; links still resolve |
| Financial leaks | tests: search, export (default), presentation and logs contain no private kind or amount field |
| Dashboard reads and rebuilds | Store already listens to every car's collections at start (`store.dart` ≈ l.385), so blocks add **no Firestore reads**. Measure: count snapshot listeners and reads in the emulator before and after (target: equal); time block derivation on a fixture with 500 wish/notes/items (target < 5 ms per car); memoize per car on collection revision counters so a snapshot for one car does not rebuild another |
| Prototype data leaking into production | the prototype stays on its own entry point without Firebase; production code never imports `lib/prototype/` (analyzer rule or test) |

**Acceptance per stage.** Developer tests and emulator evidence, then the board's source review, then owner UAT on test data. The tiers are recorded separately, as for v0.22.2.

**Proposed stages.** Each is its own release:

1. Navigation shell and dashboard, presentation only, no schema.
2. DB-1 and DB-3, with the privacy filter.
3. DB-2 and readiness.
4. DB-4 subjects and the knowledge fields.

## 6. Decisions requested

- **Board:** review §2 to §5 (Gemini: integrity, allocation, reads; ChatGPT: product fit).
- **Owner:**
  - mobile navigation A or B;
  - subjects as a subcollection (recommended) or inside the car document (keeps "no new collections");
  - knowledge export default without finances;
  - authorisation of stage 1.
