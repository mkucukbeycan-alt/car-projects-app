# ChatGPT Board Specification — Batch D (governing specification)

Posted by Mehmet, 2026-12-07 19:27Z, after v0.22.0 was built. The board's 19:26Z review ([21](21-chatgpt-batch-d-review.md)) compared v0.22.0 against it. Preserved here as the governing Batch D specification, as the review asks.

## UX-01 — Contextual review indicators
Add a compact, vehicle-specific review summary to the car dossier.
Reuse the existing review queues:

* Purchases not linked to inventory or shelf records.
* Priced budget lines without planned work.
* Wishlist items that may represent completed work.
* Older maintenance ticks awaiting reconciliation.
* Possible duplicate planned work.

Each non-zero count must link directly to the corresponding existing review screen, scoped to that vehicle where supported.
Hide the summary when all counts are zero.
Do not introduce new collections, duplicate review state, automatically resolve records or create another review module.

## UX-02 — Presentation privacy
Implement the owner-approved optional "Leave out of presentation" switch on individual photographs.
Excluded photographs must remain unchanged and accessible in the owner's gallery and all existing technical relationships.
The exclusion affects presentation visibility only. It must not affect documentation completeness, inventory, photo counts, technical evidence or financial calculations.
Existing photographs without the optional field retain their current behavior.
Add a clear presentation-preview warning that photographs and free-text titles are displayed as entered and are not automatically redacted.
No automatic image redaction or complex privacy classification system.

## UX-03 — Manufacturer-logo overlays
Remove the additional manufacturer-logo overlays from the detailed vehicle illustrations on the main garage screen.
Retain manufacturer logos in the vehicle information cards.
Preserve the existing vehicle artwork, authentic factory details, image assets, proportions, parking bays, garage layout and MK's Garage branding.
No unrelated visual redesign is authorized.

## Verification
Provide dedicated regression coverage for:

* Correct vehicle-specific review counts and navigation.
* Hidden review summary when all counts are zero.
* Presentation exclusion without changes to underlying photographs or their associations.
* Backward compatibility with existing photographs.
* Removal of manufacturer-logo overlays from vehicle illustrations while retaining information-card logos.

Retain separate Dev-fixed, Independently verified and Owner accepted statuses.
All outstanding Batch A, B and C integration verification requirements remain open.
No automatic migrations, bulk production data modifications, financial formula changes, new modules or AI integration are authorized.
