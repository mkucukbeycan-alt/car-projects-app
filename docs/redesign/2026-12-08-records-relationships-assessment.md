# Records and relationships: assessment against the owner's principles

2026-12-08. Input for the next implementation proposal. **Not authorised; Stage 1 scope unchanged.**

## Goal

Replace Excel completely, without building a heavier administrative system. Mehmet's workflows:

- planned maintenance or upgrade;
- faults, with one or several attempts;
- opportunistic work (dashboard colour changed while the windscreen was out for paint).

Records may start from any of these:

- a purchase;
- a photo;
- an observation;
- a question;
- a planned job;
- a completed job.

## Principles (owner, 2026-12-08 08:55Z)

1. No compulsory starting point.
2. Records stay valid on their own. Links can be made now or later.
3. A purchase is counted once in the ledger, but may relate to several technical contexts: Work done, an investigation, a subject, a component history.
4. Grouping, merging, splitting and reallocating keep the original transactions, dates, costs and evidence.
5. Photos are technical evidence. Their purpose need not be known at capture. Classification, part numbers, tags and links stay optional and editable.
6. Component lifecycle: purchased, stored, fitted, removed, kept as spare, refitted. No duplicate purchases, and no lost installation history.
7. Keep these apart: the problem, the attempts to solve it, and the money spent.

## What exists today

The terms in the first column are the app's own record names.

| Record | Relevant fields today |
|---|---|
| **Cost** (ledger) | date, amount, currency, type, budget line, `inv` ('' / 'none' = not a part / 'shelf') |
| **Item** (physical part) | state (Ordered, In stock, Fitted, Removed, For sale, Sold, Scrapped, Lost), car, location, build-sheet slot, purchase link (`costCar` + `cost`), `unitCost` share |
| **BuildItem** (build sheet position) | `items[]` fitted here, `fittedOn` / `removedOn`, part numbers, system |
| **Job** (Work done) | one date (exact / month / year), km, type, `maint[]` plan items, `lines[]` (text, own amount or `costIds[]`) |
| **WishItem** (plan) | status, must, budget line, `job` (done by), `parent` (package / project), `mergedInto` |
| **NoteEntry** (question / diagnostic / decision) | kind, status, system, outcome. **No links** |
| **CarPhoto** | taken date, `items[]` (build sheet), `parts[]` (items), purpose per part, system, part number, note. **No link to a job or a note** |
| **ShelfItem** | consumables, with a purchase link |

## Principle by principle

| # | Supported today | Gap |
|---|---|---|
| 1 | Every record can be created alone. A photo with no links goes to the inbox. A cost can be left unsorted. | No "Add to work done…" from a cost, part, photo or question. A job can only be started from Work plan / Add. |
| 2 | Every record is valid without links, and links are optional. | The links you would make later have no place to live: job ↔ part, job ↔ question, photo ↔ job, question ↔ cost. |
| 3 | Car spending comes from the ledger only. A job refers to costs (`costIds`) and never adds to spending. An Item refers to its purchase. | Links can't be made by hand in the Work done editor (only the Excel import makes them). Nothing stops a cost being counted in full by two jobs. A question can't refer to a cost. "Purchases not linked" ignores job links. |
| 4 | Wishes merge by keeping the merged record (`Merged`, `mergedInto`, undo). Costs are never edited by linking. | Jobs can't be merged, split or reallocated. A cost can't be shared between two jobs by amount. |
| 5 | Photos already carry optional and editable purpose, part number, system, parts and taken date. There is a quick capture inbox. | No link to the Work done or question a photo was taken during. No subject tags (planned for Stage 2), so "crankshaft casting" can't be found from "flywheel" later. |
| 6 | One Item record for a part's whole life (state, car, slot), with its purchase linked once. Fit and remove keep the same record. | Only the **current** state is stored. Past fits and removals exist only as text in the notebook's change log. Refitting overwrites the earlier slot. Fitting isn't tied to a job or its date. |
| 7 | Questions and diagnostics exist (`Under investigation`). Costs exist. | Nothing links a question to its attempts (jobs) or to costs, so the story and its total can't be shown. |

## Minimum changes proposed

All new fields are **optional**, and records without them work as today. No new collection is needed beyond `garage/{car}/subjects`, which is already agreed. **Cost records are not changed.** Links live on the technical side, so the ledger stays the original.

### Relationships (data)

| # | Change | Serves principles |
|---|---|---|
| R1 | **Job `for[]`**: refs to the plan item(s) or question(s) this work served. One attempt = one job, with `for` pointing to the question. | 3, 7 |
| R2 | **Job `followUp`**: the earlier job this one corrects or completes (the Morimoto resistors). | 7 |
| R3 | **Job line share**: an optional amount per linked cost (`shares {costId: amount}`). The default is the whole cost. The shares of one cost across all jobs may not exceed the cost, and the editor shows what is left. | 3, 4 |
| R4 | **Job `fits[]` / `removes[]`**: items fitted or removed by this work, each with its slot. Saving the job runs the existing fit / unfit with the job's date. A removed build-sheet part without an Item gets one (state Removed, or In stock as a spare). | 6 |
| R5 | **Item `history[]`**: append-only events `{act: fitted/removed/stored/sold…, date, car, slot, job}`. It is written by fit / unfit / job saves, never edited. Refitting adds an event. `state` stays the current summary. | 6 |
| R6 | **Note `costs[]`**: costs spent on a question that are not part of any attempt (e.g. a diagnosis fee). A reference only, no amount. | 3, 7 |
| R7 | **Photo `ctx[]`**: refs to the job, question or plan it was taken during or for. **Photo `subjects[]`**, together with Stage 2 subjects. | 5 |
| R8 | **Job `mergedInto`**: merging jobs moves lines, fits and links to the kept job and keeps the other as Merged (as wishes do, with undo). Splitting moves chosen lines and fits to a new job. Costs are never touched. | 4 |

Derived, not stored:

- the cost of a question = the costs of its attempts + its own `costs[]`, each counted once;
- a part's installation history = `history[]`;
- "Used in" on a cost = jobs, items, shelf and questions that refer to it;
- the Excel "Yapılanlar" summary = the Work done list with derived totals.

### Workflows (UI)

1. **"Add to work done…"** from a cost, a part, a photo or a question: pick an existing job or start a new one, already linked.
2. **Work done editor**: four optional sections. A title and a date are still enough.
   - **Expenses:** a picker over the car's ledger, with an amount share if needed.
   - **Lines without a ledger record:** labour, services.
   - **Parts fitted / removed.**
   - **For** (plan or question) and **Follow-up of**.
3. **Question page**: "Record an attempt" creates a Work done with `for` set. The page shows attempts, costs and the running total.
4. **Photo**: "Taken during…" (job or question) and subject tags, both editable any time from the photo or from the job.
5. **Opportunistic work**: when saving a job, offer to link a matching open plan item. The plan is marked done by this job, and the existing `wishToWork` / `job` link is used.

### Safeguards (as agreed for Stages 2–4)

- New refs go into `outgoingLinks` and the strict link check. Delete is protected.
- Merge chains resolve with a cycle guard.
- Undo round-trip tests for each new field.
- Share totals are checked on save. Over-allocation is refused, with the amount left shown.
- Privacy: costs and shares stay out of presentation, out of AI context, and out of the default export.

## Suggested order (after Stage 1 acceptance)

1. R3 + hand linking in the editor + "Purchases not linked" counting job links. This closes the main gap.
2. R4 + R5: parts in Work done and part history.
3. R1 + R2 + R6 + the question page: faults and attempts.
4. R7 with the Stage 2 subjects. R8: merging and splitting jobs.

Each step: tests, an emulator scenario, owner UAT, then the next step.

## Board response (doc 33, 2026-12-08) and reconciled roadmap

The board's joint response ([33](../audits/2026-12-07-v0.18.0/33-board-records-relationships-response.md)) accepts R1–R8 as roadmap input. It authorises no implementation. Its clarifications become acceptance criteria. How each will be met:

| Board clarification | How it is met |
|---|---|
| Shares never exceed the cost, even with two devices; rounding must not block | Shares are written in a transaction that rereads every job's share of that cost from the server. Tolerance is 0.01 in the cost's currency. |
| Allocation in the original currency and amount, at the purchase date | A share is stored in the cost's own currency. Conversion uses the cost's date, as `jobTotal` does today. |
| Financial allocation ≠ technical association | Only job line shares carry money. `for[]`, `ctx[]`, subjects and note `costs[]` are references without amounts. |
| Investigation totals: dedupe by `costId` is not enough | Total = the sum of the distinct (job, cost) shares of its attempts, plus the costs linked directly to the question that no attempt already uses. |
| A line that is real expenditure but has no ledger record | "Record as a cost" on the line creates the ledger cost from the line's text, amount, currency and the job's date, and links it. Descriptive lines need nothing. |
| History append-only, with corrections | A correction is a new event that points to the event it corrects. Nothing is deleted. Undo of a job save adds a reversal. |
| Retrospective entry must not overwrite a newer state | Events carry the work date. The current state and slot come from the latest **dated** event, never from the latest entered one. A back-dated event is added to history only. |
| Removed factory parts without inventing a purchase | Item with an empty purchase link and no price (already allowed). Created from the build-sheet position. |
| Failed attempts stay valid | A job's validity never depends on the question's status. Closing or dropping a question keeps its attempts and links. |
| `followUp` cycles | Self-links are refused, and so are chains that return to the start (same walk as `canNest`). |
| Grouping ≠ merging | Grouping is via question, subject or package (`for[]`). Merge only for duplicates of the same job. Split keeps dates, shares and fit events, and checks for orphaned shares. |
| Photos independently valid | Unchanged: every photo field stays optional. |

**Reconciled stages** (one sequence, replacing the separate R-step order above):

| Stage | Contents |
|---|---|
| 2 | DB-1 need levels, DB-3 timing, privacy filter (`lib/privacy.dart`), **R3** (expenses linked by hand, shares, "Record as a cost", "Purchases not linked" counting job links) |
| 3 | DB-2 parts readiness, **R4 + R5** (parts in Work done, part history) |
| 4a | **R1, R2, R6**: questions with attempts, follow-ups, question costs |
| 4b | DB-4 subjects and knowledge fields, **R7** photo context and subjects, **R8** merge and split |

**Workflow acceptance scenarios** (end-to-end tests, then owner UAT). Each checks that a title and a date are still enough to save:

| Scenario | Stage |
|---|---|
| Front struts: purchases in USD, EUR and TL on different dates, one job on 1 Sep 2026 | 2 |
| AOS: parts bought this year, job next year | 3 |
| Halogen fog lights: removed, stored, refitted | 3 |
| Morimoto side markers: follow-up job with the resistors | 4a |
| Charging fault: three attempts, one question, no double counting | 4a |
| Dashboard colour: opportunistic job linked to the open plan item | 2 (plan link exists) / 4b (subject) |
| Engine casting photos: captured unclassified, tagged and linked later | 4b |

Stage 1 is unchanged. Stage 2 starts only after owner V-27 acceptance and Mehmet's go.

## Independent audit checks (Gemini, doc 34) and planned answers

Gemini recorded six checks for Stages 2–4b ([34](../audits/2026-12-07-v0.18.0/34-gemini-audit-register-stages-2-4b.md)). They will be verified once those stages are authorised and built. Planned design, each covered by a test or emulator scenario:

| Check | Planned answer | Evidence |
|---|---|---|
| Two **new** jobs allocating the same cost at once | A transaction that only re-reads jobs can't see a job being created at the same moment. So the **cost document itself is the conflict point**: every allocation transaction reads it and writes a bookkeeping counter `allocRev` on it. Two allocations to the same cost always touch the same document, and the second one retries and then sees the first. `allocRev` is not money: amount, currency and date are never written. Allocations need a connection (the strict offline rule from v0.22.2). | Emulator scenario: two devices, two new jobs, same cost, at the same time. One succeeds, the other is refused or reduced to what is left. |
| The 0.01 tolerance must not add up | Shares are stored rounded to the cent. The check is always on the **total**: Σ shares ≤ cost + 0.01, never per allocation. "What is left" is offered as cost − Σ shares exactly. Repeated allocations therefore never exceed the cost by more than one cent overall. | Unit test: 1,000 random allocations and edits on one cost. The total never exceeds cost + 0.01. |
| Question totals with mixed currencies | Each share stays in its cost's own currency. The question total converts each distinct (job, cost) share once, at the cost's date, into the car currency. A cost linked directly to the question counts only the part not already shared to its attempts (never below 0, never above the cost). | Unit test: charging-fault scenario with TL, USD and EUR costs, one cost both direct and in an attempt. |
| "Record as a cost" and privacy | It uses the normal ledger save path (same validation, same import protection, same xl fields). It is then just a cost: the privacy filter covers it in views, search, export, logs and AI context, as for any cost. | Test: a cost created from a line appears only where costs appear. |
| Part chronology | Events are ordered by date. A month- or year-only date sorts at the start of its period. Same-day events keep their entry order. Current state and slot come from the last event in that order. When a partial date and an exact date fall in the same period, the order is shown as uncertain and the state is not changed silently. Corrections and reversals are new events that point to the event they correct. | Tests: same day, month vs day, back-dated insert, correction, reversal. |
| Reversals, splits, follow-up cycles | Undo of a job save appends reversal events and never edits earlier ones. A split moves lines together with their shares and fit events; the total per cost is unchanged before and after. `followUp`: walk the chain with a visited set and refuse any revisit, which covers A↔B and A→B→C→A. | Tests for each. Undo round-trip. |

The only stored addition beyond R1–R8 is `allocRev` on the cost document, as the conflict point. Owner approval needed with Stage 2.
