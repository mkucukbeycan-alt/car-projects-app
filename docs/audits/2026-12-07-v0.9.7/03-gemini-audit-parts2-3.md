# MK's Garage — Independent Technical Audit Report (`v0.9.7`)

* **Target Repository / Version:** MK's Garage (`v0.9.7`, commit `24206c7`)
* **Audit Scope:** Parts 2 and 3 (core helpers in `lib/edit.dart`, `lib/main.dart`, and screen implementations under `lib/screens/*`)
* **Pending Scope:** Part 1 (`models.dart`, `store.dart`, `calc.dart`, `plan.dart`, `progress.dart`, `widgets.dart`, `systems.dart`) was not present in the inspected context.

---

## Executive Summary

The **MK's Garage** codebase demonstrates clear domain modeling, thoughtful automotive/project-car UX conventions (such as separating build-sheet records from financial ledger costs and shielding sensitive financial figures during presentation mode), and responsive screen layouts.

This audit focuses on concrete behavioral bugs, resource/state lifecycle risks, expression/parsing edge cases, and UX/scalability improvements observed in the inspected files, along with step-by-step verification procedures.

---

## Findings & Evidence

### High-Severity / Functional Bugs

#### 1. Out-of-Range or Ambiguous Tab Index Routing in `CarOverview`
* **Locations:** `lib/screens/overview.dart`, `lib/screens/car_page.dart`
* **Evidence & Mechanics:**
  * `CarOverview` triggers navigation via `widget.onOpenTab(...)`, connected to `_CarPageState._open(int i)` in `lib/screens/car_page.dart`.
  * `_CarPageState._open` special-cases `4` (`log = 3, tab = 3` for Maintenance) and `5` (`log = 2, tab = 3` for Jobs), forwarding all other indices directly to `tabs.animateTo(i)`.
  * `CarPage`'s top `TabBar` has **5 tabs** (`0: Overview`, `1: Parts`, `2: Photos`, `3: Log`, `4: Money`), while `_logParts` has **5 sub-tabs** (`0: Plan`, `1: Notebook`, `2: Jobs`, `3: Maintenance`, `4: Wishlist`).
  * In `CarOverview`, the `"Latest jobs"` section's `"All"` action calls `widget.onOpenTab(5)`, which falls outside `TabController(length: 5)`. Meanwhile, `"Maintenance due"` passes `4` (remapped to Maintenance inside Log), and `"Progress"` passes `3` (which opens Log on whatever sub-tab `log` last held rather than explicitly selecting `Plan` / `To do`).
* **Recommended Fix:** Replace raw numeric tab/sub-tab magic numbers with explicit semantic callbacks or named actions (e.g., `onOpenMaintenance`, `onOpenJobs`, `onOpenPlan`, `onOpenTab(int)`) so navigation deterministically selects both the top tab and Log sub-tab.

#### 2. Potentially Inverted Selection Surface Color in `_SystemRow`
* **Location:** `lib/screens/build_sheet.dart` (`_SystemRow`)
* **Evidence & Mechanics:**
  * On wide viewports (`>= 760` px), `_SystemRow` applies `color: selected ? PL.surface : PL.surface2`.
  * While icon tint and font weight respond to `selected`, using `PL.surface` when selected and `PL.surface2` when unselected may invert visual elevation depending on how `PL.surface` and `PL.surface2` are defined in the theme palette.
* **Recommended Fix:** Verify palette definitions for `PL.surface` vs. `PL.surface2` and ensure the active/selected system row has unmistakable visual emphasis on both light and dark/garage themes.

#### 3. Stale `BuildItemPage` Frame During `replacePart` Flow
* **Location:** `lib/screens/build_sheet.dart` (`BuildItemPage`, `replacePart`)
* **Evidence & Mechanics:**
  * While editing an existing part in `BuildItemPage`, selecting `Replace with a new part` in the app bar awaits `replacePart(context, car, b!)`—which pushes a new `BuildItemPage`—before calling `Navigator.pop(context)` on the original `BuildItemPage`.
  * Depending on route transitions and cancellation/completion paths, popping after pushing can create awkward stack ordering or unexpected intermediate frames.
* **Recommended Fix:** Capture the parent `Navigator` / `StoreScope` context, pop the current `BuildItemPage`, and push the replacement editor cleanly on the resulting stack.

---

### Medium-Severity / Resource & State Issues

#### 1. Undisposed `TextEditingController`s Across Editors and Tabs
* **Locations:**
  * `lib/screens/build_sheet.dart`: `_BuildItemPageState`, `_PhotoPageState`, `_PasteBuildPageState`
  * `lib/screens/car_editor.dart`: `_CarEditorState`
  * `lib/screens/cost_editor.dart`: `CostEditor`, `BudgetEditor`, `_StepCtl`
  * `lib/screens/jobs.dart`: `_LineCtl`, `JobEditor`
  * `lib/screens/maint.dart`: `MaintEditor`
  * `lib/screens/notebook.dart`: `NoteEditor`, `WishEditor`, `PasteRecordPage`
  * `lib/screens/workshop.dart`: `ShelfEditor`, `PartEditor`, `GarageCostEditor`
* **Evidence & Mechanics:**
  * Multiple `State` classes (and helper controller holders such as `_StepCtl` and `_LineCtl`) instantiate `TextEditingController`s without calling `.dispose()` in `dispose()`.
  * By contrast, `LibraryEditor` and `_NotebookTabState` already dispose their controllers properly.
* **Recommended Fix:** Dispose every `TextEditingController` in the owning `State.dispose()` (or helper `.dispose()` method called from the parent `State.dispose()`).

#### 2. Expensive Re-Parsing Inside `build()` on Paste Screens
* **Locations:** `lib/screens/build_sheet.dart` (`PasteBuildPage`), `lib/screens/notebook.dart` (`PasteRecordPage`)
* **Evidence & Mechanics:**
  * `PasteBuildPage.build` invokes `parseBuildTable(text.text, ...)` directly during `build()`.
  * `PasteRecordPage.build` runs `withoutKnown(...)` on every rebuild even when `text.text` has not changed (for example, when toggling switches or editing unrelated fields).
* **Recommended Fix:** Cache parsed output / `withoutKnown` results keyed by the source text (or controller listener updates) so rebuilds triggered by toggles or focus/layout changes stay fast.

#### 3. Redundant Nested Null Check in `BudgetEditor`
* **Location:** `lib/screens/cost_editor.dart` (`BudgetEditor.build`)
* **Evidence & Mechanics:**
  * Inside `BudgetEditor.build`, a `if (b != null)` guard already wraps a collection/block of widgets, and a nested `if (b != null) Padding(...)` repeats the check inside it.
* **Recommended Fix:** Remove the redundant inner `if (b != null)` check to simplify readability.

#### 4. Silent Error Swallowing in Maintenance Completion Logging
* **Location:** `lib/screens/maint.dart` (`logDone`)
* **Evidence & Mechanics:**
  * `logDone(...)` attaches `.catchError((Object _) {})` to the Firestore `.update({'done': ...})` future while still displaying `'Logged: ${m.item}'`.
  * If the write fails (e.g., offline without queued completion, permission error, or document contention), the user receives a false-positive confirmation.
* **Recommended Fix:** Handle errors explicitly and surface a failure `SnackBar` or error message instead of silently swallowing exceptions while reporting success.

#### 5. Expression Parser & TCMB XML Parsing Edge Cases
* **Location:** `lib/edit.dart` (`parseAmt`, `_parseTcmbXml`)
* **Evidence & Mechanics:**
  * In `parseAmt`, `final isFormula = RegExp(r'[*/+]|.-').hasMatch(e);` checks for `*/+` or any character followed by `-` (`.-`). Inputs like `"10-5"` match `.-`, and malformed strings like `"1.-2"` or `"a-b"` can also match depending on prior sanitization.
  * In `_parseTcmbXml`, `RegExp('<Currency[^>]*(?:Kod|CurrencyCode)="$code"[^>]*>([\\s\\S]*?)</Currency>')` assumes tag attributes precede `>` in matching order and does not explicitly inspect `Unit` multipliers (such as `Unit="100"`) if a currency entry uses a non-1 unit.
* **Recommended Fix:** Audit `parseAmt` test cases (plain numbers, negative numbers, subtraction, multiplication/division, and `tutarF` behavior) and validate `_parseTcmbXml` against sample TCMB XML payloads including `Unit` handling.

---

### UX & Code Polish Suggestions

* **Currency Label Consistency (`TL` vs. `TRY`):** `GarageCostEditor` (`lib/screens/workshop.dart`) formats `'TL'` as `'TRY'` in the `SegmentedButton`, whereas `_CostsTab` in the same file passes `'TL'` directly to `cm(..., cur)` and `amt(...)`. Standardize display labels across workshop cost screens.
* **Consistent Missing/Deleted Car Fallbacks:** `DocsPage`, `TimelinePage`, and `ShowcasePage` return an empty `Scaffold` / `SizedBox` when `st.car(carId)` is `null`, whereas `CarPage`, `DossierPage`, and `FactoryVsNowPage` render an `AppBar` with `'This car was deleted.'`. Standardizing this fallback prevents dead-end blank screens after deletions.
* **Lazy List Rendering for Large Collections:** `BuildTab`, `JobsTab`, `MaintTab`, and `WishTab` construct eager `ListView(children: [...])` trees. Switching large lists to `ListView.builder` or sliver builders will improve scroll performance on garages with many entries.

---

## Verification Steps

### 1. Navigation & Overview Routing Check
1. Open a car with active jobs, maintenance items, and plan/progress items in `CarOverview`.
2. Tap **"All"** under **Latest jobs** and verify it opens the **Log** tab on the **Jobs** sub-tab without out-of-range errors or assertions.
3. Navigate to a non-default Log sub-tab (e.g., **Notebook** or **Wishlist**), return to **Overview**, and tap **Progress** to verify whether it lands on the intended plan/progress view.
4. Tap a **Maintenance due** action and verify it opens **Log -> Maintenance**.

### 2. Build Sheet Selection & Replacement Flow Check
1. Open the build sheet at `>= 760` px width and select different systems in `_SystemRow`; confirm the active row is clearly distinguishable from unselected rows.
2. Open an existing build item, trigger **Replace with a new part**, complete or cancel the replacement flow, and inspect the navigation stack / back behavior to confirm no stale `BuildItemPage` remains behind.

### 3. Controller Disposal & Memory Leak Check
1. Repeatedly open and close `BuildItemPage`, `_PhotoPage`, `PasteBuildPage`, `CarEditor`, `CostEditor`, `BudgetEditor`, `JobEditor`, `MaintEditor`, `NoteEditor`, `WishEditor`, `PasteRecordPage`, `ShelfEditor`, `PartEditor`, and `GarageCostEditor` in debug/dev mode with widget/controller lifecycle tracking enabled.
2. Verify all `TextEditingController`s (including nested `_StepCtl` and `_LineCtl` instances) are disposed when their parent states dispose.

### 4. Paste Screen Responsiveness Check
1. Paste a large multi-row build table into `PasteBuildPage` and a large record block into `PasteRecordPage`.
2. Toggle switches or edit unrelated fields and confirm parsing/filtering work does not re-run unnecessarily on every keystroke/toggle.

### 5. Maintenance Error Handling & Formula/FX Parsing Check
1. Simulate a failed Firestore update in `logDone` (`lib/screens/maint.dart`) and verify the UI does **not** falsely report `'Logged: ...'` without surfacing an error.
2. Test `parseAmt` (`lib/edit.dart`) with positive numbers, negative numbers (`"-25"`), subtraction (`"10-5"`), multiplication/division, and malformed strings, verifying `tutarF` behaves as intended.
3. Test `_parseTcmbXml` against real TCMB XML responses (including `Kod` vs. `CurrencyCode` and any `Unit` attributes).

### 6. Missing Car & Currency Formatting Check
1. Delete a car while another detail route (`DocsPage`, `TimelinePage`, `ShowcasePage`, `CarPage`, `DossierPage`, `FactoryVsNowPage`) is referenced or navigated back to, and verify consistent messaging and navigation recovery.
2. Compare currency labels across `GarageCostEditor` and `_CostsTab` in `lib/screens/workshop.dart` to ensure `'TL'` and `'TRY'` usage is intentional and consistent.

---

## Suggested Next Steps with Claude / Codebase Review

* Share **Part 1** (`models.dart`, `store.dart`, `calc.dart`, `plan.dart`, `progress.dart`, `widgets.dart`, `systems.dart`) alongside this report to cross-check state management (`StoreScope`), palette tokens (`PL`), and build/cost calculations.
* Prioritize fixing **Finding #1** (overview tab/sub-tab routing), **Finding #3** (`replacePart` stack order), and **Medium #4** (`logDone` error handling) first.