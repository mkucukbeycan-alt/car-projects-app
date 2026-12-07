# MK's Garage redesign: visual prototype review pack

Prepared 7 December 2026 for the owner (usability), ChatGPT (product architecture) and Gemini (technical implications).

**Status: a prototype for review.** It is not approved and not built into the app. It sits on the isolated branch `claude/project-thread-8ediu4` under `lib/prototype/`. It runs on its own entry point with demonstration data. It never initialises Firebase, so it cannot read or change the owner's records. The production app, its database, the migrations, the stabilization work (v0.22.x) and its acceptance requirements are untouched. Nothing in `lib/` outside `lib/prototype/` was changed.

**The demonstration data is illustrative.** Some of it follows what the owner has told us about the cars: the Porsche spring service with the AOS, the Sekurit windscreen, the Mustang V6 with the Toploader, the returned clutch fork and the BRC paint job. The rest was invented to show the layout. Part numbers, quotes, dates and measurements are placeholders and must not be treated as records. Photos are grey placeholders.

The governing "Product Architecture & UX Design Specification" was not available to this work, so the prototype follows the owner's redesign brief of 7 December 2026 and `docs/PRODUCT_VISION_2026-12-07.md`. It should be checked against the specification once that is supplied.

How to run the prototype:

```
flutter run -d chrome -t lib/prototype/main_prototype.dart
```

Deep links (after `#`) open each screen directly: `/`, `/car/porsche`, `/car/mustang`, `/car/mercedes`, `/car/<car>/<section>`, `/subject/porsche-cooling`, `/subject/mustang-clutch`, `/add/<car>`, `/add/<car>/<kind>`, `/search`, `/nav`.

Screenshots are in `designs/redesign/` in the project files. A phone is 412 px wide and a desktop is 1440 px wide.

---

## 1. Proposed navigation architecture

The design rests on three rules:

- **One global bar** on every page: **Garage · Search · Add · Settings**. It is a bottom bar on a phone and a rail on a desktop.
- **One section bar per vehicle**, with the same nine sections in the same order for every car. It is a scrolling strip under the car header on a phone and a list beside the content on a desktop.
- **Add from anywhere.** The car in view is preselected. From the garage, one tap picks the car.

```
Garage (home)                    workshop entrance: logo, search, Add, three stations, a bay per car
├─ Parts shelf · Tools · Library (garage-wide, unchanged screens)
└─ Vehicle (tap a bay)
   ├─ Home            adaptive dashboard
   ├─ Work plan       Must do · Better to do · Wishlist · Under investigation
   ├─ Maintenance     plan, due, service history
   ├─ Investigations  open questions and faults; settled answers kept with their outcome
   ├─ Knowledge       subjects, systems, Factory vs now, build sheet (optional), timeline, knowledge export
   ├─ Parts           to obtain (abroad / local / at the visit), keep an eye out, inventory
   ├─ Photos          gallery, before & after, presentation mode
   ├─ Documents       papers, invoices, manuals
   └─ Finances 🔒     costs, budget, agreed-price jobs, rates (private)
       Subject view   opened from a dashboard block, a work item, an investigation, Knowledge or Search
Search                one field over every record kind and every car; costs only with the private switch
Add                   eight quick entries
Settings              data checks, imports, exports, rates (unchanged)
```

What this removes:

- **Two competing car menus.** Today the bay opens the Vehicle dossier, a page of nine tiles, and a separate car page offers five tabs (Overview, Parts, Photos, Log, Money), with Log holding five more sub-tabs. Both are replaced by one vehicle page with one section bar.
- **The garage-level Job board.** It aggregated car work on the garage home, against the owner's rule that the home is garage-wide only. Car work now lives in each car's Work plan and dashboard.
- **Counters on the home.** "4 vehicles · 1 open task", "0 spare" and "0 items" are gone. Each plaque gives the car's state in words, for example "On the road · spring service being prepared".

The sections are permanent but not dominant. The dashboard shows only what matters now. The other sections are one tap away and in the same place on every car.

## 2. Working prototype

The prototype is navigable. Bays, dashboard blocks, work items, investigations and subjects all open their pages, and every page carries the global bar. A desktop build and a phone build come from the same code.

Files on the branch:

| File | What it holds |
|---|---|
| `lib/prototype/main_prototype.dart` | Entry point and deep links; no Firebase |
| `lib/prototype/frame.dart` | The one global bar or rail |
| `lib/prototype/garage_home.dart` | A. Garage home |
| `lib/prototype/vehicle.dart` | B and C. Vehicle page, section bar, adaptive dashboard, section pages |
| `lib/prototype/quick_add.dart` | D. Quick Add sheet and the eight forms |
| `lib/prototype/subject.dart` | E. Unified subject view |
| `lib/prototype/search.dart`, `nav_map.dart` | Search and a navigation map page |
| `lib/prototype/demo_data.dart` | Demonstration fixtures; each type notes the existing record it stands for |

The garage home reuses the production widgets (`GarageFloor`, `ParkingBay`, `WorkshopStation`, `BayPicture`, `BrandLogo`, `LogoBadge`) and the existing palette `PL`, so the artwork and the identity are the real ones.

## 3. The three vehicle dashboards

All three dashboards use the same code. A dashboard is a set of blocks. Each block has a relevance rule computed from the records. A block with nothing to say does not appear. Blocks the owner pins (shown with a pin) come first, and the rest follow by relevance. On a desktop the left column holds what to do and the right column holds context to consult (investigations, subjects, papers, recent activity). Four quick actions sit at the top, chosen from the car's records: a restoration car gets Photo, Note, Measure and Question; a car that reports its own service gets Photo, Work done, Note and Document.

| Block | Appears when | Mercedes | Porsche | Mustang |
|---|---|---|---|---|
| Needs attention | a paper renews within ~60 days, or maintenance is overdue | ✓ insurance renews 30 Dec | | |
| Restoration sequence | the car has a restoration project with stages | | | ✓ pinned |
| Next workshop visit | planned work is tied to a visit and has parts | | ✓ pinned | |
| Under investigation | open questions or faults | | ✓ | ✓ |
| Must do | Must-do work outside a visit or sequence | | | (shown inside the sequence) |
| To obtain | parts still to obtain outside a visit | | | ✓ |
| Maintenance | a maintenance plan exists | ✓ compact: "the car tells you" | ✓ | |
| Papers | papers with renewal dates, none urgent | | ✓ | |
| Technical subjects | the car has subjects | | ✓ | ✓ |
| Better to do · wishlist | such items exist; includes "keep an eye out" | | ✓ | ✓ |
| Recent | always | ✓ | ✓ | ✓ |

The result:

- **Mercedes E 200 d:** three short blocks. The insurance renewals, one line saying the car reports its own service, and the last two events. There is no plan, no procurement and no cost tracking. The car sits in the garage without demanding documentation.
- **Porsche 997:** led by the next workshop visit. It shows which work is going in, how many parts are in hand, and what must be ordered from abroad by February, bought locally, or supplied by the workshop at the visit. Below that come the maintenance due, the one open investigation, the cooling subject, and the wishlist with opportunistic items marked "keep an eye out".
- **Mustang II:** led by the restoration sequence. It shows the current stage and the must-do work in that stage, then the open investigations, the parts to obtain (mostly from abroad), the subjects and the ideas.

There is no "documentation completeness" percentage, no originality counter and no task count. Restoration progress is shown as stages, not as a percentage.

Screenshots: `10–12` (phone) and `13–15` (desktop).

## 4. Quick Add

There are eight entries: Photo, Note or finding, Purchase, Work done, Future work or wish, Measurement, Document and Technical question. Each form follows the same rules:

- **One required field.** The car comes from where you are, and the date defaults to today; both can be changed with one tap.
- **Suggestions, not mandatory classification.** The system or subcomponent and the subject are proposed from the words as removable chips.
- **"More details" is collapsed** and entirely optional: quantity, part number, purpose, who did it, source and so on.
- **Each form says, in one line, where the entry goes.** For example: "Opens an investigation. Nothing is committed."

Specific choices:

- **Future work defaults to *Wishlist*,** never to *Must do*. Choosing *Must do* is an explicit act. "When" is optional: no date, next workshop visit, this season, or when a good one turns up.
- **Purchase** puts the part on the shelf by default; this can be switched off for labour, shipping or fees. It can be linked to planned work in one tap. The price is marked private.
- **Work done** offers to complete a maintenance item or planned work it relates to, or "Nothing planned".
- **Technical question** opens an investigation and creates no work.

Screenshots: `20` (the Add sheet) and `21–28` (the forms).

## 5. Unified subject view

A subject brings together everything known about one system or problem. The prototype demonstrates two:

1. **Porsche: Cooling system renewal** (Engine › Cooling, planned work, Better to do).
2. **Mustang: Clutch fork and release bearing** (Drivetrain › Clutch, an investigation that blocks a Must-do item). A third subject, **Mustang: Electrical system**, is also included.

Each subject page contains:

- a header with the status in words, a short summary, and one-tap Note, Photo, Measure and Question that are linked to the subject;
- **Findings**, dated and with their source (Owner, measurement, records review, AI notes);
- **Decisions**, both decided and open, with the legitimate outcomes: retain, repair, replace, postpone or reject;
- **Specifications**;
- **Photos**;
- **Parts**: what is on the shelf or the car, and what is needed for the work with its source (in hand, abroad, local, at the visit) and any prospective quote;
- **Documents**;
- **Work history**;
- **Costs are private:** a locked link, for example "2 linked costs are in Finances", with no amounts shown.

Screenshots: `30–33`.

## 6. Existing functionality reuse assessment

The redesign is a presentation layer over the existing records and screens. No calculation, validation, integrity safeguard or data path is replaced.

| Existing | Where it goes | Change |
|---|---|---|
| Garage home: `cars.dart` (WorkshopWall, ParkingBay, GarageFloor, WorkshopStation), `bay_picture.dart`, `brand.dart`, assets | Garage home | Reused. Counters and the Job board station removed; search field and Add button added |
| `main.dart` HomeTabs: Garage · Capture · Search · Settings; `_quickAdd` with 10 entries | Global bar: Garage · Search · Add · Settings | Capture becomes Add. The 10 entries become 8; garage running cost, shelf item and new car move to the workshop stations and Settings |
| `DossierPage` (9 tiles) and `CarPage` (5 tabs plus Log sub-tabs) | One vehicle page with a section bar | The two car menus are merged into one. The tab and tile contents are reused as section bodies |
| `WishTab`, `wish_review.dart`, `packages.dart` (ADR-10/11), `plan_page.dart` | Work plan | Reused; grouped by necessity |
| `MaintTab`, `plan.dart` due logic, `MaintGridPage`, `MaintReviewPage` (ADR-5) | Maintenance; dashboard maintenance block | Reused as they are |
| `NotebookTab` (Decision / Diagnostic / Question / Note) | Investigations (open Questions and Diagnostics); findings in subjects | Reused; filtered views |
| `JobsTab` (Work done) | Maintenance history, Recent, subject work history | Reused |
| `FactoryVsNowPage` (ADR-6), `BuildTab`, `PartRecordPage`, `TimelinePage`, `systems.dart`, knowledge export (v0.22.3) | Knowledge | Reused. The build sheet is presented as optional |
| `InventoryTab`, `ItemPage`, `UnlinkedPurchasesPage` (ADR-1), `WorkshopPage` | Parts; Parts shelf station | Reused. "To obtain" and "keep an eye out" are added views |
| `PhotosTab`, `ShowcasePage`, `evidence.dart`, presentation mode | Photos; subject photos | Reused |
| `DocsPage` (ADR-9), `LibraryPage` | Documents; Library station | Reused |
| Costs and budget in `car_page.dart`, `cost_editor.dart`, `project.dart` (agreed-price jobs), `RatesPage`, `packages/garage_money` | Finances (private) | **Unchanged**: calculations, Excel import and reconciliation stay exactly as validated |
| `SearchPage` (ADR-7) | Global Search | Reused. Subjects are added as a result kind; costs only with the private switch |
| `DataChecksPage`, `ImportPage`, `ReconcilePage`, `MorePage` | Settings | Unchanged |
| `store.dart`, `store_protect.dart`, `protect.dart`, `integrity.dart`, `reimport.dart` | (all writes) | **Untouched.** All writes keep going through the existing editors and guarded saves |

New presentation-only code: the dashboard block engine, the section bar, the subject page, and the eight short Quick Add forms. The short forms save through the existing editors' store calls.

## 7. Proposed database changes

The redesign needs **no new collections, no migration, and no automatic reclassification.** Four optional fields are proposed. Each is absent on existing records and read as today's meaning, so old records display as they do now until the owner changes them.

**DB-1: Necessity on planned work** (`WishItem.need`: `must` / `better` / `wish`)
- *Why:* the brief separates Must do, Better to do and Wishlist. Today there is only `must: true/false`, so "Better to do" cannot be recorded.
- *Compatibility:* when `need` is absent it is read from `must` (true → Must do, false → Wishlist). `must` is kept and written in step, so the existing open-work count is unchanged.
- *Not done:* existing items are not reclassified automatically.

**DB-2: Parts needed for planned work** (`WishItem.needs`: a list of `{name, partNo?, source, item?, quote?, note?}`, where `source` is one of in hand, ordered, local, overseas, at the visit, opportunistic)
- *Why:* readiness ("what is still to obtain, where, by when") needs structure. Today `WishItem.parts` is free text.
- *Compatibility:* the list is embedded in the item, not a new collection. Bought parts link to the existing inventory `Item` (ADR-1) by id, so nothing is duplicated. Prospective quotes are kept separate from historical costs. Free-text `parts` stays and is shown as before.

**DB-3: Timing on planned work** (`WishItem.when`: free text or a token: next workshop visit, this season, when a good one turns up, or a date)
- *Why:* to answer "when is it appropriate to do the work?" and to mark opportunistic items as never overdue.
- *Compatibility:* optional; absent means "no date".

**DB-4: Subjects** (preferred: none)
- *Why:* the subject view must gather records about one system or problem.
- *Proposal:*
  - **Phase 1 (no change):** a subject is derived from records that share a system and subcomponent (`systems.dart`), plus the records linked to the subject's case record (the planned-work item or notebook question).
  - **Only if phase 1 proves insufficient:** an optional `subjects: [id]` list on records, for subjects that span systems (for example the clutch fork across drivetrain and bellhousing). This would use the existing `also` pattern.
  - In both phases there is no new subject collection; the case record is the subject.

**Measurements: no change proposed.** A measurement is saved as a notebook finding (kind Diagnostic) with the value and unit in the text. Only if the owner later wants values tracked over time (for example compression history) would an optional `value` and `unit` pair be proposed on notes.

**What the redesign deliberately does not change:** financial records and calculations, record identities and source keys (ADR-2), re-import (ADR-3), protected deletion and offline-link rules (v0.22.2), and photo and document storage.

---

## Questions for the reviewers

1. **Sections:** are the nine vehicle sections the right set, and in the right order? Should Investigations and Knowledge be merged?
2. **Dashboard:** is relevance-plus-pins the right way to adapt it, or should the owner also be able to hide a block per car?
3. **Necessity:** should Quick Add's default for future work be Wishlist (as proposed) or Better to do?
4. **Database:** may DB-1 to DB-3 go ahead in the staged implementation, with DB-4 kept at phase 1?
5. **Gemini (technical):** do the dashboard reads (per-car queries already in Store) add load worth caching? Do DB-1 to DB-3 interact with re-import or protected deletion?
