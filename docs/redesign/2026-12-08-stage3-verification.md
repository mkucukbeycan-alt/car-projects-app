# Stage 3 (v0.25.0): parts readiness, parts in Work done, part history

Owner go: 2026-12-08 11:13Z ("Yes, build Stage 3"), with the board's safeguards (doc 35, proposal §8). Scope: proposal `2026-12-08-stage3-proposal.md` — DB-2 with readiness, `waitFor` and sequential projects, R4 parts in Work done, R5 part history, and parts bought as a garage cost.

## What changed

| Item | Change | Stored fields (all optional) |
|---|---|---|
| DB-2 | **Planned work** editor: *Parts needed* (a part group from the inventory with a count, a shelf item, or just a name), each with how it comes (buy locally / order from abroad / workshop supplies it / when one turns up) and whether it fits (fits / not sure / does not fit / not checked). *No parts needed* switch. | `WishItem.needs[] {k, name, partNo, qty, route, items, shelf, fit, note}`, `partsNone` |
| Readiness | Seven labels, derived on read and never stored (`lib/readiness.dart`): Deferred, Blocked by investigation, Awaiting prerequisite, Awaiting parts, Ready, No known blockers, Readiness not assessed. Shown in the editor (with every reason) and as one line under each item in To do (nothing for an item with nothing recorded). | — |
| Prerequisites | *Waits for…* an open notebook entry (investigation) or another work item. A link that would close a loop (A↔B, A→B→C→A, or through milestone order) is refused. *Milestones in order* on a restoration project. Dropped, merged or deleted prerequisites are **stale**: listed, never blocking. | `waitFor[] {kind, id}`, `sequential` |
| R4 | **Work done** editor: *Parts fitted and taken off*. **Fitted** picks a part group (identical pieces as one line), how many, and the position. **Taken off** picks the position and what happens to it: Keep as spare / Kept for this car / Sold / Thrown away. Both are optional; a Work done with a title and date still saves. Shelf uses recorded on the Work done are listed, read only. | `Job.parts[] {e, act, item, slot, fate, note, was}`; `JobLine.part` |
| R5 | **Part page**: *History*, every event in date order; undone events struck through. Fitting, taking off or changing the state by hand adds an event too. | `Item.history[]`, `Item.alloc` |
| Garage parts | **Garage cost** editor: *Make parts from this purchase* on a one-off garage cost (not one already on the shelf). A fitted piece moves only its share onto the car; the rest stays a garage cost. Car totals add the share at the garage cost's date; garage totals leave it out. | `Item.costCar '@garage'`; job line cost id `@garage:<id>`; on the garage cost: `alloc`, `allocRev` |
| Protection | Single part delete goes through the strict link check. Deleting a Work done reverses its part events in one transaction instead of deleting them. Data checks list broken needs, waits-for and job-part links. *To review on this car* gains "Planned work with a prerequisite or part no longer there". | — |

### How the money works

- **A piece carries its purchase share once.** The first Work done that fits it from a purchase gets a line with the piece's share and becomes `Item.alloc`. Taking it off, storing it and refitting it later are technical events only; the refit job gets no share. Undoing the refit job leaves the first share. Undoing the first job releases it.
- **Bought for one car, fitted to another:** the money stays with the car that bought it. The Work done shows "Bought on 997: the money stays there".
- **Garage purchase:** the share moves to the car. Shelf charges (v0.24.4) and Work done shares are checked together against the one garage cost, in the same transaction, with the garage cost document as the conflict point. Shelf charges made before v0.25.0 are counted (read from the server); nothing is migrated.
- **Rounding:** shares are stored to the cent, and the last piece of a purchase takes the remainder, so the pieces add up exactly to the cost. The check is on the total (≤ cost + 0.01).
- **Taken-off parts** with no inventory record get one, with **no purchase and no price**: In stock (spare), Removed (kept for this car) or Sold. **Thrown away** makes no record; the build sheet position goes Off the car › Gone. An **existing** record thrown away is kept as **Scrapped** (board doc 35, decision 2).

### History rules (Gemini check 5)

- Events are appended, never edited or deleted. A change to an entry (another piece, position, fate or job date) appends a reversal and a new event.
- The current state, car and position come from the **latest dated** event, not the latest entered one. A back-dated event is added to the history only.
- An item recorded before v0.25.0 keeps its state as a baseline dated at its creation day. Nothing is back-filled.
- A month or year date sorts at the start of its period. Within one period with mixed precision (May 2026 vs 14 May 2026), the order is "uncertain": the state is not changed, and the part page says so.
- Fitting a part that is fitted elsewhere now is refused ("record taking it off first"), unless the fit is dated before its latest event.

## Board criteria (doc 35) → tests

| Criterion | Test (`test/stage3_test.dart`) |
|---|---|
| Refitting is not a new acquisition | *S3 fog lights: fit (share), remove, refit: shares once* (refit job has no share; undo of refit keeps the first share; undo of the first releases it) |
| v0.24.4 shelf charges count in the headroom | *garage cost: shelf charges and job shares share one limit* (shelf charge without `alloc` blocks a job share; then the job blocks a further charge) |
| Cumulative rounding | *last piece takes the remainder*; *1,000 random fits, refits and edits never pass cost + 0.01* (3 amounts) |
| Baseline for unmigrated items | *baseline: an item without history keeps its state* |
| Retrospective first events | *a back-dated first event is history only*; *S6 … back-dated before its latest event: history only* |
| Chronology uncertainty | *latest DATED event wins*; *same day keeps entry order*; *month vs day …: order uncertain, no change*; *year vs month …* |
| Job edits and reversals | *job edits: slot change = reversal + new event; replay* (2 → 1 pieces, position change, delete replays to never-edited) |
| Broken references never satisfy a need | *broken link is never Ready, and listed as stale* |
| Live cross-car conflicts | widget test *live cross-car conflict shows on the next frame* (Mustang line shows Ready, then "allocation conflict" after a Porsche need links the same piece) |
| Grouped parts, optional detail | *a Work done with title and date only still saves*; editor widget test |

Scenarios: S2 struts (*removed parts by fate; thrown away = no item*, incl. re-saving without a second record and restoring the position), S3 fog lights, S4 clips (*1 of 10 garage clips moves 1 to the car*), S6 cross-car, S7 prerequisites (*precedence*, *sequential project*, *cycles*). S1 (AOS, multi-year) and S5 (Morimoto follow-up) use the same mechanics (prerequisites, parts taken off as spare with no cost) and are in the owner checklist below.

## Evidence (Dev)

- `flutter analyze`: clean. **417 tests pass** (379 before). New file `test/stage3_test.dart` (38 tests, including 4 widget tests).
- **Emulator: 26 of 26 scenarios pass.** Run: `verification/stage3/emulator-run.jsonl`. Two new ones:
  - **PIECE**: two devices fit the same piece in two new Work done records at the same moment. Exactly one passes; the other is told the part is fitted in another position; one fitted event is written.
  - **GCOST**: with 7 of a 10 USD garage cost already charged to the shelf, device A fits a 2 USD piece while device B charges 2 more. Exactly one passes; the total stays 9 ≤ 10.
- No screenshots this time.

## Owner UAT (V-29)

Use a test car or undo afterwards. Nothing here changes amounts in the ledger.

1. **Struts (S2):** make or open a Work done for the front struts.
   - *Taken off* › front left strut mount › Keep as spare.
   - *Taken off* › dust cover › Thrown away.
   - *Fitted* › the new strut from its purchase.
   - Save. The mount is in Parts with no price. The dust cover position shows Off the car › Gone. The new strut's share is a line on the job.
2. **Fog lights (S3):** take a fog light off as a spare in one Work done, refit it in another. The second job has no new share. Its part page shows all events.
3. **Clips (S4):**
   - Garage costs › the clip purchase › *Make parts from this purchase* (10).
   - Fit 1 in a Work done.
   - The car's Costs summary shows the 1-clip share. The garage cost shows "9 still a garage cost".
4. **AOS (S1):** on the AOS work item, add a part needed from Parts and one by name only.
   - Add *Waits for* an open investigation.
   - The readiness line reads "Blocked by investigation". Close the investigation and it moves on.
5. **Morimoto (S5):** take the old side markers off as Keep as spare. They appear in Parts with no cost.
6. **Cross-car (S6):** link the same part as needed on the Mustang and the Porsche. Both show "allocation conflict".
7. **Prerequisites (S7):** make A wait for B, then try making B wait for A. It is refused.
8. **Delete a part** that a work item needs. It is refused with the reason.

## Not in Stage 3

Stage 4a (R1 Job `for[]`, R2 `followUp`, R6 Note `costs[]`) and 4b (DB-4 subjects, R7 photo context, R8 merge/split) are not started. Pins stay deferred.

## v0.25.1 (V-29 finding 1, 12:00Z)

*Taken off* only offered build sheet positions, and the 997's front strut mounts and dust covers are not on its build sheet. Now *Taken off* first asks: a position on the build sheet, or **not on the build sheet: type its name**. A typed part follows the same fates. Keep as spare, Kept for this car and Sold make an inventory record with that name and no price. Thrown away makes no record; the Work done keeps the name. Test: *a part not on the build sheet, taken off by name*.

## v0.25.2 (owner 12:04Z): search first, add at the end

*Fitted* and *Taken off* each open **one searchable list**: inventory groups for Fitted, build sheet positions for Taken off. Its last line is **Add “<what you typed>”**, so a part is added only after searching shows it is not there. That replaces the separate "not on the build sheet" question of v0.25.1. A part added under Fitted becomes an inventory record with no purchase and no price, made when the Work done is saved and fitted by it. Test: *a new part fitted by name: one record, no price*.

**Also in v0.25.2 (V-29 fog/Morimoto test, 12:21Z):**
- **Two names for one thing.** A build sheet position keeps its own name ("LED Side markers (smoked)") while the inventory part fitted in it has the purchase name ("Morimoto XB LED Side Markers"). The Taken off list now shows "holds: Morimoto XB LED Side Markers" under the position, and you can search by either name. The Work done line reads "Taken off: LED Side markers (smoked) (Morimoto XB LED Side Markers)". Old parts that have no record of their own are added from the search's last line.
- **Purchase already counted on another Work done** (here, the whole $80.45 was linked by hand to an earlier record): fitting a piece now saves and adds **no second share**, so the money is counted once. Before, the save was refused. The editor says "Its purchase is already counted on “…”: no second share". Garage costs stay strictly checked. Test: *S5 purchase already linked whole by hand: no second share*.

## v0.25.3 (UAT V-29 follow-up + quiet updates)

- **Taken off lists parts, not positions.** The picker shows every recorded part fitted on the car by its own name, with its build position underneath. Positions with no recorded part come after it, then the "Add “…” (not recorded yet)" line. Parts fitted on the same Work done are never offered. Before this change, picking "Left front strut" took off the new Porsche Strut Mount Kit, and earlier it took off the Morimoto markers in the same way. Test: `Taken off lists parts by name, position underneath`.
- **Updates.** The APK is installed through Android's PackageInstaller session (MainActivity channel `app.carprojects/installer`, `UPDATE_PACKAGES_WITHOUT_USER_ACTION`).
  - On Android 12+, the first update made this way asks once; later updates install without Android's prompt. Play Protect may still show its own prompt.
  - A finished download is kept (`.part`, then renamed), so a missed install never downloads again. APKs of this build or older are removed on start. Opening the file the old way is the fallback.
  - Owner check: update to the release after 0.25.3 and confirm that no second download and no Android install prompt appear.

## v0.25.4 (UAT V-29: buying parts with no car)

- Mehmet could not find where to record a purchase of parts that isn't for a car: the garage form only offered Tools and Consumables, which are shelf items.
- The garage purchase form now has the kind **Parts** and a **Make parts from it** switch. Picking Parts turns the switch on; it and "Put it on the shelf" exclude each other. Save opens "Make parts from this purchase" right away.
- The Add menu reads "Purchase or cost for a car", "Purchase or cost for the garage, no car (parts, shelf, tools, rent…)" and "Spare part, no purchase".
- No new fields. 'Parts' is a new value in the existing garage cost kind list.

## v0.25.5 (owner preference: one cost entry)

- The Add menu has one **Cost or purchase** line, at the top. A second sheet then asks **Where does it belong?**: each car (the car you are in comes first) or **The garage (no car)**. It then opens the car's cost form or the garage form, both unchanged.
- This replaces the separate "for a car" and "for the garage" lines. Display only.

## v0.25.6 (selling a car with spare parts)

- Owner scenario: the Mustang is sold with the V6 fitted, and the V8 stays in the garage. Owner decision (card, 2026-12-08): ask per part at sale.
- Step 1 (this release): when a car's status changes to **Sold**, the car editor lists its spare parts (not fitted, not Sold) with ticks.
  - Ticked parts move to the workshop with a dated history event (`Store.moveSparesToWorkshop`).
  - Their purchase stays on the car's ledger.
  - Cancel saves nothing.
- Step 2 (money moving to the garage per part at sale) is proposed and waits for the owner's go.

## v0.25.7 (selling a car: per-part choice, cost can move to the garage)

Owner: asked per part at sale, with three choices. Examples: the Mustang's V8 kept for a later build; a second set of tyres given to the new owner.

- **Goes with the car:** the part's state becomes Sold and it keeps the car. Its cost stays in the car's history.
- **Stays, cost stays with this car:** the part moves to the workshop. Its purchase stays with the car (v0.25.6 behaviour).
- **Stays, cost moves to garage:** offered only for parts with a known share of this car's purchase. Parts that came with the car have no cost to move.
  - A garage cost of kind Parts is created. It holds the part's share, dated and in the currency of the purchase, and is marked `from {car, cost, item, date}`.
  - The part's `costCar`/`cost` then point to that garage cost, and `xfer {car, cost, date}` records where it came from.
  - The car's purchase stays in its ledger as paid. The car's totals add a negative line "Moved to the garage: …" of the same date, type and project (`movedOutOf`), so its spending drops by exactly that share; interest stops at the sale date as before.
  - A later car that fits the part takes the share from the garage, as with any garage-cost part.
  - The original purchase stays linked: it is not listed as unlinked, and it can't be deleted while the part exists (`outgoingLinks` item `xfer`).
- **Fix found on the way:** the garage cost editor rewrote the whole document. That dropped `alloc`/`allocRev` (the Stage 3 conflict point) and would have dropped `from`. It now merges, and emptied fields are still removed (`Store.saveGarageCost`).
- Test: `car sold: per part, with the car / stays / cost moves`. 424 tests pass.

## v0.25.8 (UAT V-29: taking off a part fitted later)

- **Finding.** On the strut Work done, Mehmet took off "Porsche Strut Mount Kit #1", one of the new kits, which was fitted in another record. After saving, the part still showed as Fitted.
- **Why.** The removal is dated on the Work done's day, which is earlier than the kit's fitted event. A back-dated event goes into history only and never changes the current state (board doc 35). So the save changed nothing visible.
- **Change.** The Taken off list now shows when each part was fitted ("fitted 08.12.2026").
  - A part fitted after the Work done's day is refused, with the reason.
  - A part fitted on the same day asks for confirmation; it may be the new part.
  - Both messages point to Add “…” for an old part that has no record.
- Helper `fittedOn` in lib/part_history.dart. 425 tests pass.
- **Also in v0.25.8 (owner, 13:31Z):** taking off one part no longer takes its whole build position off the car while another part there is still fitted. The strut position holds the mount kit, bump stop, damper and nut set. The position goes "Off the car" only when its last fitted part comes off. Other parts at the position are read inside the transaction. Test: `one of several parts off a position: position stays on`.

## v0.26.0 (owner direction 13:40Z: parts first, locations from a fixed list)

Owner: "Parts are what matters." Locations must be universal and optional, useful for search, and must never add workload; typed per-car positions risk typo duplicates. Authorised "Build it now" (card, 13:41Z).

- **Work done › Fitted:** search, pick a part. No build position is asked.
  - A part with no location gets one optional sheet, "Where is …?". It lists the 6 systems, their subcomponents and a side (Front left … Right), all taps.
  - It starts from a guess on the name (e.g. strut → Chassis › Suspension).
  - "Skip" / "No location" are always there.
- **Work done › Taken off:** lists only the parts recorded on the car, by name, with location and fitted date. The last line is Add “…” for an old part with no record, which also gets the optional location.
  - Positions are no longer offered.
  - A picked part's old position is still kept in step behind the scenes, so older build sheets stay right.
- **Part page:** "Fit to a car…" asks car + optional location, no position. A Location row edits it.
- **Parts list:** shows the location, and search finds parts by location words ("suspension").
- **Data:** an optional `loc {sys, sub, side}` on inventory items and Work done part entries (`lib/location.dart`, values only from `lib/systems.dart` + `sides`). Nothing is deleted; build sheets and Factory vs Now are untouched.
- **Evidence:** `test/parts_first_test.dart` drives the real Work done editor through the strut job (fit the kit with a location, take off "Old strut mount" by name as a spare, save) and checks the stored part states and locations. Screenshots of each step: `/mnt/project-files/designs/parts-first/1..5` (test renders; section headings use the app font, which the test does not load). 427 tests pass.
- **Next (not in this release):** the build sheet as a view of fitted parts grouped by location.

## v0.27.0: the agreed skeleton (owner 2026-12-08, evening)

After the brainstorm (summary and skeleton docs on paper), Mehmet agreed the
skeleton and said "Yes build" (17:15Z). Only what the everyday screens show
and ask changes. **No record, field or total changes; nothing is deleted.**

- Settings > **Show everything** (stored in garageSettings/main `showAll`, off
  by default). On: every tool as in v0.26.0. Data checks shows only then.
- Add menu: Cost or purchase, Photos, Part or spare, Shelf item, Work done,
  Wishlist item, Budget line, Note or conclusion, Car.
- Car sections: Home, Wishlist, Work done, Maintenance, Parts & spares (On the
  car / Spares / Shelf), Photos, Documents, Knowledge (the notebook), Costs &
  budget. Investigations, Factory vs now and the build sheet wait behind the
  switch; old links to them land on Knowledge / Wishlist / Work done.
- Cost: project tag and budget line under "More (optional, for later)".
- Work done: no Parts fitted / taken off (kept for records that have them).
- Wishlist item: what, Must / Better / Wishlist, why, note, status.
- Budget line: Agreed price and project tag only when set; "Cancelled" reads
  "Not counted (×0)".
- Photo sheet: no purpose / component / system at capture.
- Part or spare: new optional field `unsure` ("Not sure, check"), stored only
  when true; shown on the part's line.
- Home: no review or investigation blocks.

Tests: test/skeleton_test.dart (6), older UI tests run with Show everything
on; 433 pass. Screenshots: /mnt/project-files/designs/skeleton/.
