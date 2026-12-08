# Stage 3 proposal: parts readiness, parts in Work done, part history

Status: **proposal, not authorised.** Board response received 2026-12-08 ([doc 35](../audits/2026-12-07-v0.18.0/35-board-stage3-response.md)): approval recommended with the safeguards in §8, which this version adopts. It needs the owner's go, and the board may review it. It covers the reconciled Stage 3: DB-2 parts readiness and R4 + R5 (parts in Work done, part history). It also takes in the board's Stage 3 clarifications (doc 31), Gemini's chronology check (doc 34, check 5) and the owner's decisions of 8 December (below). Nothing in it is built.

Principles that govern it: "Capture freely. Link flexibly. Preserve history. Count costs once. Retrieve intelligently." Every new field is optional. A Work done record with a title and a date still saves.

## 0. Owner decisions this proposal builds on (8 Dec 2026)

| Time | Decision |
|---|---|
| 10:01Z | Garage costs can hold shelf purchases (v0.24.3). |
| 10:18Z | The money is decided at purchase: a car's ledger, or the garage costs. Using a shelf item records history. A garage purchase may optionally charge part of itself to a car per use, counted once (v0.24.4). |
| 10:20Z | Old parts that came with the car (e.g. halogen side markers replaced by Morimoto) are spares **without a cost**. |
| 10:25Z | Removed parts are handled **part by part**: thrown away (e.g. dust covers), kept (e.g. strut mounts) or sold. |
| 10:28Z | Identical pieces are shown as one line with a count. Taking one never asks which (v0.24.5). |
| 10:29Z, 10:32Z | Parts not bought for a specific car stay a **garage cost**. Fitting one piece moves **only that piece's share** to the car (and to the Work done). The rest stays with the garage until used. This applies to future cars that share parts. |

## 1. Workflows it must support (acceptance scenarios)

| # | Scenario | What the owner does | Expected |
|---|---|---|---|
| S1 | **AOS**: parts bought in 2026, job in spring 2027 | Adds the plan item; under *Parts needed* picks the AOS, the gaskets and the clips from the inventory | Plan shows "Awaiting parts" until everything is in stock, then "Ready" (or "No known blockers"). The Work done in 2027 fits them on its own date. Purchases keep their 2026 dates. |
| S2 | **Halogen fog lights**: removed, stored, later refitted | Work done › *Removed* › fog lights › fate *Keep as spare*; later another Work done › *Fitted* › the same lights | One inventory record per lamp, no purchase, history: fitted (factory) → removed (job A) → stored → fitted (job B). No duplicate part. |
| S3 | **Front struts**: dust covers thrown away, strut mounts kept | Work done › *Removed* › dust covers *Thrown away*, mounts *Keep as spare* | Dust covers: event on the build sheet record only, no inventory item. Mounts: inventory items In stock, no cost, history "removed from 997 on 1 Sep 2026". |
| S4 | **Trim clips**: 10 from one purchase, 1 used in the AOS job | Work done › *Fitted* › "Trim clip × 10" › 1 | One piece becomes Fitted and 9 stay in stock. The job shows that piece's share of the purchase. Car ledger purchase: the money was already on that car, and the job just shows the 1/10. Garage purchase: 1/10 moves to the car, 9/10 stays garage. |
| S5 | **Morimoto old markers** | Work done › *Removed* › side markers › *Keep as spare* | As S2. No hand entry needed any more. |
| S6 | **Two cars want the same part** | The same inventory item is picked in a Porsche plan and a Mustang plan | Both needs show "allocation conflict" and neither counts it, until the owner removes one link. |
| S7 | **Prerequisite work** | "Paint interior" waits for "Remove dashboard"; a project set to sequential | Readiness shows "Awaiting prerequisite". A cycle (A→B→A, A→B→C→A) is refused when saving. A Dropped or deleted prerequisite shows as "stale prerequisite", never blocking for ever. |

## 2. Data: optional additions

### 2.1 Parts needed on a work item (DB-2): `WishItem.needs[]`

As proposed in the implementation proposal §2.2 (approved direction, board doc 31):

```
needs: [ { k, name, partNo, qty, route, items: [itemId…], shelf, fit, note } ]
```

- **Availability is read live** from the linked `Item.state`, never stored on the need.
- **Groups:** picking from "Trim clip × 10" with qty 2 links 2 pieces. Pieces already linked to another active need are skipped.
- **One active need per item, across all cars.** The Store already listens to every car's `wish` collection, so the check runs over all cars (board doc 31 asked for this to be verified; a test proves it). A duplicate counts for neither need.
- **`fit`**: `ok` / `unsure` / `no` / not checked. `no` never counts as available. `unsure` and not checked count as physically in hand, but not as technically ready (doc 31).
- **No amounts** on needs. A quote for planned work stays in the budget.

### 2.2 Readiness, derived and never stored

The first rule that applies wins. All other reasons are listed under it.

1. **Deferred:** "when the chance comes", or a wishlist item with no due date.
2. **Blocked by investigation:** a `waitFor` note that is still Open.
3. **Awaiting prerequisite:** a `waitFor` work item that is not Done, or an earlier milestone in a `sequential` project.
4. **Awaiting parts:** a need not met (no item and the route is not workshop-supplied; item ordered or not available; `fit: no`; allocation conflict; broken link).
5. **Ready:** needs are recorded and every one is met with `fit: ok`.
6. **No known blockers:** needs are met, but at least one fit is unsure or not checked. *Or* no needs are recorded, but the owner marked the work "parts: none needed".
7. **Readiness not assessed:** no needs and no blockers recorded. This is the default; nothing is mandatory.

Stale cases are listed, not blocking: a `waitFor` prerequisite that is Dropped or deleted, and a need pointing at a missing item. They appear under *To review on this car*.

### 2.3 Blockers: `WishItem.waitFor[]` and `sequential`

As in the implementation proposal §2.3: `waitFor: [{kind: 'note'|'wish', id}]`, and `sequential: true` on a project (milestones wait for earlier ones by `ord`).

**Cycle detection:** saving walks the `waitFor` chain with a visited set and refuses a link that reaches the item itself. This covers direct (A↔B) and indirect (A→B→C→A) cycles. Sequential milestones are included in the walk.

### 2.4 Parts in Work done (R4): `Job.parts[]`

```
parts: [ { e: 'p1',                    // stable key in the job
           act: 'fitted' | 'removed',
           item: '<inventory id>',     // fitted: required; removed: the old piece if it has a record
           slot: '<build record id>',  // the position on the car
           fate: 'spare' | 'discarded' | 'sold' | 'kept',   // removed only
           note } ]
```

- **Fitted:** pick from the inventory (groups: "Trim clip × 10" › 2). Saving runs the existing `fitItem` with the **job's date**.
- **Removed:** pick the build sheet position. The fate decides what happens:
  - `spare` or `kept`: an inventory item is made from the position if it has none. It has **no purchase and no price** (board: "removed factory parts without inventing a purchase") and is In stock (`spare`) or Removed (`kept`).
  - `sold`: as spare, then state Sold.
  - `discarded`, uncatalogued factory part: **no inventory item.** The build record gets the removal event and its existing fate "Gone".
  - `discarded`, an existing inventory item: the item is **kept** with state `Scrapped`, so its purchase and fitting history stay (board doc 35, decision 2).
- Re-saving the job only applies what changed. Removing a line from the job appends a reversal (R5), never deletes history.
- **Piece cost (owner 10:29Z):** a fitted piece with a purchase and a unit cost adds a line share of that purchase to the job, through the R3 transaction (`alloc` + `allocRev` on the cost document). See §2.6 for garage purchases.

### 2.5 Part history (R5): `Item.history[]`

Append-only events: `{ id, act, date, car, slot, job, by: 'job'|'hand'|'import', corrects }`. Acts: `fitted`, `removed`, `stored`, `sold`, `scrapped`, `lost`, `reversed`, `corrected`.

Chronology (Gemini check 5):
- Events are ordered by date. A month or year date sorts at the start of its period. Same-day events keep their entry order.
- **The current `state`, `carId` and `slot` come from the latest dated event, never the latest entered one.** A back-dated event is added to the history only.
- When a partial date and an exact date fall in the same period, the order is shown as "order uncertain", and the state is not changed silently.
- Corrections and reversals are new events that point to the event they correct. Nothing is deleted or edited.
- Existing items get **no back-filled history**. Their first event is the next real one, and their creation date stays as it is.

The part page shows the history as a timeline: "Fitted to 997, front left strut, 1 Sep 2026 (Front strut replacement)".

### 2.6 Parts bought as a garage cost (owner 10:29Z / 10:32Z)

- **Make parts from a garage cost**, as from a car purchase today: `Item.costCar = '@garage'`, `cost = <gcost id>`, with the unit cost.
- **Fitting a garage piece in a Work done** links the job line to the garage cost (`costIds: ['@garage:<gcost id>']`) with a share equal to the piece's unit cost.
  - Car totals add job-line shares of garage costs at the garage cost's date, as v0.24.4 does for shelf charges.
  - Garage totals leave them out.
- **One conflict point for every charge of a garage cost:** shelf-use charges (v0.24.4) and job-line shares both write `alloc` + `allocRev` on the garage cost document, in the same transaction as the check (Σ charges ≤ cost + 0.01).
  - This tightens v0.24.4. Today a shelf charge checks the shelf items with a server query. The change adds the counter on the garage cost document.
  - Stored shelf charges stay where they are; there is no migration.
- **A piece of a car-ledger purchase fitted to another car:** the money stays on the car that bought it (owner: bought for one car → that car's ledger). The job shows the piece with "bought on <car>". No automatic transfer.

## 3. Integrity and protection

- `outgoingLinks('wish')` adds `item:<id>` (needs items), `shelf:<id>` (needs shelf) and `wish:` / `note:` (`waitFor`). `outgoingLinks('job')` adds `item:<id>` (parts) and garage costs. Strict offline rule as since v0.22.2: adding a link needs a connection.
- **Single-record item delete goes through the strict link check** (doc 31). An item named by a need, a job or a build record cannot be deleted silently. Today the manual delete on the part page is unprotected (a known v0.22.2 limitation), and this closes it.
- `brokenLinks` adds needs items and shelf, `waitFor` targets, job parts, and history job and slot ids.
- `keptFields` / `carryOver` keep `needs`, `waitFor`, `sequential`, `parts` and `history` on every editor save. Undo round-trip tests cover `wishToWork`, `moveDone` and `combine`/`uncombine` (doc 31).
- Privacy: needs and history have no amounts. Job-line shares of garage costs are private like all shares.

## 4. What the screens add (minimal entry)

- **Work item:** a *Parts needed* section (pick from inventory groups or the shelf, or type a name only); a readiness line under the title; *Waits for…*.
- **Work done editor:** *Fitted* (inventory groups with a count) and *Removed* (build positions with fate chips: Keep as spare / Kept for this car / Sold / Thrown away). A job with neither still saves.
- **Part page:** *History* timeline. The grouped page (v0.24.5) shows the history per piece.
- **Garage costs:** *Make parts* on a one-off garage cost.
- **Work done:** lists the shelf uses that point at it (read-only, from v0.24.4).

## 5. Verification

- **Unit tests:** readiness precedence (all seven labels), fit vs availability, allocation conflict across cars, cycle detection direct and indirect, stale prerequisite, chronology (same day, month vs day, back-dated insert, correction, reversal), piece share rounding (Σ ≤ cost + 0.01 over 1,000 random fits).
- **Store tests (fake Firestore):** scenarios S1–S7; undo round-trips; item delete refused while linked.
- **Emulator (two devices):**
  - Two devices fit the **same piece** at once: exactly one succeeds.
  - Two devices charge the **same garage cost** (shelf use and job share) at once: the total never exceeds the cost.
- **Owner UAT (V-29):** S1–S5 on real cars.

## 6. Not in Stage 3

Questions with attempts, follow-ups and question costs (4a); subjects, photo context, merge and split (4b). Exact quantities for shelf consumables stay free text.

## 7. Decisions requested

1. **Authorise Stage 3** as described (§2–§5).
2. **Thrown-away parts:** history on the build record only, with no inventory item (recommended).
3. **Garage-cost charges:** one conflict point (`alloc` + `allocRev` on the garage cost) for shelf charges and job shares (recommended; it tightens v0.24.4 without migrating data).
4. **A piece of one car's purchase fitted to another car:** money stays with the buying car, shown as "bought on <car>" (recommended), *or* offer a manual "move this share to the other car".

## 8. Board response (doc 35) and how each criterion is met

The board recommends approving all four §7 decisions. Decision 2 has one distinction, now in §2.4: an existing inventory item that is thrown away becomes `Scrapped` and is kept. Production authorisation stays with the owner. Each safeguard below becomes an acceptance test.

| Board criterion | How Stage 3 meets it | Test |
|---|---|---|
| **Refitting is not a new acquisition** | A piece carries its financial allocation once: `Item.alloc = <job id>`, set when it is first fitted from a purchase in a Work done (that job gets the piece's share). A later removal, storage or refit adds technical events only, with no share. Editing or undoing the first job releases its share. Refitting in another job never takes one. Labour or new material in the refit job is linked as usual. | Fog lights: fit (share), remove, refit: Σ shares unchanged; undo of the refit job leaves the first share; undo of the first job releases it. |
| **Existing v0.24.4 shelf charges count in the headroom** | The garage-cost transaction always reads every shelf item on that garage cost (server query, as v0.24.4 does) **and** every job in the cost's `alloc` list. The first write of `alloc` on a garage cost includes the shelf items that already charge it. Combined garage + car totals are unchanged by the change. | Shelf charge made before the upgrade + a job share after: refused beyond the cost; garage + car totals equal before and after. |
| **Cumulative rounding** | Unit shares are stored to the cent. The **last** piece of a purchase takes the remainder (cost − Σ other pieces), so the pieces always add up to exactly the cost. The check is always on the total (Σ ≤ cost + 0.01), never per piece. Multi-currency summaries convert each share once, at its cost's date. | 1,000 random fits, refits and edits across jobs on one cost: total never above cost + 0.01; 3 currencies. |
| **Baseline for unmigrated items** | Items without `history` keep their current `state`, `carId` and `slot` as a baseline event dated at the item's `createdAt`. Nothing is back-filled. | Existing item opens with its state unchanged; the first new event appends. |
| **Retrospective first events** | An event dated before the baseline (or before the latest dated event) is added to history only; the current state comes from the latest dated event, and the baseline counts as dated at `createdAt`. | Back-dated "fitted 2024" on an item created in 2026 as In stock: history shows it, state stays In stock. |
| **Chronology uncertainty** | As §2.5: partial dates sort at the start of their period. Between periods the order is deterministic (date, then entry order). Within one period with mixed precision the order is flagged "order uncertain" and the state is not changed silently. | Month vs day in the same month; year vs month; different periods. |
| **Job edits and reversals** | Each fitted/removed entry has a stable key `e`. Changing its piece, slot or count appends a reversal for the old (e, piece, slot) and a new event, both naming the job and `e`. Nothing is deleted. A piece is never left with two open fits. | Edit slot, edit count 2→1, remove line, undo: the history replays to the same state as never-edited. |
| **Broken references never satisfy a need** | §2.2 rule 4 governs: a missing or deleted item is an **unsatisfied need** ("Awaiting parts: link broken"), never Ready. It is also listed under *To review on this car*. Stale `waitFor` prerequisites are listed there too and do not block. | Delete an allocated item (after the strict check is bypassed by a server-side delete): need = awaiting parts, not Ready. |
| **Live cross-car conflicts** | The Store already listens to every car's `wish` collection. Readiness and conflicts are derived on read from all cars' wishes (memoised by snapshot identity, as the Stage 1 dashboard is), so a change on one car updates the other car's view without a refresh. | Widget test: Mustang page open; a Porsche need links the same item; the Mustang need shows "allocation conflict" on the next frame. |
| **Grouped parts, optional detail, no duplicate entry** | Groups from v0.24.5 are used in every picker. Fitted/removed parts stay optional, and a Work done still saves with a title and a date. History and shares follow from recording the work, with nothing to back-fill. | Work done with title + date only saves; picking "Trim clip × 10" › 2 links two pieces. |
