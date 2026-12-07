# MK's Garage --- independent product architecture and UX audit

**Reviewer:** ChatGPT \| **Baseline:** v0.18.0, developer-reported commit `eabde36` \| **Date:** 2026-12-07

## 1. Scope and decision

Role: product architecture, functional correctness, workflows, design and UX. Claude owns implementation; Gemini independently audits technical correctness and QA; the owner approves changes. This is a read-only static review of the four v0.18.0 Markdown source bundles, cover note, ADRs, audit register, relevant Dart implementations and tests, and the two owner-supplied live reconciliation reports. Source locations below refer to Dart files reconstructed from the supplied bundles (not the earlier ZIP or current remote repository). No Flutter tests executed, no live Firebase access, no deployed-screen inspection in this review. The reported 167 passing tests and clean analyzer are developer claims. Findings are static observations or explicitly identified risks, not evidence of actual live data loss. No repository changes made.

**Decision:** accept the product architecture and direction; conditional acceptance of data-changing workflows. Stabilize before new modules or AI integration. Preserve existing visual language and financial methodology. No automatic migration, reclassification, deletion or merge. Ordinary non-destructive entry may continue with backups; avoid destructive undo, bulk import and vehicle deletion until safeguards are verified.

## 2. Architectural acceptance

  ------------------------------------------------------------------------------------------------------------------------------------------------------------------------
  Decision                      Assessment                                                   Remaining acceptance condition
  ----------------------------- ------------------------------------------------------------ -----------------------------------------------------------------------------
  ADR-1 physical identity       Accept single inventory and distinct configuration records   Purchase links, state/slot consistency and cross-app isolation

  ADR-2 immutable IDs           Accept                                                       Ambiguous source matching and stale previews

  ADR-3 three-way import        Accept approach                                              Nested links, financial assumptions and deletion protection

  ADR-4 evidence/photos         Accept                                                       Existing thumbnail regression, capture precision and per-component purposes

  ADR-5 maintenance lifecycle   Accept                                                       Safe historical reconciliation, date/mileage precision

  ADR-6 factory vs now          Accept                                                       Existing evidence links, multiple configuration records

  ADR-7 historical dates        Accept                                                       Consistent use in all historical editors; strict money dates

  ADR-8 reconciliation          Accept                                                       Financial totals, references and evidence checks

  ADR-9 unified library         Accept                                                       Collision, undo and remove-old safety

  ADR-10 packages and merge     Accept                                                       Preserve subsequent edits and all relationships

  ADR-11 scoped progress        Accept                                                       Maintenance exclusion, hierarchy and explicit scope
  ------------------------------------------------------------------------------------------------------------------------------------------------------------------------

## 3. Findings register

Severity reflects potential owner impact, not measured likelihood. Retain IDs from the preceding ChatGPT board response. Confirmed static means the cited implementation has the described behavior; integration reproduction remains required. Recommendations are proposed, not approved requirements.

### ARC-03 --- Merge undo overwrites later edits (High; confirmed static)

-   Source: `lib/store.dart:622–635`, `lib/packages.dart:134–161`.
-   `uncombineData` restores `keepBefore`; `undoCombine` uses full `set` on both records. Subsequent survivor notes, completion status or links can be replaced.
-   Acceptance: combine AOS records, edit survivor, then undo; preserve new edits or block with explicit conflict. Also test chained merges, deleted survivor and concurrent edits. Use revision checks and inverse changes, not unconditional snapshot replacement.

### ARC-04 --- Maintenance undo can delete enriched history (High; confirmed static)

-   Source: `lib/store.dart:574–597`.
-   Generated job deletion is based on `src == 'migrated' && lines.isEmpty`, not unchanged content or incoming references. A later date, mileage, note or association may be lost.
-   Acceptance: undo after editing migrated service event or linking it elsewhere; retain enriched event and reverse only the original association, or show conflict. Preserve year-only original tick. Test one job linked to multiple policies.

### ARC-05 --- Storage cleanup before remote deletion confirmation (High; confirmed static)

-   Source: `lib/store.dart:759–850`, especially 827--845.
-   Only `SyncState.failed` stops cleanup; pending writes can reach irreversible Storage deletion. A later rejection can leave database records pointing at missing files.
-   Acceptance: simulate pending then rejected deletion; no Storage removal. Confirmed deletion plus complete reference check permits cleanup; retry safely and record failures.

### ARC-06 --- Maintenance exclusion not implemented centrally (Medium--High; confirmed ADR gap)

-   Source: `lib/packages.dart:188–215`, `lib/models.dart:954–1015`, `test/phase7b_test.dart:80–93`.
-   Milestones filter merged/dropped/nice-to-have only. WishItem has no explicit maintenance association field. ADR-11 requires maintenance-linked work excluded; the test does not exercise that association. Do not assume an existing field or simply add a title heuristic.
-   Acceptance: establish explicit relationship or documented equivalent, exclude linked maintenance centrally and test it across garage/dossier/overview. Owner decides classification; no automatic title-based changes.

### ARC-07 --- Document/spare migration undo can remove later changes (High; confirmed static)

-   Source: `lib/store.dart:1265–1275, 1409–1429`.
-   Spare undo deletes copied records; document undo checks original existence and legacy path, not subsequent edits or incoming links. Original existence does not guarantee equivalent information.
-   Acceptance: copy document, associate second vehicle or edit metadata, undo; no loss. Repeat for fitted or purchase-linked spare. Record original snapshot/revision and check current references. Explicitly report skipped records rather than mark whole operation undone.

### ARC-08 --- Multi-batch operations can partially succeed (High; confirmed limitation)

-   Source: `lib/store.dart:1458–1475`.
-   Batches of 400 commit independently via Future.wait; aggregate status cannot establish all-or-nothing behavior. Migration status can be marked done while pending (e.g. 1377--1403).
-   Acceptance: fail second batch of \>400 operations, restart, recover idempotently; show confirmed/pending/partial/failed accurately. Journal batch outcomes and confirm remotely before irreversible follow-up. Do not claim global atomicity.

### ARC-09 --- Re-import ownership granularity (Medium--High; confirmed financial overwrite path, nested-link risk)

-   Source: `lib/reimport.dart:33–57, 333–359, 483–515`; `lib/store.dart:974–1035`.
-   Whole job `lines` array is Excel-owned; taking Excel can replace app-added nested cost associations. `faiz`, `margin`, `stopaj` are separately written outside reviewed row choices. Verify whether workbook settings are intended to be authoritative; owner edits should not silently disappear.
-   Acceptance: change job line text in Excel while adding cost association in app; preserve or surface conflict. Change financial assumptions in app, reimport unchanged workbook; explicit decision before overwrite. Confirm unchanged-workbook parity.

### ARC-10 --- Historical maintenance quick-log precision (Medium; confirmed static)

-   Source: `lib/screens/maint.dart:50–102`.
-   Exact/year-only date choices, no month/year or unknown; current odometer prefilled even for historical events.
-   Acceptance: common historical date picker, optional mileage blank for historical event unless explicitly confirmed. No fabricated dates or mileage. Current service may retain convenient defaults with clear confirmation.

### ARC-11 --- Incoming-reference deletion protection incomplete (High; confirmed static)

-   Source: `lib/store.dart:962–970, 989–1002`; `lib/reimport.dart:519–532`.
-   linkedIds covers cost/wish budget links and job line cost IDs only; newer physical purchase links and service-policy links omitted. Use typed references including car and collection, not bare ID alone.
-   Acceptance: remove linked cost/maintenance row from workbook; deletion disabled with reason, including cross-car purchase associations. Recheck authoritative references at commit, not only preview. Extend to all record deletion workflows.

### ARC-12 --- Shared file protection uses loaded state (Medium--High; confirmed implementation limitation, loss conditional)

-   Source: `lib/store.dart:857–892`.
-   `_filesInUse` explicitly uses loaded records. Migrated library files can remain in original car folder. Unloaded or stale references can escape protection.
-   Acceptance: delete vehicle with document shared by another vehicle, including cold start/offline state; retain file and surviving links. If completeness cannot be verified, defer deletion. Decide explicitly whether sole-car documents become general library documents (current code does this).

### ARC-13 --- Stale document-copy preview can overwrite a collision (High; potential concurrency risk)

-   Source: `lib/integrity.dart:306–329`; `lib/store.dart:1377–1403, 1431–1450`.
-   Preview correctly lists existing ID clashes, but execution uses unconditional set. Another device may create a library record after preview. Remove old checks legacy identity, not verified preservation of all source content.
-   Acceptance: create conflicting library ID or edit source after preview; abort/re-preview, never overwrite. Remove old only after verified remote copy and content/reference reconciliation; retain file. Test same ID across two cars, stale preview and repeat execution.

### ARC-14 --- Merge relationship semantics and hierarchy (Medium--High; confirmed implementation gaps)

-   Source: `lib/packages.dart:31–39, 102–151`; `lib/models.dart:954–1015`; ADR-10/11.
-   Combine transfers one budget and one job only when survivor lacks them; other links remain on hidden merged record. ADR describes union of evidence/job links, but combineData does not implement such union. Parent choices enforce one level while ADR-11 contemplates milestone packages under projects. Clarify supported hierarchy rather than silently flattening or adding arbitrary depth.
-   Acceptance: merge two records with different budgets/jobs/evidence; show explicit choice or preserve all navigable associations without double-counting. Test project \> milestone \> task if approved, prevent cycles and orphaned children. Preserve merged provenance and source key; no auto merge.

### ARC-15 --- Source identity ambiguity and stale reimport plan (Medium--High; potential risk)

-   Source: `lib/reimport.dart:235–290`; `lib/store.dart:974–1035`.
-   Matching uses current app fingerprint and source key, selects first ambiguous candidate with uncertain flag. Correctly flags uncertainty, but verify owner can identify the actual candidate, and that preview decisions cannot be applied to changed records. No evidence of actual collision in live reports.
-   Acceptance: duplicate identical rows, reordered rows, edited app fingerprint, renumbered No, and stale preview from second device; no wrong association or silent duplicate. Require explicit identity choice when ambiguous; preserve immutable IDs.

### UX-01 --- Contextual review entry points (Medium; improvement)

-   Source: `lib/screens/inventory.dart:38,81–86,595–636`; `lib/screens/maint.dart:170,242–246`; `lib/screens/reconcile.dart:208–273`; `lib/screens/dossier.dart`.
-   Review tools exist but duplicate review is buried in reconciliation. Add compact vehicle-scoped review summary with direct links to existing queues. Mustang: 174 purchase flags, 10 budget flags, 2 historical classification flags; Porsche: 29 maintenance ticks. Counts are flags, not unique defects. Collapse when clear. Keep global migration tools in Settings. No duplicate data/module.
-   Acceptance: owner reaches relevant review from dossier or related module in one or two taps; correct car filter; no automatic changes.

### UX-02 --- Presentation privacy needs explicit content boundary (Medium--High; potential disclosure risk)

-   Source: `lib/screens/showcase.dart:89–100,130–179,200–245`.
-   Structured plate/VIN/cost/note fields are not rendered directly; presentation does display owner-entered car name, component names, job titles and before/after images. These can contain identifiers or financial/private text; photos can show plates. No claim that current images expose them.
-   Acceptance: explicit preview/selection of public content, safe display title, exclude private images/jobs, test seeded sensitive strings and plate-containing photo. Do not claim guaranteed redaction of arbitrary images or free text. No need for automated image redaction in this stabilization release; owner-controlled inclusion is sufficient if clearly explained.

## 4. Prior findings and regression disposition

Developer register reports DEF-01/02, RSK-01/02/03/04, ARC-01/02, S2-H1/H3/M1/M4/U1/U2 and thumbnail fix implemented. DEF-03 remains not a defect with documented assumption; IMP-01 retains Excel parity; IMP-02 deferred; S2-H2/M5a/M5b not defects; lower priority cosmetic/performance items remain deferred per earlier decisions. Do not mark independently closed merely because developer reports fixed. DEF-04 product solution accepted (budget separated from progress), subject to ARC-06. RSK-01/02/04 and DEF-01 remain conditional due to new findings. Verify UAT-INV-01 cross-app isolation, UAT-DOC-01 unified library, UAT-JOB-01 duplicate work and UAT-PROG-01 scoped progress with actual workflows. Verify thumbnails on previously affected images, not only new uploads. `docs/audits/README.md` V-1--V-19 should be updated where superseded (e.g. V-16 old progress methodology and storage-folder expectations after library migration).

## 5. Live reconciliation

  Metric                           Porsche   Mustang   Total
  ------------------------------ --------- --------- -------
  Budget                                10        27      37
  Costs                                 76       191     267
  Maintenance                           40         0      40
  Excel work done                       21         0      21
  Excel records accounted for          147       218     365
  Transformed (included above)           2         0       2
  Conflicting / omitted              0 / 0     0 / 0   0 / 0
  AI wishlist                           27        26      53
  AI notebook                          129       174     303
  AI work done                          42        16      58
  AI records                           198       216     414
  Review flags                          29       186     215

Porsche transformations: cost No 75 Kaporta - boya avans budget blank → b1; Tente hidrolik sistemi yağlanması years blank → 2. Preserve if owner confirms. Porsche 63 Work done records (21+42) are not necessarily 63 distinct events. Link legacy ticks to existing events when appropriate; do not generate 29 duplicates. Mustang 174 unlinked purchase flags are not 174 missing physical components; classify labour, shipping, consumables, installed parts, shelf stock. Test Mega Fuse 175 Amp (2 adet): one transaction, two individually traceable parts, no double cost. Review 10 budget lines and two historical classification flags manually. Zero duplicate suggestions means no structural candidates, not proof of no semantic duplicates. Zero Porsche purchase flags does not establish all links correct. The 779 source records are counts, not unique real-world facts.

Reconciliation demonstrates reported row completeness only. Add financial control totals (original currency, FX conversions, budget and alternative deposit returns), typed relationship checks, evidence availability checks. Preserve source workbooks unchanged. No independent workbook-to-live verification performed.

## 6. Product and design acceptance

Keep the garage as visual entry point and technical screens clean and consistent. No redesign required on current evidence; deployed UI visual acceptance remains pending. Keep owner-defined condition separate from restoration progress, documentation completeness, budget utilization and maintenance status. Porsche Running without restoration percentage is appropriate if no active project. Mustang six milestones totaling 44 effort-days are owner-defined; weighted completion is not elapsed calendar time or forecast. Verify zero eligible milestones does not display misleading progress, completion date reflects actual completion, and changing weights is explicit. No percentage based on historical jobs or spending.

Physical identity: one record per physical item, configuration records can describe absent components. Test move shelf→vehicle→removed→shelf with unchanged ID and evidence/purchase links. Cross-app regression: automotive inventory uses `inventory`, Diecast uses `items`; `lib/integrity.dart:253–265` cleanup classifies by field signatures. Treat as heuristic requiring preview and explicit owner approval. Compare complete Diecast records before/after, including legitimate fields and collisions; verify repeat cleanup and stale preview. No live cleanup in audit.

Photo/document workflows: one photo can have different purposes per component; unknown capture dates stay unknown; original image and metadata retained; one document can serve multiple cars and evidence links. Verify existing images and documents on web/mobile, including thumbnail uniqueness and no duplicate upload. Keep photo and document provenance distinct from factual confirmation.

## 7. Release gates and next steps

1.  Claude verifies each finding and returns source evidence, disposition, minimal proposed change, tests and migration impact. No implementation or migration authorization is conveyed by this report.
2.  Prioritize ARC-03/04/05/07/08/11/13; shared reference safety ARC-12; then ARC-06/09/10/14/15. UX-02 privacy verification before public presentation; UX-01 contextual navigation after integrity stabilization.
3.  Gemini independently verifies technical paths, including Firestore emulator/integration tests for pending/rejected writes, multi-batch partial failure, stale previews, concurrent edits, cross-app isolation and reference safety. Use disposable test data, not owner live records. Developer-reported unit tests alone do not cover all these paths.
4.  Owner UAT: both reconciliation baselines unchanged except explicitly approved edits; Mega Fuse workflow; AOS combine and undo after edits; maintenance tick linking; shared document copy and remove-old; Porsche status and Mustang weighted progress; presentation privacy; existing thumbnails. Record actual pass/fail and version.
5.  Preserve original audit IDs, source references, decisions, tests and unresolved items in consolidated register. Distinguish developer-fixed from independently verified and owner-accepted. No unrelated feature expansion.

## 8. Future AI readiness

Structured records, provenance and evidence relationships are a sound foundation. Do not treat AI consensus as confirmation. Next functional milestone after stabilization: persistent technical investigation case (Mustang clutch fork), with candidate parts, measurements, original sources, rejected hypotheses, outstanding verification and owner-approved resolution. Export the same relevant context to external AIs before integrated single assistant or expert panel. No premature schema or API work during stabilization.

**Final verdict:** architecture accepted; production data-changing workflows conditionally accepted pending targeted remediation and verification. This is not exhaustive security certification, runtime QA or independent confirmation of the developer's commit/test claims.
