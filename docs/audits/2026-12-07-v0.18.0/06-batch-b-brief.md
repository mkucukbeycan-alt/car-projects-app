# MK's Garage — Batch B Implementation & QA Brief

**Target Baseline:** `v0.19.0` (`1cb8de0` / PR 49)  
**Priority Scope:** **Batch B — Excel Re-Import Authority** (`ARC-09`, `ARC-15`) + board safeguards from the v0.18.0 stabilization plan  
**Auditor Role:** Independent Technical & QA Auditor (Gemini)

Please implement **Batch B only** in its own dedicated PR/branch without modifying production owner data, without running unapproved bulk migrations on existing records, and without adding unrelated features or AI integrations.

## 1. Board & Owner Guardrails for Batch B

* **App as primary source of truth**: Re-import workflows must respect edits made in the app rather than silently overwriting them with workbook values.
* **No silent disambiguation**: Never resolve ambiguous or repeated job-line descriptions by guessing or matching on description alone.
* **Stale-preview & dependent-record protection**: Explicitly report skipped or unresolved records and ensure dependent records are never applied with wrong or broken references.
* **Separate status tracking**: Keep `developer-fixed`, `independently verified`, and `owner-accepted` separate in the change report and audit register.

## 2. Required Changes by Finding

### `ARC-09` — Re-Import Ownership Granularity & Nested Cost Links (`lib/reimport.dart`, `lib/store.dart`, import review UI)

* **Vehicle-level financial settings (`faiz`, `margin`, `stopaj`)**:
  * Surface vehicle financial parameters through the reviewed baseline/three-way merge flow rather than applying them unconditionally outside reviewed choices.
  * Honor the owner's 17:24Z decision that app-side margin and interest edits win when Excel has not changed (and explicitly clarify/surface `stopaj` behavior; ask or prompt when both Excel and app have changed).
  * Confirm unchanged-workbook re-import parity.
* **Nested job-line `costIds` preservation**:
  * When Excel job lines change or Excel wins a row update, preserve existing nested `costIds` associations on unambiguous matches.
  * Do **not** silently resolve or auto-bind when line descriptions are duplicated or ambiguous; surface conflicting/ambiguous lines clearly for review before commit.

### `ARC-15` — Ambiguous Source Identity & Stale Re-Import Plans (`lib/reimport.dart`, `lib/store.dart`, import review UI)

* **Explicit candidate selection on ambiguous matches**:
  * When a row has multiple candidate matches (`uncertain`), present the candidate records (showing identifying details such as date, amount, and description/text) so the owner can make an explicit selection rather than silently taking the first match.
  * Prevent writing uncertain/unresolved rows until an explicit choice is made.
* **Stale-preview detection & dependent-record safety at apply time**:
  * Compare target records against the preview state at apply time.
  * If a target record changed after preview generation, skip applying that change and explicitly report it (e.g., under `"Changed since the preview, run it again"`).
  * Ensure dependent records/links are not applied with incorrect or dangling references when a source/target record is skipped or unresolved.

## 3. QA & Verification Requirements

1. **Unit & Regression Tests**:
   * Financial settings (`faiz`, `margin`, `stopaj`) preserved when changed only in the app against an unchanged workbook, and prompted/surfaced when both sides changed.
   * Nested `costIds` preserved on unambiguous job-line updates, with ambiguous/duplicate line descriptions flagged rather than silently guessed.
   * Uncertain multi-candidate rows require explicit selection before apply; records modified after preview are skipped, reported, and leave dependent references safe.
   * Duplicate rows, reordered rows, and renumbered `No` values handled safely without wrong links or silent duplicates.
2. **Disposable / Emulator Integration Check**:
   * Exercise post-preview concurrent changes and linked/dependent record behavior on disposable test data (never production owner data).
3. **Audit & Documentation Artifacts**:
   * Increment version for the Batch B PR and add `docs/audits/` change report referencing `ARC-09` and `ARC-15`.
   * Update `docs/audits/README.md` with separate **Dev / Independently verified / Owner** status columns and any new/updated verification checks.