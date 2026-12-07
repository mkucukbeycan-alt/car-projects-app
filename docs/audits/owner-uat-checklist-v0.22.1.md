# Owner acceptance checklist (Mehmet), v0.22.1

What this is: the owner checks V-20 … V-24, regrouped as the board asked on 19:42Z ([24](2026-12-07-v0.18.0/24-chatgpt-integration-plan-approval.md)). Session A only **looks** at the real cars. Session B changes only **test cars**. Everything offline, two-device or destructive has moved to the emulator and was run by Claude ([evidence](verification/v0.22.1/README.md)); it is listed at the end so you can see where each step went.

**Known defects found on the emulator** ([defects.md](verification/v0.22.1/defects.md), IV-01 … IV-05) only appear with two devices at the same moment or an offline device. Until they are decided: use one device at a time, stay online when you undo or import.

## Before you start (prerequisites)

1. Settings shows version **0.22.1** (phone: update in the app; web: Ctrl+Shift+R).
2. Online, one device only.
3. For Session B: a **copy** of `Proje_997_Cabrio.xlsx` named e.g. `UAT_997_copy.xlsx` (never the original).
4. Evidence: for every step, one screenshot, and in the table write **Pass** / **Fail** + one line. Send the table (and screenshots) back in this thread.

| Step | Pass/Fail | Note |
|---|---|---|
| A1 | | |
| … | | |

---

## Session A — real cars, look only (about 15 min)

Do not press Save, Done, Combine or any tick in this session. Cancel or Back out of every dialog.

| # | Check (ID) | Action | Expected | Evidence |
|---|---|---|---|---|
| A1 | V-24 1 (UX-03) | Open Garage home | Cars shown as body-style drawings have **no maker logo** on the door; the plaque under each car still has the logo. Open a dossier: the header still shows the logo | Screenshot of the garage |
| A2 | V-24 4 (UX-01) | Mustang › dossier | A card **"To review on this car"** with counts (e.g. purchases not linked). Tap *Purchases not linked* | The list opens showing **only Mustang** purchases, one chip picked. Back out without changing anything | Screenshot of card and list |
| A3 | V-24 4 | Porsche › dossier › To review | *Older maintenance ticks* opens Review records | Screenshot |
| A4 | V-24 6 (BD-02) | Porsche › dossier › **Present** | A dialog "Before you present" that separates *plate and VIN fields … never displayed* from *information inside a photo or title is not automatically redacted*. Press **Cancel** | Screenshot of the dialog |
| A5 | V-23 3 (ARC-14) | Porsche › Wishlist › the surviving AOS item | Shows "Combined from AOS Yenileme" with its budget line (tap opens it) and its Work done record if any; budget totals unchanged. Back out | Screenshot |
| A6 | V-23 5 (AUD-18-03) | Search "Electrical" | A note filed under Engine + Electrical appears **once**, with "also Electrical" | Screenshot |
| A7 | V-23 6 (AUD-18-04/06) | Porsche › Plan | Heading "Must-do tasks"; the coolant package row says "N tasks · K done" as on the wishlist | Screenshot |
| A8 | V-23 7 (AUD-18-05) | Maintenance › an item › Done › **Cancel**; the rates screen › Add a rate › **Cancel**; repeat 5 times | No error message, nothing saved | Note "no error" |

## Session B — test cars only (about 40 min)

### B0. Set up (do once)

1. Garage › Park a car › name **UAT 997**, currency USD.
2. UAT 997 car page › the import button (**Import Excel into this car**) › `UAT_997_copy.xlsx` › Import. Expected: costs, budget, maintenance and Work done appear. (This adds no rates for days already saved.)
3. Add one photo to UAT 997 (any picture, e.g. of a tyre).

Do **not** run "Documents into the library" on a test car (documents copied there would stay in the library after the test car is deleted).

| # | Check (ID) | Action | Expected | Evidence |
|---|---|---|---|---|
| B1 | V-20 1 (ARC-03) | Wishlist: combine two items. Edit the surviving item's note. Undo the combine | The undo dialog lists *Note*; leave it unticked. Both items return; the new note is still there | Screenshots: dialog, result |
| B2 | V-20 2 (ARC-04) | Maintenance › Review: move a tick to Work done. Open that Work done record, add km, Save. Undo the move | Message says the record was **kept (km changed)**; the tick is back | Screenshot of the message |
| B3 | V-20 5 (ARC-11) | Costs › a purchase › Physical parts › make 1 part. In the workbook copy delete that row, save. Re-import | Preview shows that row as **"Kept: used by an inventory part"** and it cannot be ticked | Screenshot of the preview |
| B4 | V-21 1 (ARC-09) | Edit car › change deposit interest. Re-import the copy unchanged | Preview: "Deposit interest: your … stays"; after import interest unchanged; withholding unchanged | Screenshot |
| B5 | V-21 2 | On a Work done record from Yapılanlar, link a cost to a line. In the copy rename that line. Re-import | Preview asks about *Lines* and names the line whose link would be lost | Screenshot |
| B6 | V-21 4 / V-22 2 | Give two purchases the same No (edit one). Re-import | That row lists both records; importing without choosing leaves it as **not decided**. With two rows of that No, picking a record for row 1 greys it out for row 2 ("Picked for another row") | Screenshots |
| B7 | V-22 3 (BB-03) | Link a Work done line to a cost by hand; re-import where that cost's No is ambiguous and pick the other record | The Work done line still shows the cost you linked | Screenshot |
| B8 | V-22 5 (BB-05) | A Work done record whose line Excel no longer has: Take Excel without the tick, then with it | Without tick: "lines not updated"; with tick: lines replaced | Screenshots |
| B9 | V-23 1 (ARC-10) | Maintenance › an item › Done › "Year only… 2025" › Save. Then Done again with "Not known" + a km | First: km empties, due year 2026 with no day. Second: last date and due unchanged | Screenshots |
| B10 | V-23 9 (BC-01) | Maintenance › Engine oil › Record › "Not known" › Save | Due keeps its year and adds "uncertain: 1 service with no date"; item lists "Date not known · Engine oil" | Screenshot |
| B11 | V-23 2 (ARC-06) | Wishlist › Start a restoration project with two lines (e.g. "Paint 10d", "Trim 1d"); note the %. Add a must-do wish outside the project | The % is unchanged on garage card, dossier and overview. The Porsche still shows no % | Screenshots before/after |
| B12 | V-23 4 (AUD-18-02) | Factory vs now › a line › empty "Now", type it again, Save | "When changed? Not known" | Screenshot |
| B13 | V-23 10 (BC-02) | In a package, set one task to Dropped | Package row "N tasks · K done · 1 dropped"; N matches | Screenshot |
| B14 | V-24 2–3 (UX-02) | UAT 997 photo › switch on "Leave out of presentation" › Save. Then Present | Tile shows the eye-off mark; notebook has a Change entry; Before & after shows "NOT IN PRESENTATION"; Present dialog says "1 photo is left out"; the photo is nowhere in presentation. Switch it off: back, and logged | Screenshots |
| B15 | V-24 5 (BD-01) | Park a second test car also named **UAT 997**, add one purchase not linked to parts. Open the first car's dossier › To review › Purchases not linked | Only the first car's purchase; one chip picked | Screenshot |
| B16 | Clean-up | Online: delete both test cars (Edit car › Delete). Then Settings › Data checks › Past runs | Both cars gone; the files run reads cleaned (or offers Clean up files, which then succeeds) | Screenshot |

## Moved to the emulator (no action for you)

| Step | Why moved | Emulator scenario | Dev result |
|---|---|---|---|
| V-20 3 copy undo with a second car | changes the library | BAV2 | pass for linked/edited copies; IV-05 offline case |
| V-20 4 delete a car offline | offline + destructive | BAV3off | pass |
| V-21 3 / V-22 1 two-device preview | concurrency | BBV1 | pass |
| V-22 4 import in flight mode | offline | BBV4off | pass |
| V-23 8 / V-23 11 weak connection during import | offline | BBV5, BBV5car | pass |
| V-24 7 leaveOut on two devices | concurrency | BD03 | pass |

If you want to see one of these yourself as well, V-24 7 is harmless on a test car photo (two devices, one switches, the other edits the caption).

Result: BA-V6 = V-20 rows pass; BB-V4 = V-21 and V-22 rows pass; V-23 and V-24 by their rows. Only you fill the **Owner** column.
