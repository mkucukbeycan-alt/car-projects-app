# MK's Garage: record relationships review and source reconciliation

- Author: Claude (lead developer), 2026-12-07, against v0.9.8 (PR 29).
- For: Mehmet (decisions), with independent review by ChatGPT and Gemini.
- **Status: assessment and proposal only.** No record is re-imported, overwritten, deleted or reclassified. No structural change is made until Mehmet approves it.

## 0. The lesson this review is built on

> "The application needs stronger relationships between existing records, rather than more independent modules." (Mehmet, UAT, 2026-12-07)

Every UAT finding from today comes down to the same problem: **records that describe the same real thing are not linked.**

- A purchase is not linked to the physical part.
- A part on the workshop shelf is not the same record as that part on the car.
- A photo cannot say what it proves about each part separately.
- A maintenance plan item does not know its service events.
- A factory spec line does not point at its evidence or at the build sheet.

The proposals below therefore **add links between existing record types**. They add no new modules. Section 9 collects every proposed field.

### Requirements and findings covered

| ID | Source | Subject |
|---|---|---|
| UAT-1 | Mehmet 08:27Z | Several physical parts from one purchase (Mega fuse 175 A ×2) |
| UAT-2 | Mehmet 08:30Z | Ledger ↔ inventory reconciliation; one physical inventory |
| UAT-3 | Mehmet 08:31Z | Global search misses costs, maintenance and documents |
| UAT-4 | Mehmet 09:01Z | Photo purpose per component; capture date vs upload date |
| UAT-5 | Mehmet 09:21Z | Historical and partial dates; factory spec evidence; Factory vs now ↔ build sheet |
| UAT-6 | Mehmet 09:31Z | Maintenance lifecycle and record classification |
| UAT-7 | Mehmet 09:35Z | Source-to-application reconciliation (section 8) |
| UAT-T1 | Mehmet 11:34Z | Thumbnails: **fixed in PR 29** (display only) |
| DEF-04 | Gemini | Progress vs budget vs documentation |
| RSK-01 | Gemini | Excel re-import must not destroy app information |
| ARC-01/02 | ChatGPT | Build-sheet import status; part replacement (see the audit register) |

---

## 1. What exists today (verified in code)

| Real thing | Where it lives | Fields that matter | Links it has | Links it lacks |
|---|---|---|---|---|
| Purchase / expense | `garage/{car}/costs` (Cost) | item, tutar, pb, tarih (strict date), type, project, `budget`, src, no | → budget line | → physical part; "non-inventory" flag |
| Planned spend | `garage/{car}/budget` (Budget) | item, tutar, agreed deal, steps | ← costs, ← wishlist | completion of the work |
| Component on a car | `garage/{car}/build` (BuildItem) | unit, name, number, maker, tags, confidence, place (Fitted / Off the car / Ordered / Planned / Not fitted), fate, fittedOn, removedOn, position, catRef | ← photos (`items`) | → purchase; → replaced/replacing part |
| Spare part | `users/{uid}/parts` (SparePart) | name, partNo, `carId` ('' = garage), status (In stock / Set aside / Fitted / For sale / Sold), place | carId | → build sheet record; → purchase |
| Consumable / tool | `users/{uid}/shelf` (ShelfItem) | name, qty (free text), place, usedOn (free text) | none | → purchase; → jobs |
| Photo | `garage/{car}/photos` (CarPhoto) | url, thumb, **one** role, tarih (= upload day), items[], system, partNo | → parts | purpose per part; capture date |
| Document | `garage/{car}/docs` (CarDoc) | kind, title, file, tarih, due | none | → spec lines, parts, jobs |
| Factory spec sheet | field `Car.specSheets` (separate from docs!) | url, mime | none | is a second document store |
| Factory vs now line | field `Car.spec` (SpecLine) | key, factory, now, tarih (**defaults to today**), note | none | → build sheet record; → evidence |
| Maintenance plan | `garage/{car}/maint` (MaintItem) | item, group, every, years, km, done["date\|km"] | none | → service event (job), parts, costs; planned years; basis |
| Work done | `garage/{car}/jobs` (Job) | tarih, title, type, lines[] with costIds | lines → costs | → maintenance item, parts, photos |
| Planned / wanted work | `garage/{car}/wish` (WishItem) | title, must, status (Open / Done / Dropped), `budget` | → budget line | → job that did it |
| Investigations, decisions | `garage/{car}/notes` (NoteEntry) | kind, tarih (partial allowed), status, confidence, from | none | → job / part that resolved it |
| Library | `users/{uid}/library` | file or link, cars[] | → cars | → parts (catalogue) |

**Answers to Mehmet's direct questions**

- *Do the car's Parts, the build sheet and the workshop inventory share part identities?* **No.**
  - Car "Parts" **is** the build sheet: one store.
  - Workshop "Spare parts" (`parts`) and the "Shelf" are separate stores, and nothing links them to the build sheet.
  - A spare marked "Fitted" in the workshop does not appear on the car. A build-sheet part "Off the car · Keep as spare" does not appear in the workshop.
- *Is it intended that the Mega fuse purchase only appears in Costs?* **Yes, by the importer's design.** The Excel importer reads only financial sheets, so purchases never become parts. Nothing was lost, but nothing was linked either. The quantity sits only in the text ("Mega fuse 175 Amp (2 adet)"). Mustang Harcamalar has **2** such rows: No 102 (2024-10-31, $10.53) and No 191 (2026-10-30, $10.89). 30 of its 193 rows name a quantity.

---

## 2. One physical inventory (UAT-1, UAT-2)

### Proposal (recommended)

Every physical part is **exactly one record**, wherever it is. The stores stay as they are; they become **views**:

1. **A part that belongs to a car** (fitted, removed, kept for it, ordered for it) is a **build-sheet record**. This is unchanged.
   - Its *location* gets one new optional field, `storedAt`. Example: "Workshop shelf B". This is used when it is off the car.
   - The workshop Spare parts view also lists every build-sheet record of every car that is *Off the car · Keep as spare*, marked with the car's name. Nothing is copied.
2. **A garage-wide part not yet assigned to a car** stays a SparePart.
   - **Assign to car** turns it into that car's build-sheet record with the **same id**. Its links and history (change log entries, photos) go with it, and the SparePart record is removed in the same batch.
   - **Return to workshop** does the reverse.
   - So a part is never in two places, and never in none.
3. **Purchase link.** Parts (build sheet and SparePart) get `cost` (the cost id) and `unitCost` (amount and currency, informational).
4. **"Create inventory records"** on a cost:
   - The quantity is suggested from "(N adet)" / "x N", and editable.
   - It creates N independent records: on this car's build sheet (choose Fitted / Off the car / Ordered…) or as garage SpareParts.
   - Each record gets `cost` and `unitCost` = total ÷ N.
   - **The cost itself is not changed.** Unit costs are never added to any total, so nothing is counted twice.
5. **"Link to existing part"** on a cost: pick build-sheet or spare records and set their `cost`.
6. **Cost inventory status**, one optional field `inv` on Cost:
   - '' = not reviewed
   - 'none' = not inventory (labour, shipping, fees, services). Suggested by keyword (işçilik, kargo, gümrük, taşıma, muayene, servis…), always confirmed by you.
   - *Linked* is derived from parts pointing at the cost, so it is never stored twice.
7. **"Purchases not yet linked"**: a filter in Costs listing purchases with no linked part and not marked 'none'. This is the reconciliation to-do list.
8. **Consumables** (oil, clips ×50, LED bulbs ×10) stay ShelfItems. They get the same optional `cost` link. They are not split into individual records.

**Why not a new "inventory" collection:**
- It would duplicate the build sheet: Mehmet asked for no parallel system.
- It would need migrating 100+ build-sheet records per car.

**Re-import safety:**
- Links live on the parts and point at cost ids.
- Cost ids come from the sheet's **No** column (`x<No>`). These are typed integers in both workbooks: 193 and 76 rows, none of them formulas. So they are stable when rows are inserted or reordered, as long as a No is not renumbered.
- RSK-01 (section 7) adds a check for renumbered rows.

---

## 3. Global search (UAT-3)

**Covered today:**
- cars
- build sheet
- notebook and changes
- wishlist
- jobs
- photos
- spare parts
- shelf
- library

**Missing:**
- **costs**: why "Mega" finds nothing
- budget lines
- **maintenance plan**
- **car documents**
- garage running costs
- factory vs now lines

**Proposal**
- Add those six kinds.
- Each result shows its kind, its car and one line of detail, and opens the record itself.
- A cost shows its amount only in the owner view. Presentation mode never shows costs, because search is not reachable from presentation.
- A linked cost shows "→ 2 parts", and a part shows "bought: <cost>". The link is shown on the result; no extra results are created.
- **No data change.** This can go ahead as soon as it is approved.

---

## 4. Photos: purpose per component, capture date (UAT-4)

**Today:**
- one `role` per photo
- `items[]` = the parts it shows
- `tarih` = the upload day

**Proposal**
- Keep `role` as the photo's **default purpose**.
- Add an optional map `roles: {partId: purpose}` for parts where the purpose differs. Example: one interior photo is *After* for the steering wheel and *Before* for the dashboard.
- Uploads stay one tap; the override is only set from a part's photo list ("purpose for this part").
- `roleFor(partId) = roles[partId] ?? role`. Before/after pairing (already part-based since v0.9.4) uses `roleFor`.
- Add `taken`, a historical date (section 5):
  - Read from the picture's EXIF date at upload when there is one.
  - Otherwise unknown.
  - Never the upload day.
  - `tarih` stays the upload date.
- Old photos need no migration. With no `roles`, the default applies. Their `taken` stays unknown until set. A "Read dates from files" action can fill `taken` from the stored originals' EXIF on the phone.
- New uploads default to **During** (quick capture) or **Condition**, never Before. This is checked in code: `photoRoleOf` falls back to Condition.

---

## 5. Historical dates (UAT-5.1, used by 2, 4, 6, ARC-02)

**One rule:** an event date is written `YYYY-MM-DD`, `YYYY-MM`, `YYYY` or left empty (unknown). Never the record's creation time.

- The notebook and records already store partial dates this way. Firestore needs no change, because they are the same strings.
- **One shared date field widget:** exact / month / year / unknown, with a one-tap "Today". It sorts partial dates correctly ("2026" sorts as the start of 2026).
- **Used for:**
  - Factory vs now change date: today it **defaults to today**, which is the reported bug.
  - Build sheet fitted and removed dates.
  - Photo `taken`.
  - Document date.
  - Job date.
  - Maintenance done.
  - Notes.
- **Money keeps strict dates.** Cost, budget and garage-cost dates stay `isDay`-only (DEF-02).
- **Existing values stay as they are.** Spec-line dates that were set to "today" automatically cannot be told apart from real ones. They are listed for review: lines whose date equals the day the line was created, from the change log.

---

## 6. Factory specification evidence and the build sheet (UAT-5.2, 5.3)

**Today:**
- Spec sheets are a **second document store**, `Car.specSheets`.
- Option-code and VIN-decode PDFs uploaded under Documents cannot be picked in the Factory vs now editor.

**Proposal**

1. **One store.**
   - New spec uploads become Documents of kind *Spec sheet*: the same file and the same record.
   - Existing `specSheets` keep working and are listed with them, as they already are in Documents › Technical.
   - A later optional move to Documents happens only with your approval.
2. **Evidence links.** Each Factory vs now line gets `evidence: [docId | photoId]`. The editor lets you pick existing documents and photos. Nothing is uploaded twice.
3. **Build-sheet reference.**
   - A line may point at a build-sheet record, `part`. Its *Now* value then shows that record's current state, so it is not typed twice.
   - Factory vs now stays a **curated** list of significant differences. It is not a copy of the build sheet.
   - "Not fitted" items already come from the build sheet (v0.9.6).

---

## 7. Maintenance lifecycle and classification (UAT-6, DEF-04, RSK-01)

### Mapping the five record classes onto what exists

| Mehmet's class | Existing record | Change |
|---|---|---|
| Wishlist: desirable / possible future work | WishItem | Unchanged. |
| Jobs: defined work to be performed | WishItem with `must` / linked budget | Add status **Planned** (Open → Planned → Done / Dropped), so a defined job is distinguishable from an idea. Done links to the service record. |
| Maintenance plan: recurring or one-time preventive requirements | MaintItem | Add `basis` (Manufacturer / Owner), `condition` (text, for condition-based items), `planned` years (from the coloured cells, section 8). |
| Service history: completed maintenance and repair events | **Job** (today's "Jobs" tab = Yapılanlar = work done) | Rename the tab "Work done". Add `maint: [maintIds]`, `parts: [partIds]`, `km`, historical date. |
| Technical investigations | NoteEntry Diagnostic / Question (Open / Settled) | Add `job` (resolved by) and `parts`. |

### Completing a maintenance occurrence

"Done" on a plan item opens a **Work done** entry, prefilled. It is a new Job, or a link to an existing one, for example the Yapılanlar "Periyodik bakım" job:
- historical date and km
- the parts, photos, documents and costs (job lines → costs, as today)

The plan item's `done` list gets `date|km|jobId`, so earlier occurrences are kept. Next due is computed from the latest one (by years and/or km, as today). **The plan item is never "completed".**

### Related but different actions

"Engine oil level check / top-up" (condition-based, owner) and "Oil and filter change" (1 year / 10,000 km, manufacturer) are **two plan items**. A 0.5 L top-up is a Work-done event linked to the first.

### Misclassified imported records (example: oil top-up in the wishlist)

**Cause, verified:**
- The record importer puts **every** row of a "Must do / Nice to have / Wishlist" table into the wishlist as *Open*, even rows that describe something already done.
- The importer has **no handler for maintenance tables** ("interval / last done"): they are skipped.

**Proposal:** a **"Review imported records"** list. Nothing changes automatically.
- It shows wishlist items that look like completed events: past date, or words like done, checked, added, replaced, topped up, yapıldı.
- It shows diagnostics marked Settled that have no linked job.
- Each item gets: *Move to Work done*, *Make a plan item*, *Keep*, *Dropped*.

### DEF-04: three separate indicators

Today progress counts budget lines as done when spent equals planned. That is wrong for over-budget lines, and it is wrong in principle: money is not proof of work.

**Proposal: no formula on money at all.**
- **Restoration progress** = planned-work records with an explicit status. These are wishlist items that are Planned or Done (Dropped are excluded). The label stays "N of M planned jobs completed".
- Budget lines no longer count by themselves.
  - Lines that are not linked to any wishlist item are listed once: "budget lines without a planned-work record". You choose which become planned work.
  - Until then the progress figure is computed exactly as now, so nothing changes silently.
- **Budget use** = spent ÷ planned per line and in total. It is shown on the Budget tab only, and never called progress.
- **Documentation completeness** stays as it is (already separate).
- **No schema change:** WishItem already links to budget lines.

### RSK-01: re-import that never destroys app information

1. **Base snapshot.**
   - Each imported row stores `xl`: the values Excel gave last time.
   - On re-import, field by field:
     - Excel changed and the app did not: take Excel's value.
     - The app changed and Excel did not: keep the app's value.
     - **Both changed:** a conflict, listed in the import preview. The default is to keep the app's value.
   - App-only fields are always kept: links, deals, `inv`, notes added in the app, inventory links.
2. **Row identity.**
   - Costs (`x<No>`) and budget lines (`b<No>`) are keyed by the typed No column, which is stable.
   - A **fingerprint check** (date + amount + currency) flags a No whose purchase seems to have changed: "No 102 now has another date and amount. Same purchase?"
   - **Unstable today:** maintenance items (`m1`, `m2`… by position) and Yapılanlar jobs (`jm1`… by position). Inserting a row shifts every later id, and links would attach to the wrong record. **Proposal:** key them by normalised item name (maintenance) and by date + title (jobs). This is a one-time id change, with your approval, done in the import preview.
3. **Rows removed from Excel** are no longer deleted silently. The preview lists them, and you choose remove or keep. An app-linked row is never deleted.

---

## 8. Source-to-application reconciliation (UAT-7)

The workbooks reviewed are the copies Mehmet uploaded on 2026-12-06: Proje_FM2.xlsx (Mustang) and Proje_997_Cabrio.xlsx. **I cannot read the app's live database from here**, so record-level findings in the app (e.g. which wishlist items are completed events) need the in-app review list in section 7.

### 8.1 Proje_FM2.xlsx (Mustang): sheets Harcamalar, Bütçe, Kur

| Information | Result | Reason |
|---|---|---|
| Harcamalar rows (193): item, amount (formulas kept as `tutarF`), currency, date | **Imported** | Totals were checked against Excel's saved totals in the import preview. |
| Tag column (BAKIM, V8, Araç) | **Transformed** into type (Maintenance / Restoration & upgrade / purchase) and project tag | Decided 2026-12-06: two cost types. |
| USD/EUR, TL, interest columns | **Recomputed**, not copied | The same formulas are in `garage_money`, with Excel parity tested. |
| Quantities in item text ("(2 adet)": 30 rows) | **Kept in the text only** | The importer is financial only. **No parts are created.** That is the inventory gap in section 2. |
| Bütçe: lines, planned, Harcanan formulas | **Imported**. Formula references became cost → budget links. | |
| Kur | **Imported** (missing days only) | It is shared with the diecast app. |
| Labour, transport, fees (≈14 rows) | Imported as costs, **not marked non-inventory** | That flag does not exist yet (section 2). |

### 8.2 Proje_997_Cabrio.xlsx: Harcamalar, Bütçe, Kur, Yapılanlar, Bakım_Planı

| Information | Result | Reason |
|---|---|---|
| Harcamalar (76 rows), Bütçe, Kur | **Imported**, as for the Mustang | |
| Yapılanlar: dated groups, BAKIM and RESTORASYON items with TL/USD/EUR | **Imported** as Jobs with lines. `=Harcamalar!…` references became line → cost links. | |
| Yapılanlar ↔ Bakım_Planı | **Relationship not preserved** | E.g. the 2025-02-27 "Periyodik bakım" job is not linked to the oil, filter and other plan items it covered. Section 7 links them. |
| Bakım_Planı items, groups, interval text ("Yılda 1 / 10.000 km") | **Imported**. The interval is parsed into years / km. | |
| ✓ in year columns | **Transformed** into done entries with **year-only dates** ("2025") | The sheet has no day or km. This is correct as a partial date. |
| **Colour coding** | **Omitted** | The importer reads values, not cell colours. See below. |
| Items without an interval (brake pads, sensors, suspension, battery, motor mount…) | Imported as plan items with no interval | They are one-time jobs or condition-based items. Section 7 gives them `basis` / `condition`. |
| Row positions as ids (`m1…`) | **Unstable** | Section 7, RSK-01. |

**The colour code in Bakım_Planı.** This is read from the file's cell fills: 48 rows × 2025–2035.

| Fill | Where | Meaning (inferred; **please confirm**) |
|---|---|---|
| Light accent, with ✓ | 2025–2026 | **Done** that year (29 cells) |
| **Yellow** (FFFF00), empty | 2025–2026 | **Not done** in a past or current year: outstanding or skipped (50 cells) |
| Accent colour (theme 9), empty | 2026–2035 | **Scheduled / planned** for that year (about 90 cells). Example: water pump, plugs, coils and AOS all in **2027**, which matches the planned spring-2027 major service. |
| Light blue (theme 5 tint), empty | 2027–2035 | Not due that year |

So the sheet holds a **multi-year schedule set by hand**. It does not just repeat the interval; for example, plugs are "4 yearly" yet scheduled in 2027 and 2031. The app currently **recomputes** due years from the interval and **loses these planned years**.

**Proposal:**
- Import the scheduled cells as `planned` years on each plan item.
- Show them on the maintenance tab as a year grid, like the sheet: done ✓, planned, overdue (yellow), not due.
- This needs your confirmation of the colour meanings and approval of the `planned` field. Nothing is re-imported until then.

### 8.3 AI master records (ChatGPT and Gemini), pasted in the app

| Table in the record | Result | Reason |
|---|---|---|
| Build sheet | **Imported** into the build sheet | ARC-01: "Not fitted" and "Ordered" became Fitted. |
| Decisions | **Imported** as notebook Decisions (Open / Settled guessed from words) | |
| Observations / diagnostics | **Imported** as Diagnostics (Open / Settled from the outcome) | |
| Must do / Nice to have / Wishlist | **Imported as Open wishlist items, all rows** | **Misclassification source:** completed events in that table (e.g. oil top-up) became wishes. |
| Jobs with dates | **Imported** as Jobs (only rows with a "job" + "date" header) | Duplicates of Excel jobs on the same day were skipped. |
| Spare parts "bought for" | **Only rows on the shelf** imported as SpareParts; others counted and skipped | There is no link to the build sheet (section 2). |
| **Maintenance / interval / last done** tables | **Omitted** | No handler. Excel's Bakım_Planı was taken as the plan. Last-done dates from AI records were therefore **not** merged. |
| Sources, vehicle ID, "discussed", reference tables | **Omitted** on purpose | These are reference material, not records. |
| Dates | `YYYY-MM-DD` and `YYYY-MM` kept; **year-only dates dropped** | The date pattern needs at least a month. Section 5 fixes this. |
| Provenance | `from` (ChatGPT / Gemini / me) kept on notes and wishes | **Not kept on build-sheet rows** (src = 'paste' only). |

### 8.4 Factory specifications and supporting documents

| Information | Result |
|---|---|
| Factory option codes, VIN decode (uploaded under Documents) | Stored as documents, **not linked** to Factory vs now lines (section 6) |
| Spec sheet photos (Factory vs now editor) | Stored in `Car.specSheets`, a **second store** (section 6) |
| Factory vs now lines | Typed by hand. The change date was **set to today automatically** (section 5). |
| Handover documents (Claude Docs) | Never imported. Used only as review sources. |

---

## 9. All proposed additions in one place

Every field is **optional**, and old records read as before. There are no new collections.

| Record | New field(s) | For |
|---|---|---|
| Cost | `inv` ('' / 'none'); `xl` snapshot | Inventory reconciliation; re-import merge |
| Budget | `xl` snapshot | Re-import merge |
| BuildItem | `cost`, `unitCost`, `storedAt`, `replaces` / `replacedBy`; fittedOn / removedOn accept partial dates | One inventory; purchase link; ARC-02 |
| SparePart | `cost`, `unitCost` | Purchase link (moves keep the id) |
| ShelfItem | `cost` | Purchase link for consumables |
| CarPhoto | `roles {partId: purpose}`, `taken` (historical) | UAT-4 |
| SpecLine | `part`, `evidence[]`; `tarih` historical, no default | UAT-5 |
| MaintItem | `basis`, `condition`, `planned[]`; done entry `date\|km\|jobId`; id by name | UAT-6, 8.2, RSK-01 |
| Job | `maint[]`, `parts[]`, `km`; partial date; id by date + title | UAT-6, RSK-01 |
| WishItem | status adds **Planned**; `job` | UAT-6, DEF-04 |
| NoteEntry | `job`, `parts[]` | Investigations resolved by work |

## 10. Suggested order (each step only after approval)

1. **Search coverage** (section 3) and **historical date widget**, with the Factory vs now "today" fix (section 5). No data-model change.
2. **ARC-01 and ARC-02** (audit register).
3. **Purchases ↔ parts:** create and link records, "not yet linked", non-inventory, workshop view of car spares (section 2).
4. **Photo purpose per part and capture date** (section 4).
5. **Maintenance lifecycle:** plan ↔ Work done links, planned years from the colour code, "Review imported records" (sections 7, 8).
6. **Factory vs now evidence and build-sheet links** (section 6).
7. **RSK-01 re-import merge and stable ids, then DEF-04 progress** (section 7).

### Questions for Mehmet

1. Do the Bakım_Planı colours mean what section 8.2 infers?
2. Are the proposed Planned status and the "Work done" name right for the wishlist and Jobs split?
3. Is the order in section 10 right?
