# Tool Integration Guidance

Project entry files are project-owned and never overwritten by the installer. Keep project-specific permissions, build commands, and required acceptance checks, and add a short pointer to P2T2C_AGENTS.md instead of copying full governance or per-model scripts.

Suggested routing snippet for project entry files:

> Workflow rules live in P2T2C_AGENTS.md; current behavioral rules live only in docs/sot/** (excluding cold history and derived indexes). Read small domain SOT files (< 15 KB) directly; for larger corpora, use the derived index and `.p2t2c/bin/p2t2c sot search|outline|read --compact --with-deps` to load exact clauses and invariants. Keep single-domain ownership, revise in place, retire superseded text losslessly to `docs/sot/_history/`, and run `.p2t2c/bin/p2t2c sot sync` after SOT edits. The model chooses implementation, diagnosis, and checks. Clear, reversible single-session R1 (R1-Direct) needs no workflow file; tracked R1 and lightweight R2 prefer one compact v2 SP (bound via `p2t2c bind-truth`); architectural work uses standard v1. Stop unresolved R2 with a crisp Decision Brief; missing required acceptance blocks completion; archive tracked records once without stacked diagnostic commands or `sot lint`.

Codex, Claude Code, and Cursor project entries should point to the same authority rather than maintaining parallel copies. As project SOT grows, enable `.p2t2c/sot_policy.yaml` (template in `.p2t2c/templates/truth/sot_policy.example.yaml`) and run `p2t2c sot lint` in CI. Verify new sessions on real task paths rather than asking the model to recite rules.
