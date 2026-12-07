# Batch C proposal — correctness and clarity (for owner authorization)

Prepared by Claude, 2026-12-07, at the board's request (ChatGPT, 18:27Z). Base: main a851a4f (v0.20.1). Scope: the stabilization items already listed for Batch C, plus BB-06, a reporting fix that came out of the board's BB-V5 question. **Nothing is built until Mehmet authorizes it.**

All items share these ground rules:
- no new collection, no migration, and no change to stored records;
- no finance formula changes;
- no automatic reclassification;
- no AI features.

Two items add or reuse an optional field, marked **(field)** below. Older records without the field read as before.

| ID | Problem (verified) | Proposal | Data impact | Tests / acceptance |
|---|---|---|---|---|
| **ARC-06** | ADR-11 says "maintenance-linked work never counts". The calculation already counts only the project's own milestones (`lib/packages.dart` `carProject` / `ProjectProgress`), and no wish can link to a maintenance item. The gap is in the wording, not the maths. | Correct the ADR-11 text: "only tasks the owner puts in a restoration project count; maintenance items, nice-to-haves, merged and Work done records never do; no project = no percentage". One helper is used by the garage card, the dossier and the overview. | None | A must-do wish outside the project, a maintenance item and a Merged child do not change the percentage on any of the three screens. The Porsche still shows no percentage. |
| **ARC-10** | The quick "mark done" for maintenance (`lib/screens/maint.dart`, about line 50) offers an exact date or year only. It pre-fills today's km even for a past date. | Use the shared historical date picker (day / month / year / unknown). Pre-fill km only when the date is today, otherwise leave it empty. An unknown date records the service but sets no next due date. A year or month never produces a precise deadline (ADR rule: 2025 + 1 year = due 2026). | Reuses the existing partial-date format (`YYYY`, `YYYY-MM`) | A month is stored as `YYYY-MM`. A past date leaves km empty. Unknown gives no due date. A year date gives a due year, not a day. |
| **ARC-14** | Combining two items moves the dropped item's budget line or Work done link only when the survivor has none (`lib/packages.dart`, combine). Otherwise they are kept in the survivor's `also[]` history but cannot be opened. | On the surviving item, show a "Combined from" section with tappable budget and Work done links. This is display only, so totals are unchanged and nothing is double-counted. Document "one level: package or project → tasks" in ADR-10/11, and add a test that a package cannot be put inside itself or its child. | None (reads `also[]`) | Combine AOS items with two budget lines: both open from the survivor, and totals are unchanged. The cycle guard test passes. |
| **AUD-18-02** | Factory vs Now editor (`lib/screens/spec.dart`, "Now, if changed"): emptying "Now" and typing again in the same session brings the old change date back. | Clear the change date when "Now" is emptied. | None | Empty "Now", retype it, save: no old date. |
| **AUD-18-03** | Notebook (`lib/screens/notebook.dart`): an open item tagged with several systems is listed under each system, so the counts look doubled. | List it once under its main system, with the other systems as small labels. Filtering by a secondary system still finds it. | None | A note tagged Engine + Electrical counts once and shows under Engine with an "Electrical" label. Filtering by Electrical finds it. |
| **AUD-18-04/06** | Plan / To do (`lib/screens/plan_page.dart`): the must-do counter counts tasks, while the list shows a package as one row, so the two don't match. | Counter text "N must-do tasks". A package row shows "3 tasks · 1 done". One shared package tile on Plan and Wishlist. | None | Coolant package with 3 tasks: the counter says 3 tasks and the list shows one package row "3 tasks". |
| **AUD-18-05** | Text controllers in the maintenance done dialog (`maint.dart`) and the rates dialog (`rates.dart`) are not disposed. | Dispose them after the dialog closes. | None | Analyzer clean. Dialogs open and close repeatedly without errors. |
| **BB-06** (from BB-V5) | Static check of ChatGPT's question. In v0.20.1, when a transaction gets no answer in time, the import reports a definitive "Nothing was imported: no answer from the server" or "N record(s) not written". The transaction may still complete on the server later, so the report can be wrong. | Report three distinct outcomes. **Confirmed** lists what was written. **Not confirmed yet** says "may still be saved; check the car before importing again" and keeps listening, reporting the late result in the app's error/notice line. **Failed** says nothing was written by that part. A partial run lists each part's outcome. Re-running the preview is always safe: a part that did land shows as unchanged. | None | Simulated slow transaction (test hook): outcome "not confirmed yet", never "nothing imported". Slow then success: a late notice. Failure: "failed". Two parts, second failing: partial with the first listed as written. |

## Out of scope (Batch D, unchanged)

The following stay in Batch D and wait for their own authorization:
- UX-01 (review strip);
- UX-02 (presentation switch, already approved in principle);
- UX-03.

## Delivery

- **Version:** v0.21.0, branch `batch-c`.
- **Tests:** one regression test per item.
- **Change report:** keeps the Dev, Indep. and Owner columns separate, and lists owner checks as V-23.
- **Verification pack:** goes to Gemini and ChatGPT.
- **Register:** BA-V1…V6 and BB-V1…V5 stay open.
- **Owner choices:** authorize all items, or a subset. BB-06 can also go first on its own as v0.20.2.
