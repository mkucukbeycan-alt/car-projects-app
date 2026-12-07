# MK's Garage: AI Technical Assistant Vision

> **Status: strategic design document. This is not an implementation instruction.**
>
> - Author: Mehmet (product owner). Written 2026-12-07 and preserved here word for word. Only the tables and the flow diagram were re-formatted as Markdown.
> - The roadmap (section 3) and the information hierarchy (section 4) are the owner's recommendations. They are **not yet approved development requirements**.
> - Every AI working on this project should read this document: Claude, ChatGPT, Gemini and any future AI. Nothing in it is to be built until the owner approves it. Any database, finance or logic change needs his approval first.

---

There are actually two separate multi-AI structures we are discussing, and we should keep them distinct.

## 1. AI team developing the applications

| AI | Responsibility |
|---|---|
| Claude | Lead developer and implementation |
| ChatGPT | Design, UI/UX, functional and architectural review |
| Gemini | Independent technical auditing and quality assurance |
| You | Product owner and final decision-maker |

This structure is already being established for both applications.

## 2. AI expert panel within MK's Garage

This is a future feature of the application itself.

```
Technical question
  Vehicle-specific problem or investigation
        │
        ▼
Lead AI assistant
  Retrieves relevant records and assesses problem complexity
        │
        ├── Routine question ──► Single AI
        │     Direct answer using vehicle records and technical references.
        │
        └── Complex investigation ──► Expert panel
              Independent reasoning, research and critical review.

Expert panel roles
  Technical engineer   — Geometry, fitment and mechanical principles
  Technical researcher — Catalogues, part numbers and documentation
  Critical reviewer    — Contradictions, assumptions and missing evidence
        │
        ▼
Findings and owner approval
  Conclusions, disagreements and required verification
        │
        ▼
MK'S GARAGE
  Permanent knowledge base
  Shared by all AI providers in future investigations
```

## 3. Development roadmap

I would develop this capability gradually, rather than attempting the complete expert panel immediately.

| Phase | Capability |
|---|---|
| 1 — Current | Structured vehicle records, build sheets, evidence and history |
| 2 | Persistent technical investigation case files |
| 3 | Single AI assistant with access to relevant vehicle records |
| 4 | On-demand expert panel for difficult technical problems |
| 5 | Automated coordination and comparison of independent AI findings |
| 6 | Accumulated investigative knowledge across vehicles and years |

The most important immediate consideration is ensuring that the current application architecture does not prevent these future developments.

We do not need to implement the expert panel now, but we should preserve the distinction between verified facts, hypotheses, rejected alternatives, evidence and final decisions from the beginning.

## 4. One important design principle

I would establish the following hierarchy of information:

| Information | Authority |
|---|---|
| Physically verified evidence | Highest |
| Verified technical documentation | High |
| Owner-confirmed observations | Recorded with provenance |
| AI technical conclusions | Proposed, pending verification |
| AI hypotheses | Unconfirmed |
| Rejected hypotheses | Retained as investigation history |

Even unanimous agreement between three AIs should not automatically turn a hypothesis into a confirmed fact.

## 5. Preserve this vision in the repository

Given the conversation continuity problems we experienced this morning, I would ask Claude to preserve your entire text in a dedicated repository document:

`docs/AI_TECHNICAL_ASSISTANT_VISION.md`

This should be a strategic design document, not an immediate implementation instruction. It should be accessible to Claude, Gemini, ChatGPT and any future AI involved in the project.

The guiding principles should be:

- Knowledge is permanent; AI providers are interchangeable.
- AIs compete in reasoning, not in memory.
- Evidence takes precedence over consensus.
- Investigations persist independently of conversations.
- Complexity is introduced only when it delivers practical value.

I consider this the most significant long-term differentiator of MK's Garage. The conventional vehicle catalog and restoration management features are the foundation, but the accumulated technical knowledge is what could make the application increasingly valuable over time.

The roadmap and information hierarchy above are my additional recommendations, not yet approved development requirements.

---

## Appendix (Claude, lead developer): how the app relates today

This appendix is for reference only. It proposes nothing for implementation. It records where the current data model (v0.9.x) already keeps the distinctions above apart, and where it would need extending later. Each extension needs the owner's approval first.

**Already in place**

- **Verification on every build sheet record:** Confirmed / Hypothesis / Unknown. It is independent of installation status and originality.
- **Known absence vs. no information:** the "Not fitted" status means a component is known to be absent. A record with no data means nothing is known.
- **Factory vs. now:** factory values are never overwritten. Modified values are shown next to them.
- **Notebook entries:** they have a kind (Decision / Diagnostic / Question / Note / Change), a status (Open / Settled) and a `from` field that records where the information came from (provenance).
- **Automatic change log:** every edit writes a dated "Change" entry, which keeps the history.
- **Photo evidence:** photos have purposes (Part identification, Condition, Part number, Installation proof, and others) and are linked to the parts they show.
- **Documents and library:** these hold the technical documentation.

**Gaps a later phase would address** (not approved, not scheduled)

- No status for a rejected hypothesis. A rejected idea can only be marked "Settled" in the notebook today.
- Evidence links are not graded by the authority levels in section 4. A record cannot yet say whether it rests on a physical check, documentation, an owner observation or an AI.
- There is no investigation case file grouping a question, its hypotheses, its evidence and the final decision (phase 2).
- A conclusion does not record which AI proposed it, or whether the owner approved it.
