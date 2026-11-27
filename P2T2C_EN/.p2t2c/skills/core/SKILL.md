---
name: p2t2c-core
description: Deliver current core work within clear goals, SOT rules, and authorization; scale SOT reads to corpus size, choose R1-Direct, compact, or standard records, run impact-appropriate checks, and finish safely.
---

# P2T2C Core

- Choose working methods autonomously under P2T2C_AGENTS.md and applicable SOT without mandatory method chains.
- Read compact domain SOT files (< 15 KB, or active corpus < 30 KB) directly; for larger SOT corpora use the derived index and `p2t2c sot search|outline|read --compact --with-deps`. Keep single-domain ownership, revise in place, centralize shared guards in `INV-*`, retire superseded text losslessly to `docs/sot/_history/`, and run `p2t2c sot sync`.
- Clear, reversible, single-session R1 (R1-Direct) needs no SP file—cite applicable `RULE-*` and checks in the commit/delivery summary. Prefer compact v2 (single SP) for tracked R1 and lightweight R2; use standard v1 when separate architecture/migration design is needed. Never ask the user to choose templates.
- Stop unresolved R2 with a concise Decision Brief. Once decided, update SOT, run `p2t2c sot sync`, bind single- or multi-file digests with `p2t2c bind-truth`, then implement.
- Preserve existing SP identities and formats; record actual checks and necessary continuation in the main record; set Known blockers: present for unmet necessary acceptance.
- Match checks to impact and reuse valid results; archive tracked records once when clear without stacking structural, readiness, repository-wide validation, or `sot lint`. Archive never reruns project checks.
- Identify legacy only per active CPK/run; never convert legacy config/evidence or load `docs/sot/_history/` or cold archive by default.
