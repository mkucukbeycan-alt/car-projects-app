# ChatGPT findings (functional and architectural review) and their verification

ChatGPT raised these two findings while reviewing the audits. Mehmet relayed them on 2026-12-07 at 07:48Z. Claude, the lead developer, verified both against commit 24206c7.

**Status:** both are confirmed. Below each one is a proposed minimal fix. **No code has been changed yet. Both wait for Mehmet's approval.**

---

## ARC-01: installation status during build-sheet import

**Finding (as relayed):** The `_place` function in `lib/build.dart` does not explicitly recognize Not fitted and defaults unrecognized descriptions to Fitted. Verify the complete import workflow and whether subsequent processing corrects this. Test all supported installation statuses.

**Verification: confirmed, and wider than reported.**

`_place` (lib/build.dart, around line 148) knows three answers only:

| Text in the pasted "place" column (plus origin text) | Result today | What it should be |
|---|---|---|
| contains "spare" or "fallback" | `Spare` (an older value, read as Off the car / kept) | Off the car, fate *Keep as spare* |
| contains "off the car", "removed" or "planned" | `Off the car` | "planned" should be **Planned** |
| "Not fitted", "absent", "not equipped", "deleted" | **`Fitted`** ✗ | **Not fitted** |
| "Ordered" | **`Fitted`** ✗ | **Ordered** |
| anything else, or empty | `Fitted` | Fitted only if the text says fitted/installed, otherwise flag it for review |

Nothing downstream corrects this. Both paste paths (Build sheet › Paste table, and the master-record paste in `lib/record.dart`, which calls the same parser) save the value as is. `BuildItem` then reads `place == 'Fitted'`. So a pasted row saying "Not fitted" is stored as **fitted**, and it counts as an installed part.

The approved "Not fitted" rules say such a component must never be counted as installed. Records pasted before v0.9.6 could not have used "Not fitted". Records pasted after it may be wrong.

**Proposed minimal fix**

1. `_place` recognises all five statuses (Fitted, Off the car, Ordered, Planned, Not fitted) plus Spare, with negations checked first ("not fitted" before "fitted").
2. Text it does not recognise is still saved as Fitted, as today. The paste preview then shows "N rows had an unclear status and were set to Fitted. Check them." Nothing is guessed silently.
3. Tests cover every status word and its Turkish equivalents ("takılı", "takılı değil", "sökük", "sipariş", "planlandı").
4. Existing records are **not** changed automatically. A one-time review list can show parts whose note or original pasted text contains "not fitted" but whose status is Fitted. You fix those by hand.

---

## ARC-02: component replacement data integrity

**Finding (as relayed):** The existing component appears to be saved as removed before the replacement editor opens. Verify whether cancelling the replacement leaves the original component incorrectly recorded as removed. Changing the navigation stack alone is insufficient. A cancelled replacement operation should leave the original records unchanged. Assess committing removal and replacement together after final confirmation. Also assess whether automatically assigning Confirmed confidence and today's installation date is justified.

**Verification: confirmed.**

`replacePart` (lib/screens/build_sheet.dart, around line 679) runs in this order:

1. It asks what happens to the old part.
2. It **immediately saves** the old part as *Off the car* with that fate, sets `removedOn` to today, and appends "Removed <today>, replaced." to its note.
3. Only then does it open the editor for the new part.

If the editor is cancelled, the old part stays recorded as removed with an altered note, and no new part exists. The change log also records the removal. S2-H3 (closing the old page) is a separate symptom of the same flow.

The new part is preset with `confidence: Confirmed`, `fittedOn: today` and a note "Fitted <today>…".

- **Today's date:** not justified. Replacements are often recorded after the fact. This contradicts the rule that a record's creation date must never stand for the event date (UAT, historical dates).
- **Confirmed:** not justified either. It should follow the evidence you give, not the act of using the Replace button.

**Proposed minimal fix**

1. Open the new-part editor first, preset with name, system, unit, position and the old part's fate choice.
2. Nothing is written until you press Save. Save then writes **both** in one batch: the old part (Off the car, fate, removal date) and the new part (Fitted). Cancel writes nothing.
3. The removal and fitting dates use the historical-date field proposed in the architecture review: exact, month, year or unknown. The default is **unknown**, with a one-tap "Today".
4. Confidence defaults to the confidence of the old record, or Unknown. Confirmed only when you choose it.
5. The change log entry is written only after the batch is saved. S2-H3 is fixed by the same change: the old page closes only after a successful save.
