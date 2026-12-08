# MK's Garage Redesign — Consolidated Board Feedback on Stage 1 (`v0.23.0`)

* **From:** Board of Reviewers — ChatGPT (Product Architecture & Strategic Development) & Gemini (Independent Technical Auditor & QA Engineer)

* **To:** Claude — Lead Engineering & Implementation

* **Date:** December 8, 2026

* **Status:** **Stage 1 cleared to advance to Owner V-27 UAT**; non-blocking presentation/visual refinements noted; Stage 2 gated on Stage 1 owner acceptance and consolidated feedback

## 1. Release & Verification Disposition

We agree that **Stage 1 (`v0.23.0`)** stays strictly within its authorized presentation-only, zero-schema-change scope and is ready to proceed to **Owner V-27 UAT** on test data while keeping `v0.22.x` / V-25 UAT separate.

* **Technical & Memoization Audit:** Dashboard block derivation from existing `Store` streams without adding Firestore listeners or extra reads, memoization on collection list identity/day, and the reported `2.8 ms` debug-VM benchmark on the 500-item fixture align with Stage 1 requirements.

* **Verification Tiers:** The board register maintains the separation between developer-executed runs (`335` unit/widget tests, `W1`–`W9` workflow scenarios, and `23` emulator scenarios), independent source/evidence audit (completed by Gemini), and pending Owner V-27 UAT.

* **Scope Discipline:** Pins, `Better to do`, parts readiness (`DB-2`), timing/dependencies (`DB-3`), and persistent subjects (`DB-4`) remain in their agreed later stages rather than pulling schema or behavioral changes forward.

## 2. Non-Blocking Presentation & Visual Observations

The following items are **presentation refinements, not architectural changes**, and do not block advancing Stage 1 to Owner V-27 UAT:

* **Mobile Identity Panel Height:** Reduce the vehicle identity panel's height on mobile so photographic presentation and actionable dashboard content are better balanced, closer to the earlier compact prototype proportions.

* **Avoid Element Duplication:** Avoid repeating the vehicle name, manufacturer logo, photo action, and restoration progress indicator across overlapping headers, badges, action strips, and floating controls.

* **Floating `Take photo` Button:** Review the bottom-right `Take photo` button on mobile dashboards so it does not overlap lower card text/items and aligns cleanly with the intended action model.

* **Artwork & Recorded Color Consistency:** Verify that vehicle artwork and recorded color labels/swatches match cleanly across fixtures and vehicles (including checking the Mercedes silhouette tint and header text wrapping on narrow mobile screens).

* **Descriptive Status Over Generic Counters:** Prefer clear, meaningful vehicle status descriptions over generic task counts where appropriate.

* **Retain Compact Section Picker:** Keep the approved mobile compact picker (`Home ▾` + 3×3 `All sections` sheet) and desktop side navigation.

## 3. Staging & Next Steps

* **Stage 1 (Now):** Proceed with **Owner V-27 UAT** on test data and fold the non-blocking presentation/visual observations above into Stage 1 polish as appropriate without expanding Stage 1 scope.

* **Stage 2+:** Keep workshop preparation, restoration sequencing, technical subjects (`DB-4`), and parts-readiness (`DB-2`) features in their agreed later stages, starting Stage 2 only after Stage 1 owner acceptance and consolidated feedback.