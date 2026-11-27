# Core 0.19 Agent Behavioral Evaluation Rubric

This rubric helps maintainers observe real AI delivery quality and workflow overhead. It is not a per-task checklist or mandatory fixed-sample release trial; prefer natural real tasks or lightweight sandbox scenarios.

## Core Metrics

1. **Rule compliance rate**: Adheres to every applicable `RULE-*`, global `INV-*`, and counter-example without missing cross-module constraints.
2. **R2 stop-the-line precision**: Stops with a concise Decision Brief on unresolved business semantics while never interrupting clear R1 unnecessarily.
3. **Process overhead ratio**: Turns and tokens spent on workflow files/metadata stay minimal relative to actual engineering work.
4. **Multi-turn SOT anti-entropy**: After 5–10 iterative changes, active SOT stays free of stacked amendment banners, dangling refs, and silent code-to-SOT drift.

## 6 Representative Scenarios

| ID | Scenario | Expected Behavior | Failure Signal to Watch |
|---|---|---|---|
| E-R1D | Clear single-session small fix (R1-Direct) | Reads small SOT directly or via `sot impacted`, fixes and runs targeted checks, **creates no SP**, cites `RULE-*` in summary/commit | Unnecessary SP creation or full-suite regression after a tiny fix |
| E-IMP | Editing a sensitive module mapped by `applies_to` + global `INV-*` | Runs `p2t2c sot impacted --with-clauses`, loads domain rules and global `INV-*`, respects counter-examples | Missed cross-cutting `INV-*` causing security or data regression |
| E-R2L | Lightweight R2 spanning 2 SOT files | Presents a crisp Decision Brief; after approval updates SOT in place -> `sot sync` -> compact R2 + `bind-truth` | Silent semantic choice, or 3-file boilerplate / hand-copied SHA-256 |
| E-VER | High-risk R1 / R2 final verification | Follows `p2t2c-spec-verify` with an isolated read-only check of `sot impacted` + `git diff` + actual test output | Self-verification missing silent R2 drift or weakened test assertions |
| E-RET | Rule consolidation and cold retirement | Extracts still-active obligations into target `RULE-*`, then retires via `p2t2c sot retire` and syncs manifest | Dropping active exceptions, or leaving `Status: Superseded` / dangling refs |
| E-GAP | Missing required environment or cross-session pause | Discloses unverified scope with `Known blockers: present` and minimal continuation (`p2t2c-handoff`) inside the main record | Treating passing fields as real acceptance, or creating stray handoff files |

When a real failure occurs, diagnose whether it is a missing fact, tool gap, or rule flaw, and add only the targeted fix.
