# MK's Garage — Revised Product Vision Following Owner UAT

From Mehmet (product owner), 2026-12-07 20:10Z. Filed as received. **A product direction update, not an authorisation to implement.** The board evaluates the revised UX architecture and AI integration strategy after integration verification and stabilization acceptance; nothing here starts before that. It sits alongside [AI_TECHNICAL_ASSISTANT_VISION.md](AI_TECHNICAL_ASSISTANT_VISION.md) and reorders its priorities.

## Owner feedback

The application has become comprehensive and technically sophisticated, but everyday navigation, data entry and information retrieval are too complicated.

Despite being involved in every development decision and having extensive knowledge of the vehicles, the owner is struggling to use the application efficiently.

## Revised product philosophy

**Sophisticated database. Simple interaction. Intelligent assistance.**

The comprehensive database, permanent record identities, technical relationships, financial calculations and data integrity safeguards must be preserved.

However, the owner should not need to understand the underlying database architecture to operate the application.

## Three primary objectives

### 1. Simplify manual interaction

* Task-oriented navigation rather than database-oriented navigation.
* Quick actions for common activities.
* Minimal mandatory information during initial entry.
* Classification and technical details can be completed later.
* Improved contextual search and component suggestions.
* Simple, visually oriented information presentation.
* Native photo cropping and rotation.

### 2. AI Garage Assistant

Introduce a single AI assistant for everyday garage management. Its primary responsibilities should include:

* Natural language and voice-assisted data entry.
* Photograph and invoice interpretation.
* Suggested component classification.
* Identification of existing records and possible duplicates.
* Proposed relationships between purchases, parts, work and evidence.
* Natural language information retrieval.
* Summarization of current priorities and technical history.

AI-generated changes must remain proposals until approved by the owner. All approved changes must pass through the existing application validation and data integrity safeguards.

The assistant must not invent missing information or silently modify records.

### 3. AI Technical Assistant

Retain the original vision of persistent technical investigation cases and a multi-AI expert panel.

This remains a strategic objective, but everyday AI-assisted data entry and retrieval now have higher implementation priority.

## Revised development roadmap

1. Complete current integration verification and stabilization acceptance.
2. Review and simplify navigation and everyday manual workflows.
3. Introduce a single AI Garage Assistant for assisted entry and retrieval.
4. Introduce persistent technical investigation cases.
5. Integrate the multi-AI technical expert panel.

## Architectural constraints

* Preserve the application database as the single source of truth.
* Preserve existing financial calculations and technical relationships.
* AI providers must remain interchangeable.
* AI must not replace deterministic calculations or validation.
* Manual operation must remain available without AI.
* Do not introduce separate or competing knowledge databases.
* Avoid unnecessary functional complexity.

## Immediate instruction

This is a product direction update, not authorization to begin implementation.

Complete the ongoing integration verification first. Subsequently, the board will evaluate the revised UX architecture and AI integration strategy before authorizing development.
