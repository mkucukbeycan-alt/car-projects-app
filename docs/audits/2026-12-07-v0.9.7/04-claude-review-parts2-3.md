# Lead developer review of Gemini's second audit (parts 2 and 3, commit 24206c7)

- Reviewer: Claude, lead developer
- Date: 2026-12-07
- Method: every finding checked against the source.
- **No code changed for these findings. They wait for Mehmet's approval.**
- Gemini's report gives no IDs. To keep findings traceable, I numbered them S2-H1… (high), S2-M1… (medium) and S2-U1… (UX).

| ID | Gemini finding | Verdict | Notes |
|---|---|---|---|
| S2-H1 | Overview tab routing uses magic numbers | **Confirmed, and worse than reported** | `onOpenTab(5)` is not out of range: `_open` maps 5 to Log › Jobs and 4 to Log › Maintenance. But the **Money › "Costs"** button also passes 4, so it opens **Log › Maintenance instead of the Money tab**: a real navigation bug. "To do" (3) opens Log on whichever sub-tab was last used, not Plan. Fix: named targets (overview, parts, photos, log:plan, log:jobs, log:maintenance, money). Navigation only, no data change. |
| S2-H2 | `_SystemRow` selected colour may be inverted | **Not a defect** | `PL.surface` (#303338) is lighter than `PL.surface2` (#232529). The selected row is the raised, lighter one, as intended. |
| S2-H3 | `replacePart` pops the old page after pushing the new one | **Minor UX, not a stack bug** | The old part page is popped after the replacement editor closes, so the stack is correct. Side effect: cancelling the replacement also closes the old page. Fix: pop only when the replacement was saved. |
| S2-M1 | `TextEditingController`s not disposed | **Confirmed** | Editors in build_sheet, car_editor, cost_editor, jobs, maint, notebook and workshop create controllers without disposing them. This is a small memory leak per opened editor. No data risk. Fix: dispose in `dispose()`. |
| S2-M2 | Paste screens re-parse on every rebuild | **Confirmed, low** | Only noticeable with very large pastes. Fix: cache the parse result by text. |
| S2-M3 | Redundant nested `if (b != null)` in BudgetEditor | **Cosmetic** | No behaviour change. Leave it, or fold it into any later edit of that file. |
| S2-M4 | `logDone` swallows write errors | **Confirmed** | `.catchError((_) {})` hides a rejected maintenance log while "Logged" is shown. Fix: report it through the app's error message, the same way as RSK-02. |
| S2-M5a | `parseAmt` formula detection `.-` | **Not a defect** | The `.` means "any character before a minus", so `10-5` is a formula and `-25` is a plain number, both correctly. Letters are rejected earlier by `^[-+*/().0-9]+$`. A regression test can document this. |
| S2-M5b | TCMB XML `Unit` multiplier | **Not a defect for this app** | USD and EUR always have Unit 1 in TCMB files. Only some currencies (e.g. JPY) use other units, and the app reads only USD and EUR. A test with a real TCMB sample can document it. |
| S2-U1 | TL vs TRY labels | **Confirmed, cosmetic** | The garage costs buttons say "TRY" and amounts show "TL". Pick one label. |
| S2-U2 | Blank screen on Docs/Showcase when the car was deleted | **Confirmed, minor** | DocsPage and ShowcasePage show an empty page. CarPage and DossierPage say "This car was deleted." Fix: use the same message everywhere. |
| S2-U3 | Eager lists on long tabs | **Confirmed, low** | Lazy lists help only with hundreds of rows. |

## Recommended order (after approval)

1. **S2-H1:** fixes a real wrong-tab bug.
2. **S2-M4:** stops a false "Logged" confirmation.
3. **S2-H3, S2-U2, S2-M1:** small and safe.
4. **The rest:** polish, when convenient.
