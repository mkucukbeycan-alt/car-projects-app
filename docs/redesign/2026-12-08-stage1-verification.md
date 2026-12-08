# Redesign stage 1 (v0.23.0): navigation shell and vehicle dashboard

Status columns: **Dev** (Claude) / **Indep.** (Gemini, ChatGPT) / **Owner** (Mehmet). This report fills Dev only.

## Authority

[Final joint board response](../audits/2026-12-07-v0.18.0/31-board-final-redesign-response.md), 2026-12-08, with the owner's decisions:

- Stage 1 authorised: a presentation-only navigation shell and a memoized dashboard, with zero schema changes.
- Mobile navigation option B: the compact picker with an "All sections" 3 × 3 sheet; the side list stays on desktop.
- Evidence (tests, reads and performance, workflow scenarios) goes to the board and to owner UAT before Stage 2.

Stabilization (v0.22.x, V-25) is untouched.

## What changed

| Before | v0.23.0 |
|---|---|
| Bottom bar Garage · Capture · Search · Settings, on the home only | **Garage · Search · Add · Settings** on the home **and on every vehicle page**; rail on wide screens (`lib/screens/global_nav.dart`) |
| Capture sheet asks which car | **Add** from inside a car preselects that car ("Adding to …"); from the garage it asks as before. The sheet now scrolls on short phones (it overflowed at 900 px high) |
| Bay → Vehicle dossier (9 tiles) → separate car page (5 tabs, Log with 5 sub-tabs, Money with 2) | Bay → **one vehicle page** (`lib/screens/vehicle.dart`) with nine sections: Home · Work plan · Maintenance · Investigations · Knowledge · Parts · Photos · Documents · Finances (private) |
| — | Phone: one row with the current section ▾, Home and **All sections** (3 × 3 sheet). Desktop: section list beside the content |
| Dossier page and car Overview tab | **Home dashboard**: identity panel, four quick actions, then blocks that appear only when they have something to say (`lib/dashboard.dart`, `lib/screens/dashboard_view.dart`) |
| Garage wall: "N vehicles · N open tasks", station counters, Job board station | Wordmark and three stations (Parts, Tools, Library), no counters; car work lives in each car |

**Section bodies are the existing screens:**

| Section | Contents |
|---|---|
| Work plan | To do · Wishlist · Work done |
| Maintenance | the maintenance tab |
| Investigations | the notebook on a new "Under investigation" view: open Questions and Diagnostics |
| Knowledge | Factory vs now, Notebook (all), Timeline, Before & after, Knowledge export, the spec card |
| Parts | Build sheet · Off the car & spare, plus a link to the workshop parts shelf |
| Photos | the photos tab |
| Documents | the documents page, embedded |
| Finances | Summary (totals, asking price and margin, moved from the old Overview) · Costs · Budget |

**Old entry points still work.** `CarPage(tab, log)` and `DossierPage` now open the same place in the vehicle page, so every existing link (search results, import, review pages) lands where it did before.

### Dashboard blocks (relevance rules)

| Block | Appears when |
|---|---|
| Needs attention | a paper's renewal is within 60 days or has passed, or maintenance is overdue |
| Restoration project | the owner defined a project (ADR-11); its next milestones; milestones are not repeated elsewhere |
| Must do | open must-do work outside the project |
| To review on this car | UX-01 review lists with a count |
| Maintenance | the car has a maintenance plan: what is due this year or next, else "Nothing due this year" |
| Under investigation | open Questions or Diagnostics |
| Papers | renewal dates exist, none needing attention |
| Wishlist | open nice-to-have work |
| Recent | the last three dated work, notes or photos |

- **Desktop:** what to do is on the left, context on the right.
- **Quick actions:** Photo, Note, Question and Work done when the car has a project or open investigations; otherwise Photo, Work done, Note and Document.
- **No percentages** except the owner-defined project's own bar.
- **No amounts or costs** on any block.
- **Pins were not built.** They would need a field on the car, so they are left for a later stage.

## Not changed

- No record, field or collection added.
- No write path, calculation, re-import, claim, protected deletion or finance code changed. `store.dart`, `store_protect.dart`, `protect.dart`, `reimport.dart`, `calc.dart` and `garage_money` are untouched.
- The Notebook and Documents changes are display options only: an extra notebook view and an embedded documents page.

## Evidence (Dev)

- `flutter analyze`: clean. `flutter test`: **335 pass** (318 before, plus 17 in `test/stage1_test.dart`; 2 garage tests and 1 UX-01 wording updated to the new navigation).
- **Block rules:**
  - a daily driver with only papers shows Needs attention and Papers;
  - with nothing recorded, no blocks;
  - an enthusiast car shows Must do, Investigations, Wishlist and Recent;
  - a restoration project leads, and its milestones are not repeated;
  - overdue maintenance goes to Needs attention, and a plan with nothing due says so;
  - no amount, currency or cost name appears on the dashboard.
- **Memo:** with the same lists there is no rebuild. A new list for one car rebuilds only that car, and a new day rebuilds. The Store replaces a car's list on each snapshot of that collection, so identity is the key.
- **Reads and listeners:**
  - every widget test runs on a Store whose database **throws on any use**. Opening the garage, every vehicle section of every car, the Add sheet, Search, and the dashboard line links never touched Firestore.
  - The Store's listeners are unchanged by this diff (`store.dart` untouched): every car's collections are already listened to at start, so the dashboard adds **no reads and no listeners**.
- **Performance:** building a dashboard over 500 wishes, 500 notes, 500 photos and 100 maintenance items takes **2.8 ms** (debug test VM, mean of 50; test limit 20 ms). With the memo, an unchanged car costs a list comparison.
- **Emulator regression:** all 23 scenarios pass ([verification/stage1/emulator-run.jsonl](verification/stage1/emulator-run.jsonl)).

### Workflow scenarios (end to end through the real widgets)

| # | Scenario | Result |
|---|---|---|
| W1 | Garage, no Job board → tap a car → Home shows Must do → All sections → Parts (Build sheet, Add part) → Home → Back to the garage | pass |
| W2 | Add inside the Porsche: "Adding to Porsche…", Cost on a car opens the cost editor for the Porsche with no car picker | pass |
| W3 | Search from a car opens on top; Back returns to the car | pass |
| W4 | Settings, and Garage, from a car return to the home on that tab | pass |
| W5 | A dashboard line (Replace AOS) opens that wish in its editor | pass |
| W6 | Investigations lists the open question; its button adds a Question | pass |
| W7 | Daily driver: one block, the insurance renewal; no Must do, Maintenance, Investigations or Project | pass |
| W8 | A €412.50 purchase appears in no section except Finances; Finances opens on Summary | pass |
| W9 | Every section opens from the All sections sheet; the old car page links land on Finances and Work done | pass |

**Screenshots** (illustrative data, project files `designs/stage1/`):

- `60` garage on a phone;
- `61`–`63` Porsche, Mustang and Mercedes Home on a phone;
- `64` the All sections sheet;
- `65` Finances;
- `66` Porsche Home on a desktop.

## Owner UAT (V-27, on the live app after the update)

1. **Garage:** no counters and no Job board; tap each car.
2. **Each car:**
   - Does Home show what matters for that car, and nothing that doesn't?
   - Mercedes: is it calm?
   - Porsche: are the work, maintenance and investigations right?
   - Mustang: does the project lead?
3. **All sections:** open each of the nine; check the old content is all reachable (build sheet, notebook, timeline, documents, costs and budget, asking price).
4. **Add from inside a car:** no car question. **Search** from a car, then Back.
5. **Desktop browser:** the section list and the two dashboard columns.
6. Anything missing or in the wrong place → a note to Claude. Stage 2 waits for this and the board's review.

## Known limitations

- No pins and no "Better to do" level: both need fields, so they come in Stage 2 or later.
- The old Overview's cover-photo button and latest-photos strip are not on Home. The identity panel shows the car picture; photos are one tap away.

## v0.23.1 polish (board feedback of 2026-12-08, doc 32)

Presentation only, no schema change. The board cleared Stage 1 for owner UAT and listed non-blocking polish:

| Board item | Change |
|---|---|
| Shorter identity panel on the phone | Compact panel on Home: picture and facts side by side, smaller text |
| No repeated name, logo, photo action or progress | Home panel has no logo or model heading (the app bar has them); the condition pill is left out when the status sentence starts with it; the progress bar stays in the Restoration project block only |
| Floating Take photo button over the cards | Removed from Home (the Photo quick action stays); Photos keeps its own button |
| Artwork matches the recorded colour | A body-style drawing with no paint set takes the colour named in the car's colour text (e.g. "Obsidian black", "Red"). Cut-out pictures keep their own colours; the paint setting in Edit car still wins |
| Descriptive status, not counters | One sentence: condition plus the focus, e.g. "Under restoration · next: Ignition system", "Running · Kasko renews in 22 days" |
| Keep the compact picker and the desktop side list | Unchanged |

Dev: `flutter analyze` clean, 338 tests pass (new group "stage 1 polish" in `test/stage1_test.dart`). Screenshots in project files `designs/stage1-polish/` (same numbering as above).

## v0.23.2: owner UAT V-27 findings (2026-12-08)

Mehmet ran V-27 on his phone (0.23.1). Garage, each car's information, and Add from a car: OK. Desktop browser: later. Findings, all presentation or navigation, no schema change:

| Finding | Change |
|---|---|
| Home should show a large car picture on top, information under it | Phone panel: picture full width on top, facts below |
| Swiping between cars would help | A sideways swipe on the car page moves to the next or previous car (garage order; sold cars among themselves) and keeps the section |
| Android Back with the sections sheet open went back to the garage | Predictive back is switched off in the Android manifest (`enableOnBackInvokedCallback="false"`), so Back closes the sheet first; covered by a widget test |
| Back inside a section went all the way to the garage | Back in a section returns to the car's Home; Back on Home leaves the car |
| Search always opened the generic screen | Search from a car (app bar or bottom bar) starts on that car and on the section's type (Maintenance, Parts, Photos, Documents, Costs, Notes, Wishlist, Work done); the chips widen it |
| The section name and All sections both opened the same sheet | The section name is now a label only; All sections opens the sheet; Home appears when not on Home |

Dev: analyze clean, 341 tests pass (group "owner UAT V-27" in `test/stage1_test.dart`). Screenshots in project files `designs/uat-v027/`. The swipe and the Back button need checking on the phone (V-27 repeat).
