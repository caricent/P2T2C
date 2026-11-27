# Tool Integration Guidance

Project entry points are project-owned and are not overwritten by installation. Keep project-specific permissions, build requirements, and necessary acceptance, with a short route to P2T2C_AGENTS.md rather than duplicated governance or per-model recipes.

Suggested text for explicit project adoption:

> Use P2T2C_AGENTS.md for the workflow; only docs/sot/** (excluding cold history and derived indexes) defines current behavior. Prefer the project's derived index (when present) and `.p2t2c/bin/p2t2c sot search|outline|read --compact` to load exact applicable clauses, invariants, and dependencies rather than full `manifest.yaml` or entire large files. Keep SOT updates single-domain and in-place, extract active obligations before retiring prose to `docs/sot/_history/`, and run `p2t2c sot refresh-manifest`. The model chooses implementation, diagnosis, and checks and continues within clear authorization. Necessary project checks remain binding. Stop a change with unresolved new semantics; unmet necessary acceptance cannot complete. Preserve standard/legacy identity; the model prefers compact for eligible simple R1 when consumer wrappers support it. Match checks to impact, reuse applicable results, and archive once without stacking diagnostic commands or `sot lint`.

Codex, Claude Code, and Cursor entry points should reference the same authority instead of maintaining separate policies. As SOT grows, add `.p2t2c/sot_policy.yaml` (template in `.p2t2c/templates/truth/sot_policy.example.yaml`) and run `p2t2c sot lint` in project CI. Fresh-session validation observes a real task path rather than a recital of rules.
