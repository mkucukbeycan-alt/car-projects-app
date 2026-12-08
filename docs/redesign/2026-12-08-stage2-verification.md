# Stage 2 (v0.24.0): need levels, timing, privacy filter, expenses in Work done

Owner go: 2026-12-08 09:13Z ("Start Stage 2 now", after the V-27 phone check passed). Scope follows the reconciled roadmap (assessment, board doc 33): DB-1, DB-3, the privacy filter and **R3**. The `allocRev` counter on cost documents was approved by the owner at 09:11Z.

## What changed

| Item | Change | Stored fields (all optional) |
|---|---|---|
| DB-1 | Planned work has three levels: **Must do / Better to do / Wishlist**. They are shown in the editor, as Wishlist chips and sections, as a dashboard block "Better to do", and in the outstanding text. Records without the field read from `must`. Every save writes `must` in step, so counts and project rules are unchanged. Combining keeps the stronger level. | `WishItem.need` |
| DB-3 | **When**: a kind (next workshop visit / a season / when the chance comes / by a date), words, and a due date (day, month or year). A month or year is due at the **end** of its period. "When the chance comes" is never overdue. Overdue planned work appears under Needs attention. A package can be marked as a workshop visit. | `when`, `whenKind`, `due`, `visit` |
| Privacy | `lib/privacy.dart` is the one definition of private money. **Search:** costs, budget and garage running costs are hidden unless the lock switch is on (off again each time Search opens) or the Costs type is picked. **Knowledge export:** finances are excluded by default, "Include private finances" is a switch, and the README states the mode. | — |
| R3 | **Work done editor**, per line: ⋮ › **Link expenses…** opens a picker over the car's ledger (newest first, searchable, showing what is still free). Tap a linked cost to take only a **share**. A line linked to the ledger has no amount of its own, so nothing is typed twice. ⋮ › **Record as a cost** puts a real expense into the ledger through the normal cost save and links it. A **Total** line shows the job total, derived at each cost's own date and currency. **Cost editor:** "Used in Work done" with each share and what is left. "Purchases not linked" counts purchases used by a Work done record as sorted. | `JobLine.shares`; on the cost: `alloc` (job ids) and `allocRev` (counter) |

**R3 safety** (Gemini doc 34):
- A save that adds, removes or changes a cost share runs as one transaction.
- That transaction reads each changed cost from the server. This makes the cost document the conflict point.
- It also reads every other job that uses the cost: the cost's `alloc` list, plus the jobs this device knows.
- It refuses when the shares would exceed the cost. The one-cent tolerance applies to the total only.
- It writes only `alloc` and `allocRev` on the cost. Amount, currency and date are never written.
- It needs a connection (strict offline rule).

Deferred to Stage 3, as planned: `waitFor`, readiness labels and sequential projects, together with DB-2 parts readiness. Pins remain deferred.

## Evidence (Dev)

- `flutter analyze`: clean. **360 tests pass**. New file: `test/stage2_test.dart` (19 tests):
  - need read rules, and carry-over of every new field;
  - stronger need on combine;
  - due at the end of the period; year-only and opportunistic dates;
  - overdue work in Needs attention;
  - privacy stripping; export default; search default;
  - shares and whole-cost links;
  - 1,000 random allocations: the total never exceeds cost + 0.01;
  - job total with a share at the cost's date;
  - over-allocation report;
  - purchases used by a job count as sorted;
  - **the struts scenario** on a database: three currencies and dates, an alignment line, a labour line;
  - cost fields untouched;
  - two jobs sharing one cost, a third refused with nothing written;
  - a job this device had not seen yet still counts through `alloc`;
  - unlinking releases the cost.
- **Emulator: 24 of 24 scenarios pass.** New scenario **ALLOC**: two devices create two new Work done records at the same moment, each taking 60 of the same 100 EUR cost. Exactly one passes, the other is refused with "40.00 left", one job is written, the amount is untouched and `allocRev` = 1. Run: `verification/stage2/emulator-run.jsonl`.
- Screenshots (illustrative data) in project files `designs/stage2/`:
  - 80: Home with Better to do;
  - 81: the struts job with linked expenses and a share;
  - 82: need and timing in the editor;
  - 83: the Wishlist levels;
  - 84: Search with finances hidden.

## Owner UAT (V-28)

1. **Need levels:** open a planned job, set Better to do, save. Check it under Better to do on Home and in the Wishlist. Old items show as before.
2. **When:** give one item a month (e.g. April 2027) and one "When the chance comes". Nothing is overdue. An item due last month shows under Needs attention.
3. **Struts:**
   - Open the 1 Sep 2026 front strut Work done, or make it.
   - ⋮ › Link expenses on each line and pick the purchases.
   - Check the total, then open one purchase: it shows "Used in Work done".
4. **Share:** link the same purchase to a second job and take part of it. A share larger than what is left is refused.
5. **Record as a cost:** a line with an amount and no ledger record › ⋮ › Record as a cost. It appears in Costs once.
6. **Privacy:**
   - Search "Bilstein": no costs appear until you tap the lock.
   - Knowledge export: the switch is off by default, and the README says so.

## v0.24.1 (owner UAT V-28, 2026-12-08)

Mehmet found a confusing combination: an item set to "When the chance comes" could still be given a due date, even though such an item never becomes overdue. Now choosing **When the chance comes** hides and clears the due date. An old date already stored on such an item is not shown and never counts. The other kinds keep their dates, and a past date still lands under Needs attention, as designed. Dev: analyze clean; stage 1 and stage 2 tests pass (one new test).

## v0.24.2 (owner UAT V-28, 2026-12-08)

Two findings from the owner's V-28 check:

1. **A cost used in full could not be shared from a new Work done.** In
   *Link expenses*, a cost used in full by other Work done was greyed out,
   so the only way to share it was to open the first record and lower its
   share. Now such a cost says "tap to take part": pick which record to take
   from and how much (or *Take all*). Nothing changes until the new record
   is saved; then, in one transaction, the other record's share is lowered
   (later lines give up their part first; at 0 the cost is unlinked from it,
   its line text stays), the new record is written, and the cost's `alloc`
   list and `allocRev` are updated. The ledger cost itself is unchanged. If
   the other record no longer has that much (another device changed it),
   the save is refused and nothing is written. The notebook logs
   "Part of “…” moved from A to B" without amounts.
   Code: `withShare` in lib/allocation.dart, `takeFrom` in
   `Store.saveJobAllocated`, `_takeShare` in lib/screens/jobs.dart.
2. **Search showed costs with the lock closed when the Costs type was
   picked.** The lock now governs every private group, even with the Costs
   type picked. When results are hidden, a line says how many and tapping
   it opens the lock.

Tests: 4 new in test/stage2_test.dart (helper, take part, take all, refused
when the other record has less); search tests updated. Full suite 364 pass.

## v0.24.3 (owner request, 2026-12-08, card "Yes, build it now")

**Garage costs for shelf purchases.** A cost could only be added inside a
car, so a tool or consumable bought for the garage had no place to be
counted against the shelf.

- Add › *Garage cost (shelf items, tools, rent…)* (same garage running-cost
  ledger, `users/{uid}/gcosts`, private like other costs). A new one-off
  garage cost has *Put it on the shelf*: after saving, the shelf editor
  opens with the item linked to that cost.
- A shelf item has a *Purchase* section: the linked purchase (a car's
  ledger cost or a garage cost), *Unlink*, *Record the purchase* (new
  garage cost, linked on return) or *Link a garage cost* (one-off garage
  costs; ones already on the shelf are marked).
- The link reuses the shelf item's existing fields: `costCar = '@garage'`,
  `cost = <garage cost id>`. No new collection, no change to amounts or
  totals; the cost is counted once, in the garage costs.
- A garage cost that is a shelf item's purchase cannot be deleted or made
  monthly until it is unlinked. Data checks lists a shelf item whose garage
  cost is gone. Garage costs are not Excel-owned, so no link guard applies.

Tests: test/garage_shelf_cost_test.dart (3). Full suite 368 pass.

## v0.24.4 (owner card "Yes, with optional charge", 2026-12-08)

**Shelf items in use.** The money is decided at purchase: a car's ledger
(e.g. Febi 06161 hydraulic oil = Porsche maintenance, put on the shelf from
the cost editor) or the garage costs (e.g. Gyeon plastic care, used on any
car). Using an item records history; only a garage purchase may optionally
be charged to a car per use (bulk oil for both cars).

- **Move between parts and the shelf.** Part page › *Move to the shelf*
  (e.g. a polishing sponge made a part by mistake) and shelf item › *Move to
  parts*: same id, purchase link kept, cost `inv` set to `shelf` / cleared,
  one batch, logged on the purchase's car. Refused for a fitted part or one
  a build record / photo points at, and for a shelf item bought as a garage
  cost or with uses.
- **Uses.** Shelf item › *Used on cars* › *Used on a car…*: car, day,
  optional Work done of that car, free note ("half a bottle"). Stored on the
  shelf item (`uses[]`), written in a transaction. The old free-text "Used
  on" is kept and shown only where it has text. Logged on the car without
  amounts.
- **Used up.** A date (`usedUp`); hidden from the shelf list behind *Show
  used up*, never deleted; *Back on the shelf* clears it.
- **Optional charge to the car** (garage purchases only, one-off costs):
  amount in the garage cost's currency + Maintenance / Restoration. Blank =
  stays a garage cost. Checked in the transaction against the garage cost
  and every shelf item on it (server read): charges never exceed the cost.
  The car's totals add each charge at the garage cost's own date (car
  settings, like a ledger cost) and list them under *Charged from the
  garage shelf*; the garage totals leave the charged part out. The garage
  cost record itself is unchanged; its amount can't be lowered below what is
  charged, and the purchase can't be unlinked while charges exist.
- Privacy: the charge is stripped from shelf uses in the knowledge export
  (private finances off). Data checks lists a use on a car that no longer
  exists.

Not in this release: a Work done does not yet list the shelf uses that
point at it (Stage 3/4a).

Tests: test/shelf_use_test.dart (9); full suite 377 pass.

## v0.24.5 (owner card "Yes, build it now", 2026-12-08)

**Identical parts as one line.** Ten clips made from one purchase showed as
ten lines. Now identical pieces (same purchase, name, part number and
brand; name compared without case and spaces at the ends) show as one line
"Trim clip × 10" in each state section of Garage › Parts. Its page shows the
counts ("9 in stock · 1 fitted") and the pieces by state, with *Fit 1 to a
car position…* (prefers a piece already meant for that car) and *Change 1…*
(Scrapped / For sale / Sold / Lost); you never pick "clip #1". The build
sheet's *Fit a part I have…* list groups the same way. Each piece stays its
own record with its own history: display only, no database change, no money
moved (charging one piece's share to a Work done is Stage 3).

Tests: test/item_groups_test.dart (2); full suite 379 pass.
