---
name: p2t2c-r2-decision
description: Surface unresolved R2 semantic boundaries via a crisp Decision Brief, then apply in-place SOT updates and bind single- or multi-file digests automatically.
---

# R2 Human Decision Protocol (Decision-First)

Load when a change introduces new business semantics, alters external contracts or persistent-data semantics, or hits conflicting active SOT rules.

## 1. Separate Discoverable Facts from True Decisions

- Inspect applicable SOT via `.p2t2c/bin/p2t2c sot impacted` (or direct read for small domains) plus code and tests.
- Code violating clear SOT is an R1 repair, not an R2 decision. Complete semantics already decided by the user proceed straight to SOT update without reconfirmation.

## 2. Present a Concise Decision Brief (Stop Pending R2)

Before drafting boilerplate files, present a short Decision Brief directly to the user:
- **Impact**: Affected `RULE-*` / `INV-*` clauses and modules.
- **2–3 mutually exclusive options**: Highlight the recommended option, core trade-offs, and compatibility/data/acceptance impact.
- **SOT diff preview**: Summary of the in-place rule update (and concise `DEC-*` if durable rationale is needed).

Do not implement affected behavior or edit SOT before an explicit human choice. Independent authorized work may continue separately.

## 3. Apply and Bind in One Loop

1. Update all affected SOT files in place (and add concise `DEC-*` when warranted).
2. Run `.p2t2c/bin/p2t2c sot sync`.
3. Use compact v2 for lightweight R2 or standard v1 for architectural R2, then bind every affected SOT digest automatically (never hand-copy SHA-256):
   ```bash
   .p2t2c/bin/p2t2c bind-truth --proposal SP-YYYYMMDD-name --decision-ref <decision-ref> [--truth-ref docs/sot/...] --json
   ```
4. Implement affected changes continuously and verify (pair with `p2t2c-spec-verify` for clean-context verification).
