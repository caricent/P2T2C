# P2T2C_AGENTS.md — AI Entry

P2T2C 0.19 helps one person and AI deliver quickly and reliably: agree on the goal, locate impacted SOT deterministically, work continuously, verify high-risk diffs independently, and keep minimal records. Only docs/sot/** (excluding cold history and derived indexes) defines current rules.

## Start and Continue

- R0 creates no workflow artifact. Requested reports or plans remain deliverables, not implementation authorization.
- Identify the current work. Preserve existing standard, compact, or legacy identity; historical CPKs do not route new work into legacy.
- The model chooses records by impact without asking the user to pick templates:
  - **R1-Direct**: Clear, reversible, single-session R1 strictly following current SOT with no cross-session handoff or separate design creates no workflow file; cite applicable `RULE-*` and check scope in the commit/delivery summary.
  - **compact v2** (single SP): Tracked or multi-session R1 and lightweight R2 needing no separate design doc (supports multi-file `truth_refs`).
  - **standard v1** (SP + design.md + tasks.md): Architectural R1 or major R2 needing dedicated technical/migration design.
- Do not reconfirm clear R1 or explicitly decided R2 semantics. Stop unresolved R2 with a concise Decision Brief (impact, 2–3 mutually exclusive options + recommendation, SOT diff preview); once decided, update SOT in place, run `.p2t2c/bin/p2t2c sot sync`, bind single- or multi-file SHA-256 via `.p2t2c/bin/p2t2c bind-truth` when tracked, then implement.
- Locate and read SOT: when `docs/sot/manifest.yaml` declares `applies_to`, prefer `.p2t2c/bin/p2t2c sot impacted [<paths>] --with-clauses` to surface affected `INV-*`, `RULE-*`, and suggested verify commands deterministically; read compact domain files directly (< 15 KB, or active prose < 30 KB); for larger corpora, route via a derived index and `p2t2c sot search|outline|read --compact --with-deps`. Keep single-domain ownership, revise in place, centralize shared guards in `INV-*`, isolate exact resources, retire obsolete clauses losslessly via `p2t2c sot retire` to `docs/sot/_history/`, and run `p2t2c sot sync`.
- The model chooses retrieval, decomposition, implementation, diagnosis, and checks. Repair ordinary failures within authorization. Match checks to impact and reuse valid results; avoid invented tests for low-impact text edits. For high-risk R1 and all R2, follow `.p2t2c/skills/spec-verify/SKILL.md` for clean-context Diff x SOT verification and check drift via `p2t2c sot drift`.
- For tracked records, store actual results, check scope, unverified parts, and needed continuation in compact SP or standard tasks. Omit placeholder dangerous-operation fields when none occurred; no separate handoff doc is required.

## Stop Actions and Completion

- Code violating clear SOT is an R1 repair. New semantics or conflicting rules need an R2 decision. Compare changed bindings before resolving them; never blindly refresh digests.
- Stop unauthorized dangerous actions, overwriting user edits, and actions requiring missing environments; native tools and project systems enforce runtime permissions.
- Known failures, unresolved Critical findings, unfinished obligations, or missing/stale necessary acceptance block completion. Set Known blockers: present for those gaps.
- For tracked records with no blockers, run `.p2t2c/bin/p2t2c archive --proposal SP-... --json` once (existing standard also retains `archive --spec NNN-name --json`). Use the project wrapper when one exists. Do not precede closure with stacked structural, readiness, repository-wide validation, or `sot lint`; Archive reuses internal checks without rerunning project tests.

## On Demand References

- Current SPs live in docs/proposals/; standard design and tasks live in docs/specs/.
- Fields, Hooks integration, and on-demand core skills: P2T2C_README.md, .p2t2c/templates/core/TOOL_INTEGRATION.md, and .p2t2c/skills/{sot-authoring,r2-decision,spec-verify,handoff}/SKILL.md.
- Full governance: docs/sot/governance/P2T2C_GOVERNANCE.md.
- Only work with an existing CPK/run uses legacy context/status/evidence/verify/close. Do not convert configuration or evidence.
- Read `docs/sot/_history/`, cold archive, raw legacy output, or migration records only for the corresponding recovery, conflict, or audit.
