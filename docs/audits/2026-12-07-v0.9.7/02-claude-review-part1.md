# Lead developer review of Gemini's audit (v0.9.7, commit 24206c7)

- Reviewer: Claude, lead developer
- Date: 2026-12-07
- Method: I checked every finding against the source at 24206c7.
- **No code has been changed. Every fix below waits for Mehmet's approval.**

| ID | Verdict | Notes |
|---|---|---|
| DEF-01 | **Confirmed** | `deleteCar` deletes 8 subcollections but not `docs`. Deleting a car leaves its documents (insurance, registration…) behind in Firestore. Fix: one line. |
| DEF-02 | **Confirmed in code, unlikely in practice** | `daysBetween` and `occurrences` use `DateTime.parse`. Cost, sale and garage-cost dates come from the Excel importer (`parseDate`, always YYYY-MM-DD) or from the app's date fields, so a partial date should not reach them. Partial dates only exist on notes and maintenance, which the money code does not read. Still, a bad date would break the totals screen instead of counting the cost as undated. Fix: `tryParse` and treat the cost as undated. This does not change any total that works today. |
| DEF-03 | **Not a defect** | `parseDate(num)` always returns a date and never null, so the `!` cannot throw. A job ID over 20000 in that column would be read as a date, not crash the import. Your sheet doesn't use IDs there. No change needed. |
| DEF-04 | **Confirmed, needs a product decision** | A budget line counts as "done" only when spent equals planned to within 0.005. A line that went over budget is neither open in the budget (nothing left to spend) nor done in progress. Gemini's fix counts over-budget lines as done. Caution: an over-budget line may still have work going on. This changes the restoration progress figure, so it is Mehmet's call. |
| RSK-01 | **Confirmed** | Re-importing the Excel file keeps payment links, agreed-price deals and maintenance dates. It replaces everything else on imported rows: note, type, project tag and manual spent. The README says "re-import updates imported rows", which is intended, but nothing tells you that app edits to those rows will be lost. Options: keep app-edited notes when Excel has none, or show a warning in the import preview. |
| RSK-02 | **Partly confirmed, low** | The 4-second cap is deliberate: offline, Firestore only confirms when the connection comes back, so the import would otherwise hang. A late server rejection is ignored silently, but nothing crashes. Possible fix: report a late error through the app's error banner. |
| RSK-03 | **Confirmed, low** | Rates are fetched one day at a time, up to about 44 requests, with no cancel. In the browser version TCMB blocks the requests (CORS), so it ends with "Could not reach TCMB… use Import rates". Fix: in the browser, go straight to a clear "use Import rates" message, add a Cancel button, and fetch a few days at once. |
| RSK-04 | **Confirmed, low** | Deleting a car leaves its photos and PDFs in Firebase Storage. Fix: delete them as well, best effort. This frees storage and changes no data that is kept. |
| IMP-01 | **Keep as is** | TL rows are valued as (TL ÷ rate) × rate on purpose, to copy the Excel formula (H*F). The drift is about 1e-13 TL and invisible after rounding. Changing it would break exact parity with the Excel workbook, which the tests check. |
| IMP-02 | **Agree** | No schema change until phase 2 of the vision is approved. |

## Proposed batch (after approval)

1. **Safe fixes. No total or progress figure changes.**
   - DEF-01, DEF-02, RSK-04
   - RSK-02: error reporting only
   - RSK-03: browser message, cancel button, a few days at once
   - Tests for each fix
2. **Mehmet's decision**
   - DEF-04: count over-budget lines as done?
   - RSK-01: keep app notes on re-import, or warn?
