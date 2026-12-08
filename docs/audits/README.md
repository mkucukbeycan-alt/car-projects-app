# MK's Garage audit register

This is the permanent record of independent audits, reviews and decisions. Each finding keeps the ID its author gave it.

**Roles**
- Gemini: independent audit and QA.
- ChatGPT: functional and architectural review.
- Claude: lead developer, who verifies each finding and implements it.
- Mehmet: product owner, who decides.

**Status values**
- **Fixed**: implemented and tested.
- **Approved**: approved, not yet implemented.
- **Proposal**: verified, waiting for a decision.
- **Not a defect**: verified as working as intended; regression test added where useful.
- **Deferred**: accepted; to be done only if a measurable problem appears.
- **Keep**: deliberately unchanged.

## 2026-12-07, v0.9.7 (commit 24206c7), fixes in v0.9.8

Source documents are in [2026-12-07-v0.9.7/](2026-12-07-v0.9.7/):
1. [Gemini audit, part 1](2026-12-07-v0.9.7/01-gemini-audit-part1.md): stages 1–5 and 7, models, persistence, money.
2. [Claude review of part 1](2026-12-07-v0.9.7/02-claude-review-part1.md)
3. [Gemini audit, parts 2–3](2026-12-07-v0.9.7/03-gemini-audit-parts2-3.md): core helpers and screens. Gemini gave no IDs; Claude numbered them S2-*.
4. [Claude review of parts 2–3](2026-12-07-v0.9.7/04-claude-review-parts2-3.md)
5. [ChatGPT findings and verification](2026-12-07-v0.9.7/05-chatgpt-findings-and-verification.md): ARC-01, ARC-02.

Decisions are Mehmet's, from 2026-12-07 at 07:41Z (part 1) and 07:48Z (parts 2–3 and ARC).

| ID | Source | Finding | Claude verdict | Decision | Status | Files | Tests / verification |
|---|---|---|---|---|---|---|---|
| DEF-01 | Gemini 1 | `deleteCar` left the `docs` records behind | Confirmed | Approved, together with RSK-04 | **Fixed** | lib/store.dart, lib/car_files.dart, lib/screens/car_editor.dart | Records are now read from Firestore, not only from what is loaded, and all 9 sub-collections are deleted together with the car. Storage tests are in test/audit_fixes_test.dart. Firestore deletion has no unit test (there is no Firestore fake in the project); manual check: V-1 below. |
| DEF-02 | Gemini 1 | Malformed dates threw in the money maths | Confirmed, unlikely in practice | Approved | **Fixed** | packages/garage_money, lib/calc.dart, lib/plan.dart, car_page, import_page, workshop | `isDay` is strict. Invalid dates are left out of the totals **and listed in red** (car Money tab, import preview, garage running costs). Valid values are unchanged, and Excel-parity tests still pass. Partial dates in notes, jobs and records are untouched. 6 tests. |
| DEF-03 | Gemini 1 | `parseDate(no)!` could crash the Yapılanlar import | Not a defect | Test and document only | **Not a defect** | lib/importer.dart (comment documenting the assumption) | 2 regression tests: `parseDate` never returns null for a number, and a job number over 20000 does not crash the import. |
| DEF-04 | Gemini 1 | Over-budget lines don't count as done in progress | Confirmed; product decision | Approved with Phase 7 (14:49Z) | **Fixed in v0.15.0** | lib/progress.dart, lib/reconcile.dart, lib/screens/reconcile.dart | Progress = planned-work statuses only; budget lines never count; priced lines without planned work are listed for you to add. test/phase7_test.dart. V-16. |
| RSK-01 | Gemini 1 | Re-importing Excel overwrites app edits on imported rows | Confirmed | ADR-2/3 approved (12:50Z), Phase 2 started 13:05Z | **Fixed in v0.10.0** | lib/reimport.dart, lib/store.dart, lib/screens/import_page.dart, import_review.dart | Matching by source key + fingerprint, three-way merge, reviewed preview, nothing deleted unless ticked. test/phase2_test.dart, test/importer_test.dart. V-9, V-10. |
| RSK-02 | Gemini 1 | 4-second commit cap hides late errors | Partly confirmed | Error reporting approved | **Fixed** | lib/sync.dart, lib/store.dart, import_page | Each save reports *confirmed*, *pending* (saved on this device, syncs later) or *failed*. A rejection after 4 s is still reported. 3 tests. |
| RSK-03 | Gemini 1 | TCMB fetch: sequential, no cancel, blocked in the browser | Confirmed | Approved | **Fixed** | lib/screens/rates.dart | Fetches 4 days at a time, has a Cancel button, and the browser version checks once first and then points to Import rates or the phone app. Not testable offline; manual check V-3. |
| RSK-04 | Gemini 1 | Deleting a car left its Storage files | Confirmed | Approved | **Fixed** | lib/car_files.dart, lib/store.dart | Deletes only files in the car's own folder that no other record uses. Library and external links are never touched. Failures are listed and can be retried (Retry button). 5 tests. |
| IMP-01 | Gemini 1 | TL value computed as (TL ÷ rate) × rate | Keep (Excel parity) | Keep unchanged | **Keep** | — | Money tests unchanged. |
| IMP-02 | Gemini 1 | Epistemic fields ready for phase 2 | Agree | No early schema change | **Keep** | — | — |
| S2-H1 | Gemini 2 | Numeric tab navigation | Confirmed: Money › Costs opened Log › Maintenance | Approved | **Fixed** | lib/screens/car_page.dart (`CarSection`), lib/screens/overview.dart | Every overview link now names its destination. "Open questions" opens Notebook and "To do" opens Plan. Manual check V-2. |
| S2-H2 | Gemini 2 | Selected system row colour | Not a defect | Accepted | **Not a defect** | — | — |
| UAT-INV-01 | Mehmet UAT 13:47Z | Parts list showed 750 blank "In stock" parts: the car app's inventory (v0.11.0) used users/{uid}/items, which is the diecast app's collection in the same Firebase project | Confirmed, Claude's bug | Hotfix | **Fixed in v0.12.1** | lib/store.dart (itemsRef → users/{uid}/inventory, diecastRef read only), lib/integrity.dart (diecastCleanup), lib/screens/data_checks.dart | Settings › Data checks › Diecast collection previews anything this app wrote there (car parts → moved, same ids; car-only fields on diecast models → removed; diecast fields incl. note/pb never touched), runs only on tap, logged. test/diecast_cleanup_test.dart. |
| UAT-PROG-01 | Mehmet UAT 15:37Z | Porsche showed "6 of 34 — 18%" though restored and running | Confirmed: every non-dropped wish counted (nice-to-have, future maintenance, duplicates) | Interim v0.15.3 (no %); ADR-11 + weighting by effort decided 15:44Z | **Fixed in v0.18.0** | lib/packages.dart, lib/screens/project.dart, cars/dossier/overview | % only for an owner-defined project; milestones weighted by effort (days); excluded: nice-to-have, dropped, merged, Work done; separate maintenance status line. test/phase7b_test.dart. V-19. |
| UAT-DOC-01 | Mehmet UAT 15:30Z | Library showed 0 although 15 documents were uploaded under the Porsche; two document stores | Confirmed: car docs in garage/{car}/docs, Library counted users/{uid}/library only | ADR-9 approved with Phase 4b (16:02Z) | **Fixed in v0.17.0** (interim v0.15.2) | lib/store.dart, lib/models.dart, lib/integrity.dart, lib/screens/docs.dart, library.dart, data_checks.dart | Library = one store; car Documents = filtered view; same-id copy with preview, undo and a separate remove-old step; counts unique. test/phase4b_test.dart. V-18. |
| UAT-JOB-01 | Mehmet UAT 15:29Z | Same work listed twice in To do (budget line + AI-record item); no packages | Confirmed: Phase 7 "Add as planned work" could only create new items | ADR-10 approved with Phase 5b (15:41Z) | **Fixed in v0.16.0** | lib/packages.dart, lib/screens/wish_review.dart, lib/screens/plan_page.dart, lib/screens/notebook.dart | Linked budget lines no longer listed as tasks; one-level packages; reviewed combine (Merged, kept, undo) / make child / keep both; structural suggestions only. test/phase5b_test.dart. V-17. |
| S2-H3 | Gemini 2 | Replace part closes the old page | Minor; same flow as ARC-02 | Folded into ARC-02 | **Fixed in v0.9.9** | lib/screens/build_sheet.dart | The old page closes only after the replacement is saved. V-7. |
| S2-M1 | Gemini 2 | Text controllers not disposed | Confirmed | Approved | **Fixed** | 10 editor screens | Every editor state, and the line/step helpers, now disposes its controllers. |
| S2-M2 | Gemini 2 | Paste screens re-parse on rebuild | Confirmed, low | Deferred | **Deferred** | — | — |
| S2-M3 | Gemini 2 | Redundant null check | Cosmetic | Deferred | **Deferred** | — | — |
| S2-M4 | Gemini 2 | Maintenance log swallowed errors | Confirmed | Approved, with RSK-02 | **Fixed** | lib/screens/maint.dart | No "Logged" on a rejected save. Offline it says "Logged on this device (syncs when online)", and a late rejection is reported. |
| S2-M5a | Gemini 2 | `parseAmt` formula check | Not a defect | Accepted, with tests | **Not a defect** | — | Regression test (plain, negative, subtraction, decimal comma, malformed). |
| S2-M5b | Gemini 2 | TCMB XML `Unit` | Not a defect | Accepted, with tests | **Not a defect** | — | Regression test with a TCMB-format file that includes JPY Unit 100. |
| S2-U1 | Gemini 2 | TL vs TRY labels | Confirmed | Standardise on TL | **Fixed** | lib/screens/workshop.dart | — |
| S2-U2 | Gemini 2 | Blank page for a deleted car | Confirmed | Approved | **Fixed** | lib/widgets.dart (`DeletedCarPage`), car_page, dossier (+ timeline), spec, docs, showcase | All car screens now say "This car was deleted." |
| S2-U3 | Gemini 2 | Eager long lists | Confirmed, low | Deferred | **Deferred** | — | — |
| ARC-01 | ChatGPT | Build-sheet paste ignores "Not fitted" (and "Ordered") | Confirmed, wider than reported | Approved (Phase 1, 12:50Z) | **Fixed in v0.9.9** | lib/build.dart, lib/store.dart, lib/screens/build_sheet.dart, lib/screens/notebook.dart | `placeFromText` reads every status, negations first, English and Turkish. Unclear text: Fitted, shown in the paste preview, text kept in the note. Existing records unchanged. test/phase1_test.dart, test/build_test.dart. V-6. |
| ARC-02 | ChatGPT | Replace part saves the removal before the new part, so a cancel leaves it removed | Confirmed | Approved (Phase 1, 12:50Z) | **Fixed in v0.9.9** | lib/screens/build_sheet.dart, lib/store.dart (`replaceBuild`) | Editor first; old + new saved in one batch on Save; cancel writes nothing; dates start unknown; confidence from the old record; log after the batch. test/phase1_test.dart. V-7. |
| UAT-T1 | Mehmet (UAT) | Gallery thumbnails show the wrong photo after a bulk upload | Confirmed; display only, stored files are correct | Fix after finding the cause | **Fixed** | lib/net_photo.dart | Cause reproduced in a browser build: a grid spot reused for another photo kept its old `<img>`. Fix: images keyed by URL. Before/after screenshots: designs/thumb-defect-*.png. Widget test added. |

### Manual verification steps for Gemini and ChatGPT

- **V-1 (DEF-01, RSK-04):** Create a test car. Add a cost, a document, a photo, a note and a spec sheet picture to it. Delete the car. Expected:
  - In Firebase, `users/{uid}/garage/{car}` has no sub-collections left.
  - `users/{uid}/cars/{car}/` in Storage is empty, **except** files a library item still uses (documents copied to the Library in Phase 4b keep their files in the car folder; updated for ARC-12, v0.19.0).
  - Library files are still there; library items of the car lose the car link and show "was on <car> (deleted)".
  - Offline (updated for ARC-05, v0.19.0): the message says the deletion has not reached the server and **all** files are kept; Settings › Data checks › Past runs › *Files of the deleted car* › Clean up files removes them once online.
- **V-2 (S2-H1):** On a car's Overview, tap each link and check where it lands:
  - Money › Costs opens Money › Costs.
  - Latest jobs › All opens Log › Jobs.
  - Maintenance › All opens Log › Maintenance.
  - To do opens Log › Plan.
  - Open questions opens Log › Notebook.
- **V-3 (RSK-03):**
  - In the browser, Settings › Fetch from TCMB gives the Import rates guidance at once.
  - On the phone, the fetch reads 4 days at a time, and Cancel stops it.
- **V-4 (DEF-02):** Change a cost's stored date to `2025-05` in Firestore. Expected: the Money tab lists it in red as an invalid date, and the totals exclude it.
- **V-5 (UAT-T1):** Upload 6 or more photos at once. Expected: each thumbnail matches the photo it opens, during the upload and after it. Also open the Porsche gallery with the 12 photos uploaded before the fix: each thumbnail must match its photo.
- **V-6 (ARC-01):** Build sheet › Paste table with a Status column holding: Fitted, Not fitted, Ordered, Planned, Spare, takılı değil, see photo. Expected: the preview shows the matching status for each and warns that 1 row (see photo) is unclear. After adding, "Not fitted" is not counted as installed.
- **V-7 (ARC-02):** On a fitted part, tap Replace, pick a fate, then leave the editor without saving. Expected: the old part is unchanged and still fitted, and no change is logged. Repeat and Save. Expected: old part off the car with that fate, new part fitted, both at once, one change entry; the removal and installation dates are what you entered (or not known).
- **V-8 (Phase 1 search):** Search "Mega". Expected: both Mega fuse purchases (Costs, with the car and date), and opening one opens the cost.
- **V-9 (RSK-01, Phase 2):** Settings › Import Excel, pick the 997 workbook and choose the Porsche. Before importing, the preview lists what would change. Expected for an unchanged file: 0 new, 0 to review apart from differences that are really there (for example links or names you changed in the app, listed side by side). Leave everything on Later and import: nothing in the app changes. Then change one amount in a copy of the workbook and import it: only that value is listed under "Updated from Excel".
- **V-10 (Phase 2 migration):** Settings › Data checks. Links: expected "Every link points at a record that exists" or a list. Re-import protection: shows how many records would get keys; tap Add, then Undo under Past runs; the counts come back.
- **V-11 (Phase 3, Mega fuse):** Garage › Parts › Purchases not linked. Find "Mega fuse 175A" (31.10.2024, $10.53), then Make parts: 2. Open #1, Fit to a car position, and choose the Mustang and a position. Expected: #1 is Fitted on the Mustang and #2 is In stock. Both show the purchase with a $5.27 share. The Mustang's Money totals are unchanged.
- **V-12 (Phase 3 copy):** Garage › Parts › "spare parts from the old list" › Copy. Expected: the same parts appear in the inventory, and nothing else changes. Then Settings › Data checks › Past runs › Undo removes the copies again. Updated for ARC-07 (v0.19.0): a copy fitted, moved or linked since the copy stays and is listed; the run reads "partly undone (N kept)".
- **V-13 (Phase 4):** Upload a phone photo taken on an earlier day. Expected: the photo page says "Taken <that day>", with the upload date beside it. Then tag the steering wheel and the dashboard on one interior photo, with purpose After and "Purpose for this part: Before" for the dashboard. Expected: Before & after shows the photo as After for the steering wheel and as Before for the dashboard.
- **V-14 (Phase 5):** Re-import Proje_997_Cabrio.xlsx. Expected: the preview lists "planned" for the Bakım_Planı rows (no baseline yet); after accepting, Maintenance › Year grid shows the green years and ticks as in the workbook. Then Maintenance › Review records: the oil top-up from the wishlist is offered (not moved); "Record as Work done…" with year 2025 creates a Work done record and the wish shows Done. An older tick offered as "Probably the same service" links to the Yapılanlar job; Moved › Undo restores it.
- **V-15 (Phase 6):** On the 997, edit the spec line Drive (AWD → RWD): Parts → tick the front differential, front drive shafts and transfer records; Evidence → pick the option codes document already in Documents. Expected: Factory vs now shows the three records under RWD (tap opens each) and the document (tap opens it), with nothing uploaded. Upload a new spec sheet in the editor: it appears in Documents › Technical and under Factory papers.
- **V-16 (Phase 7):** Settings › Data checks › Reconciliation report › 997 › pick Proje_997_Cabrio.xlsx. Expected: counts per sheet (Imported / Transformed / Conflicting / Omitted / App only); Bakım_Planı rows show `planned` as conflicting with "no import baseline yet" until re-imported; the copy button gives a Markdown report. ~~The dossier progress reads "N of M planned jobs completed" from wishlist statuses only~~ (superseded by ADR-11 / V-19: no percentage without an owner-defined project); a budget line listed under "Priced work not in planned work" can be added as planned work.
- **V-17 (Phase 5b):** see docs/audits/2026-12-07-v0.16.0-phase5b-change-report.md §6: AOS pair combined and undone; coolant tasks put in a package; To do lists linked budget lines on their item only.
- **V-18 (Phase 4b):** see docs/audits/2026-12-07-v0.17.0-phase4b-change-report.md §5: copy the Porsche documents, Documents page unchanged, Library shows them once, undo and copy again, remove old. Updated for ARC-07/13 (v0.19.0): undo keeps copies edited, linked to another car or used as evidence (listed); a second copy never overwrites (clashes listed); Remove old keeps old records that differ from their copy (listed).
- **V-19 (Phase 7b):** see docs/audits/2026-12-07-v0.18.0-phase7b-change-report.md §5: Mustang project from the six milestones (44 days); V6 done → 68%; Porsche shows no %.
- **V-21 (Batch B):** see docs/audits/2026-12-07-v0.20.0-batch-b-change-report.md, "How to verify": settings kept on an unchanged workbook, links at risk asked, stale preview row left out, candidates picked.
- **V-22 (Batch B corrections):** see docs/audits/2026-12-07-v0.20.1-batch-b-corrections-change-report.md, "How to verify": stale setting not overwritten, per-row candidate picks, app job-line link kept, offline import writes nothing, link removal needs its own tick.
- **V-24 (Batch D):** see docs/audits/2026-12-07-v0.22.0-batch-d-change-report.md, "How to verify": no logo on the drawings, photo switch and notebook entry, warning before presenting and photo absent from presentation, review card with one-tap filtered lists; plus steps 5–7 in docs/audits/2026-12-07-v0.22.1-batch-d-corrections-change-report.md (BD-01…03).
- **V-23 (Batch C):** see docs/audits/2026-12-07-v0.21.0-batch-c-change-report.md, "How to verify": done dialog dates and km, project progress unchanged by outside items, Combined from links, change date cleared, notes once, task counts, dialogs, import outcomes; plus steps 9–11 in docs/audits/2026-12-07-v0.21.1-batch-c-corrections-change-report.md (BC-01…03).
- **V-25 (v0.22.2 corrective):** see docs/audits/2026-12-07-v0.22.2-corrective-change-report.md, "How to verify": strict links offline, maintenance Done offline, interrupted deletion Finish/Cancel, same row imported on two devices, offline undo refused.
- **V-20 (Batch A):** see docs/audits/2026-12-07-v0.19.0-batch-a-change-report.md, "How to verify": combine undo after an edit, maintenance undo after adding km, partly undone copy, offline car deletion keeps files, re-import guard names what uses a row.

## 2026-12-07, v0.18.0 (commit eabde36): AI board audit, Batch A in v0.19.0

Source documents are in [2026-12-07-v0.18.0/](2026-12-07-v0.18.0/):
1. [Gemini independent technical audit](2026-12-07-v0.18.0/01-gemini-technical-audit.md): AUD-18-01…06 and Gemini's view of ARC-03…15 and UX-01/02.
2. [ChatGPT board audit](2026-12-07-v0.18.0/02-chatgpt-board-audit.md): ARC-03…15, UX-01, UX-02.
3. [Claude verification](2026-12-07-v0.18.0/03-claude-verification.md): evidence, verdict and proposal per finding, grouped into batches A–D.
4. [Batch A brief](2026-12-07-v0.18.0/04-batch-a-brief.md): Mehmet's approval of Batch A, 17:24Z.
5. [Gemini verification of Batch A](2026-12-07-v0.18.0/05-gemini-batch-a-verification.md), 17:51Z: all nine verified by static review of v0.19.0 (`1cb8de0`) with an emulator caveat; emulator/disposable-project run and owner V-20 still to do.
6. [Batch B brief](2026-12-07-v0.18.0/06-batch-b-brief.md) (Gemini, accepted by ChatGPT; Mehmet 17:53Z). Batch B delivered in v0.20.0: [change report](2026-12-07-v0.20.0-batch-b-change-report.md).
7. [Gemini verification of Batch B](2026-12-07-v0.18.0/07-gemini-batch-b-verification.md) (v0.20.0).
8. [Gemini supplementary verification of Batch B](2026-12-07-v0.18.0/08-gemini-batch-b-supplementary-verification.md): BB-01…BB-05.
9. [Board decision on Batch B](2026-12-07-v0.18.0/09-board-decision-batch-b.md) (Mehmet, 18:08Z). Corrections in v0.20.1: [change report](2026-12-07-v0.20.1-batch-b-corrections-change-report.md).
10. [Gemini verification of the Batch B corrections](2026-12-07-v0.18.0/10-gemini-batch-b-corrections-verification.md) (v0.20.1).
11. [ChatGPT acceptance of the Batch B corrections](2026-12-07-v0.18.0/11-chatgpt-batch-b-corrections-acceptance.md) (18:27Z).
12. [Batch C proposal](2026-12-07-v0.18.0/12-batch-c-proposal.md). Authorised by Mehmet 18:30Z.
13. [Gemini Batch C implementation & verification brief](2026-12-07-v0.18.0/13-gemini-batch-c-brief.md).
14. [ChatGPT acceptance of the Batch C specification](2026-12-07-v0.18.0/14-chatgpt-batch-c-acceptance.md) (18:33Z), with the ARC-10 and BB-06 clarifications. Delivered in v0.21.0: [change report](2026-12-07-v0.21.0-batch-c-change-report.md).
15. [Gemini verification of Batch C](2026-12-07-v0.18.0/15-gemini-batch-c-verification.md) (v0.21.0).
16. [ChatGPT review of Batch C](2026-12-07-v0.18.0/16-chatgpt-batch-c-review.md) (18:45Z): BC-01…BC-03. Corrections in v0.21.1: [change report](2026-12-07-v0.21.1-batch-c-corrections-change-report.md).
17. [Gemini verification of the Batch C corrections](2026-12-07-v0.18.0/17-gemini-batch-c-corrections-verification.md) (v0.21.1): BC-01…03 verified, BC-03 with emulator caveat.
18. [ChatGPT acceptance of the Batch C corrections](2026-12-07-v0.18.0/18-chatgpt-batch-c-corrections-acceptance.md) (19:04Z): Batch C development cycle closed (PR 55 merged 19:02Z). BA-V1…V6, BB-V1…V5 and all eleven V-23 steps stay open. Batch D (UX-01…03) authorised.
19. [ChatGPT Batch D specification](2026-12-07-v0.18.0/19-chatgpt-batch-d-specification.md) (posted 19:27Z): **governing Batch D specification**. Received after v0.22.0 was built.
20. [Gemini verification of Batch D](2026-12-07-v0.18.0/20-gemini-batch-d-verification.md) (v0.22.0): UX-01…03 verified statically, pending the spec comparison.
21. [ChatGPT review of Batch D](2026-12-07-v0.18.0/21-chatgpt-batch-d-review.md) (19:26Z): accepted in principle; BD-01…03. Corrections in v0.22.1: [change report](2026-12-07-v0.22.1-batch-d-corrections-change-report.md). Consolidated [stabilization acceptance checklist](stabilization-acceptance-checklist.md).
22. [Gemini verification of the Batch D corrections](2026-12-07-v0.18.0/22-gemini-batch-d-corrections-verification.md) (v0.22.1): BD-01, BD-02 verified; BD-03 verified with emulator caveat.
23. [ChatGPT acceptance of the Batch D corrections and stabilization development closure](2026-12-07-v0.18.0/23-chatgpt-stabilization-closure.md) (19:35Z): Batches A–D accepted at the architectural and source-review level, subject to their documented integration limitations. **v0.22.1 (commit 5626d32) is the stabilization baseline.** Development freeze: no Batch E or new features; only confirmed defects found in integration verification or owner UAT justify corrective releases; the AI assistant stays deferred. Integration verification and owner acceptance are **not** complete. Plan: [integration-verification-plan.md](integration-verification-plan.md).
24. [ChatGPT approval of the integration verification plan](2026-12-07-v0.18.0/24-chatgpt-integration-plan-approval.md) (19:42Z), with clarifications for BA-V2/3/4/5, BB-V2/3/5, owner UAT and reconciliation; [Gemini's review of the plan](2026-12-07-v0.18.0/25-gemini-integration-plan-review.md). Owner started Track T 19:37Z.
25. **Track T run** (Claude, Dev only, 20:15Z): [evidence](verification/v0.22.1/README.md) on the Firestore emulator with two independent clients, `lib/` unchanged. Five defects documented before any fix: [IV-01…IV-05](verification/v0.22.1/defects.md). [Owner checklist](owner-uat-checklist-v0.22.1.md). Product direction update from the owner (not an authorisation): [PRODUCT_VISION_2026-12-07](../PRODUCT_VISION_2026-12-07.md).

26. [Gemini's independent audit of Track T](2026-12-07-v0.18.0/26-gemini-track-t-verification.md): IV-01…IV-05 confirmed; copy interruption a gap.
27. [ChatGPT board decision on Track T](2026-12-07-v0.18.0/27-chatgpt-track-t-decision.md) (20:19Z): correct all five in one release v0.22.2, subject to the owner; `xlkeys` recommended as a freeze exception; BA-V5 partly verified (diecast execution and real Storage outstanding); technical and usability acceptance tracked separately. Proposal: [v0.22.2-corrective-proposal.md](v0.22.2-corrective-proposal.md), awaiting board review and owner authorisation.

28. [Gemini's review of the v0.22.2 proposal](2026-12-07-v0.18.0/28-gemini-v0222-proposal-review.md).
29. [ChatGPT board approval of the v0.22.2 specification](2026-12-07-v0.18.0/29-chatgpt-v0222-approval.md) (20:26Z), after the owner's authorisation (20:23Z, strict offline links). Conditions: fresh protection and validation on resume, live-mark check in the final transaction, expiry/cancel/slow-run tests, outcome semantics, claim rules (surviving members, renumbering, separate rows, unclaimed records, interrupted imports), strict linking that keeps typed entries, the manual single-delete limitation stated, RSK-KUR-01 separate from D3, technical and usability acceptance separate.
30. **v0.22.2 corrective release** (Claude, Dev only): [change report](2026-12-07-v0.22.2-corrective-change-report.md), [evidence](verification/v0.22.2/README.md). 312 tests; 22 emulator scenarios pass, incl. the diecast app's own code and the Storage emulator (BA-V5 remainder). Independent review and owner acceptance (V-25) open.

**RSK-KUR-01** (recorded separately, 20:19Z): restoring an older diecast backup replaces the shared `meta/kur` rate table, removing rate days added since; the car app then uses the latest earlier rate for those days. Reproduced by running the diecast app's own importer on the emulator (BAV5dc, v0.22.2 evidence: 2 rows → 1). Not changed in v0.22.2. Status: open, owner decision (kept separate from D3).

**RSK-KUR-01 update (2026-12-08):** owner decision 06:05Z–06:08Z: MK's Garage gets its own rate table and is treated as independent of the diecast app; data first, separate Firebase project later. Step 1 built in **v0.22.4** ([report](2026-12-08-v0.22.4-own-rates.md)): own table `rates/fx`, settings `garageSettings/main`, TCMB "Add missing days", per-car comparison before a tapped, logged, reversible switch; diecast cleanup tool removed. Dev: unit tests + emulator OWN pass; Indep. open; Owner open (V-26). Closes D3 as "(b) separate" once the owner switches. Step 2: [proposal](../architecture/2026-12-08-separate-firebase-project-proposal.md), not authorised.

**Integration defects (found 20:15Z; corrected in v0.22.2, the one authorised corrective release):**

| ID | Item | Defect | Severity | Proposed correction | Status |
|---|---|---|---|---|---|
| IV-01 | BA-V4 / BB-V3 | Re-import deletes a purchase linked on another device after the server check | Medium | two-step delete with `deleting` mark; link actions refuse marked targets | confirmed (Gemini 26); fixed v0.22.2 (protected deletion); Dev: test + emulator BAV4, V22live, V22expire pass; Indep. open; Owner open |
| IV-02 | BB-V2 | Same new row imported on two devices at once becomes two records | Medium | per-key claim document in the write transaction | confirmed (Gemini 26); fixed v0.22.2 (`xlkeys` claims); Dev: test + emulator BBV2, BBV2x5 pass; Indep. open; Owner open |
| IV-03 | BA-V3 | Interrupted car deletion reported "not deleted" though partly deleted; no run log | Low | log first, per-batch status, "stopped part way" message | confirmed (Gemini 26); fixed v0.22.2 (logged car delete, partial outcome, Finish deleting); Dev: test + emulator BAV3del pass; Indep. open; Owner open |
| IV-04 | BA-V1 (ARC-04) | Offline maintenance undo deletes a Work done record edited on another device | Medium | undo in a server-reading transaction; refuse offline | confirmed (Gemini 26); fixed v0.22.2 (protected undo, refused offline); Dev: test + emulator BAV1maint pass; Indep. open; Owner open |
| IV-05 | BA-V2 (ARC-07) | Offline copy undo deletes a library copy set as evidence on another device | Low–Medium | server read at start + per-copy transaction; refuse offline | confirmed (Gemini 26); fixed v0.22.2 (protected undo, server read, refused offline); Dev: test + emulator BAV2, V22chunk pass; Indep. open; Owner open |

Owner decisions, 17:24Z:
- Margin and interest on re-import: the app's value wins. Batch B.
- "Leave out of presentation" switch on photos: yes. Batch D.
- Library documents of a deleted car: to be decided later. Until then they stay in the Library and record the deleted car.

Status columns: **Dev** = developer-fixed; **Indep.** = independently verified (Gemini); **Owner** = owner-accepted (Mehmet). Only the developer column can be filled by Claude.

| ID | Source | Finding | Claude verdict | Decision | Dev | Indep. | Owner | Files | Tests / verification |
|---|---|---|---|---|---|---|---|---|---|
| ARC-03 | ChatGPT, Gemini | Undo of a combine overwrites later edits | Confirmed | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/packages.dart, lib/store.dart, lib/screens/wish_review.dart | test/batch_a_test.dart (6), V-20 |
| ARC-04 | ChatGPT, Gemini | Maintenance undo deletes an enriched Work done record | Confirmed | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/review.dart, lib/store.dart, lib/screens/maint_review.dart | batch_a (4), V-20 |
| ARC-05 | ChatGPT, Gemini | Car files removed while the deletion is pending | Confirmed | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/store.dart, lib/car_files.dart, lib/screens/car_editor.dart, lib/screens/data_checks.dart | batch_a (5), V-1, V-20 |
| ARC-06 | ChatGPT, Gemini | Maintenance exclusion in progress not central | Partly: ADR wording | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | docs/architecture/adr.md | test/batch_c_test.dart (2), V-23 |
| ARC-07 | ChatGPT, Gemini | Copy undo ignores later changes | Confirmed | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/store.dart, lib/screens/data_checks.dart | batch_a (3), V-12, V-18 |
| ARC-08 | ChatGPT, Gemini | Multi-batch runs; `done` written while pending | Confirmed | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/store.dart, lib/integrity.dart, lib/screens/data_checks.dart | batch_a (4) |
| ARC-09 | ChatGPT, Gemini | Re-import overwrites margin/interest; job lines all-or-nothing | Confirmed | App wins (17:24Z); Batch B approved 17:53Z (three-way for faiz/margin/stopaj, owner confirms) | **v0.20.0**, corrected v0.20.1 | verified (static); conditionally accepted, see BB-01…05 | open | lib/reimport.dart, lib/store.dart, lib/screens/import_review.dart | test/batch_b_test.dart (8), V-21 |
| BB-01 | Gemini (supplementary), board 18:08Z | Settings applied from a plan worked out again at apply time, not the one reviewed | Confirmed | Fix approved | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open | lib/reimport.dart, lib/store.dart, lib/screens/import_page.dart | test/batch_b_corrections_test.dart (4), V-22 |
| BB-02 | Gemini (supplementary), board 18:08Z | Candidate picks by record id, not by row; no one-to-one rule | Confirmed | Fix approved | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open | lib/reimport.dart, lib/screens/import_review.dart | batch_b_corrections (6), V-22 |
| BB-03 | ChatGPT; Gemini "not a defect"; board 18:08Z | App-kept job-line link redirected by an ambiguous-row pick | **Confirmed by the requested test**: on v0.20.0 it failed (Expected ['A'], Actual ['B']); on v0.20.1 it passes (evidence kept at ChatGPT's request) | Test required; fixed because it failed | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open | lib/reimport.dart | batch_b_corrections (2), V-22 |
| BB-04 | Gemini (supplementary), board 18:08Z | Apply-time checks on the device copy; no protection between check and write | Confirmed | Fix approved | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture, with documented integration limits) | open | lib/store.dart | batch_b_corrections (5), V-22 |
| BB-05 | Gemini (supplementary), board 18:08Z | Link removal accepted with "Take Excel" alone | Partly confirmed | Separate acknowledgment, no per-link module | **v0.20.1** | verified (Gemini, source level; emulator caveat); accepted (ChatGPT, architecture) | open | lib/reimport.dart, lib/screens/import_review.dart | batch_b_corrections (3), V-22 |
| ARC-10 | ChatGPT, Gemini | Maintenance quick log date precision, km prefill | Confirmed | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z); see BC-01 | open | lib/screens/maint.dart, lib/plan.dart | batch_c (4), V-23 |
| ARC-11 | ChatGPT, Gemini | Re-import deletion guard misses newer links | Confirmed | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/reimport.dart, lib/store.dart, lib/screens/import_review.dart | batch_a (2), V-20 |
| ARC-12 | ChatGPT, Gemini | Shared-file protection uses loaded records | Partly | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/store.dart | batch_a (ARC-05 group) |
| ARC-13 | ChatGPT, Gemini | Stale copy preview can overwrite; Remove old unchecked | Partly | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | lib/store.dart, lib/screens/data_checks.dart | batch_a (3), V-18 |
| ARC-14 | ChatGPT, Gemini | Combine moves one budget/job; hierarchy depth | Partly | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | lib/packages.dart, lib/screens/notebook.dart, docs/architecture/adr.md | batch_c (2), V-23 |
| ARC-15 | ChatGPT, Gemini | Ambiguous source match; stale import plan | Confirmed | Batch B approved 17:53Z (skip blocks dependents, unrelated rows proceed) | **v0.20.0**, corrected v0.20.1 | verified (static); conditionally accepted, see BB-01…05 | open | lib/reimport.dart, lib/store.dart, lib/screens/import_page.dart, lib/screens/import_review.dart | test/batch_b_test.dart (6), V-21 |
| AUD-18-01 | Gemini | jobTotal currency ternary | Not live (cars are USD/EUR) | Batch A approved | **v0.19.0** | verified (static); conditionally accepted, see BA-V1…V6 | open | packages/garage_money, lib/screens/jobs.dart | batch_a (1) |
| AUD-18-02 | Gemini | Spec editor keeps a stale change date | Confirmed, minor | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | lib/models.dart, lib/screens/spec.dart | batch_c (1), V-23 |
| AUD-18-03 | Gemini | Multi-system note listed under each system | Confirmed | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | lib/systems.dart, lib/screens/notebook.dart | batch_c (1), V-23 |
| AUD-18-04/06 | Gemini | Package tile duplication; must-do count | Partly | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z); see BC-02 | open | lib/packages.dart, lib/screens/plan_page.dart, lib/screens/notebook.dart | batch_c (1), phase5b (1), V-23 |
| AUD-18-05 | Gemini | Dialog controllers not disposed | Confirmed, low | Batch C authorised 18:30Z | **v0.21.0** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | lib/widgets.dart, lib/screens/maint.dart, lib/screens/rates.dart | batch_c (2), V-23 |
| BB-06 | Claude (static check of BB-V5), ChatGPT 18:27Z | Import reported a definitive "nothing imported" / "not written" after a local timeout | Confirmed | Batch C authorised 18:30Z (clarified 18:33Z) | **v0.21.0** | verified (Gemini, static, emulator/restart caveat); accepted (ChatGPT, 19:04Z); see BC-03 | open | lib/store.dart, lib/screens/import_page.dart, lib/screens/cars.dart | batch_c (5), V-23 |
| BC-01 | ChatGPT 18:45Z | Undated service events not signalled; not reachable from the maintenance item | Confirmed | Correct within scope; accepted 19:04Z | **v0.21.1** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | lib/plan.dart, lib/screens/maint.dart | test/batch_c_corrections_test.dart (3), V-23 |
| BC-02 | ChatGPT 18:45Z | Package row counted dropped tasks, counters did not | Confirmed | Correct within scope; accepted 19:04Z | **v0.21.1** | verified (Gemini, static); accepted (ChatGPT, 19:04Z) | open | lib/packages.dart | batch_c_corrections (1), V-23 |
| BC-03 | ChatGPT 18:45Z | Car part saved, records refused or unanswered: reported as not saved / without the saved part | Confirmed | Correct within scope; accepted 19:04Z | **v0.21.1** | verified (Gemini, static (emulator caveat)); accepted (ChatGPT, 19:04Z) | open | lib/store.dart, lib/screens/import_page.dart | batch_c_corrections (4), V-23 |
| UX-01 | ChatGPT, Gemini | Car-scoped review entry points | Improvement | Batch D authorised 19:04Z; accepted in principle 19:26Z | **v0.22.0**; BD-01 v0.22.1 | verified (Gemini, static); accepted (ChatGPT, 19:35Z); see BD-01 | open | lib/reconcile.dart, lib/screens/review_strip.dart, lib/screens/dossier.dart, lib/screens/inventory.dart, lib/widgets.dart | test/batch_d_test.dart (4), V-24 |
| UX-02 | ChatGPT, Gemini | Presentation content boundary | Partly | Switch approved (17:24Z); Batch D authorised 19:04Z; accepted in principle 19:26Z | **v0.22.0**; BD-02/03 v0.22.1 | verified (Gemini, static); accepted (ChatGPT, 19:35Z); see BD-02, BD-03 | open | lib/models.dart, lib/screens/build_sheet.dart, lib/screens/showcase.dart, lib/screens/dossier.dart | batch_d (9), V-24 |
| UX-03 | ChatGPT 19:04Z; spec [19](2026-12-07-v0.18.0/19-chatgpt-batch-d-specification.md) | Manufacturer logo drawn on the vehicle illustration | Improvement | Batch D authorised 19:04Z: remove from drawings, keep on information cards | **v0.22.0** | verified (Gemini, static); accepted (ChatGPT, 19:26Z) | open | lib/bay_picture.dart | batch_d (3), V-24 |
| BD-01 | ChatGPT 19:26Z | Unlinked purchases filtered by car title; two cars with the same title mix | Confirmed | Correct within scope; accepted 19:35Z | **v0.22.1** | verified (Gemini, static); accepted (ChatGPT, 19:35Z) | open | lib/screens/inventory.dart, lib/widgets.dart, lib/screens/review_strip.dart | test/batch_d_corrections_test.dart (2), V-24 |
| BD-02 | ChatGPT 19:26Z | Warning must separate the plate/VIN fields (never shown) from photo/title content (not redacted) | Confirmed (wording) | Correct within scope; accepted 19:35Z | **v0.22.1** | verified (Gemini, static); accepted (ChatGPT, 19:35Z) | open | lib/screens/showcase.dart | batch_d_corrections (1), V-24 |
| BD-03 | ChatGPT 19:26Z | An unrelated photo edit wrote back an older leaveOut | Confirmed (whole-record set from the page's copy) | Correct within scope; accepted 19:35Z, subject to integration verification | **v0.22.1** | verified (Gemini, static; emulator caveat); accepted (ChatGPT, 19:35Z), integration open | open | lib/store.dart, lib/screens/build_sheet.dart | batch_d_corrections (4), V-24 |

**Board decision on Batch A (Mehmet, 17:51Z):** ChatGPT accepts the implementation; Gemini verified all nine statically. Batch A is **conditionally accepted**. These requirements stay **open** until independently verified (they may be checked together with Batch B):

| Open item | Covers | Status |
|---|---|---|
| BA-V1 | Firestore emulator or disposable-project integration run of the Batch A scenarios | Dev: emulator run 20:15Z — ARC-03 pass; ARC-04 pass online, **fails offline (IV-04)**. Indep. open |
| BA-V2 | ARC-07: safe undo of older runs whose original snapshot cannot be reliably reconstructed | Dev: emulator — uncertain copies kept and reported; **evidence set on another device while offline is lost (IV-05)**. Indep. open |
| BA-V3 | ARC-08: safe recovery of incomplete update and deletion runs | Dev: emulator — update run pass; deletion recovers but **mis-reported, no log (IV-03)**; offline deletion pass; interrupted copy not reproducible without a hook (gap). Indep. open |
| BA-V4 | ARC-11: concurrent creation of a reference while a deletion is applied | Dev: emulator — **defect IV-01** (link made after the server check is deleted). Indep. open |
| BA-V5 | Full cross-application isolation (car app vs diecast app collections) | Dev: static both repos + emulator — no unintended overlap; `meta/kur` shared on purpose, `items` cleanup owner-only ([BA-V5-isolation](verification/v0.22.1/BA-V5-isolation.md)). Indep. open |
| BA-V6 | Owner acceptance checks V-20 | open |

**Board decision on Batch B (Mehmet, 18:08Z):** Batch B stays conditionally accepted pending BB-01…BB-05 (delivered in v0.20.1, held for independent review). These Batch B integration checks stay **open**, together with BA-V1…V6:

| Open item | Covers | Status |
|---|---|---|
| BB-V1 | Firestore emulator or disposable-project run of the Batch B and v0.20.1 import scenarios (transactions with real isolation) | Dev: emulator — pass. Indep. open |
| BB-V2 | New row whose source key is created between the server read and the write (queries cannot run in a transaction) | Dev: emulator — **defect IV-02** (duplicates 16 of 24). Indep. open |
| BB-V3 | Link created between the server read and a chosen delete (with BA-V4) | Dev: emulator — **defect IV-01** (with BA-V4). Indep. open |
| BB-V4 | Owner acceptance checks V-21 and V-22 | open |
| BB-V5 | A transaction that times out on the device but completes on the server must not be reported as a definitive "nothing imported" / "not written"; pending, confirmed, partial and failed must stay distinguishable (ChatGPT 18:27Z). Claude's static check: v0.20.1 does report a definitive "Nothing was imported" / "N record(s) not written" after a local timeout (lib/store.dart applyImport). Fix proposed as BB-06 in the Batch C proposal | Dev: emulator — pass (late settlement reported, notice, no duplicate after restart). Indep. open |

**Board acceptance of Batch B corrections (18:27Z):** Gemini verified BB-01…BB-05 at source level ([10](2026-12-07-v0.18.0/10-gemini-batch-b-corrections-verification.md)); ChatGPT accepted them architecturally and functionally ([11](2026-12-07-v0.18.0/11-chatgpt-batch-b-corrections-acceptance.md)). Integration verification (BA-V1…V6, BB-V1…V5) and owner acceptance (V-20, V-21, V-22) stay open. Until then: no concurrent imports and no destructive reconciliation against production data. PR 52 merged by Mehmet 18:25Z (a851a4f).

Earlier findings (DEF-01, RSK-01/02/04 and the UAT items) stay "Fixed" by the developer. As ChatGPT §4 asks, they are not independently closed until Gemini verifies them against v0.19.0.
