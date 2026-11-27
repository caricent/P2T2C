# Tool Integration and Harness Hooks Guide

Project entry files are project-owned and never overwritten by the installer. Keep project-specific permissions, build commands, and required acceptance checks, and add a short pointer to `P2T2C_AGENTS.md` instead of copying full governance or per-model scripts.

## 1. Shared Entry Snippet (Codex / Claude Code / Cursor / Antigravity)

> Workflow rules live in `P2T2C_AGENTS.md`; current behavioral rules live only in `docs/sot/**` (excluding cold history and derived indexes). Before editing mapped code, run `.p2t2c/bin/p2t2c sot impacted <paths> --with-clauses` to surface affected `INV-*`/`RULE-*` and suggested verify commands deterministically; read small domain SOT files (< 15 KB) directly, or use the derived index and `p2t2c sot search|outline|read --compact --with-deps` on larger corpora. Run `.p2t2c/bin/p2t2c sot sync` after SOT edits and `p2t2c sot retire` for lossless cold retirement. Clear reversible single-session R1 (R1-Direct) needs no SP file; tracked R1 and lightweight R2 prefer compact v2 (bound via `p2t2c bind-truth`); architectural work uses standard v1. Stop unresolved R2 with a Decision Brief; run clean-context Diff x SOT verification (`.p2t2c/skills/spec-verify/SKILL.md`) for high-risk R1 and all R2; archive tracked records once.

## 2. Deterministic Harness Hooks and Git / CI Integration (Recommended)

Offload mechanical SOT synchronization and drift checks to deterministic hooks instead of repeating prompt reminders:

### Claude Code / PostToolUse-Capable Harnesses (`.claude/settings.json` example)

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "bash -lc 'if git status --porcelain docs/sot | grep -q .; then ./.p2t2c/bin/p2t2c sot sync --json >/dev/null; fi'"
          }
        ]
      }
    ]
  }
}
```

### Git `pre-commit` / `pre-push` Hook Example

```bash
#!/usr/bin/env bash
set -euo pipefail
./.p2t2c/bin/p2t2c sot sync --check
./.p2t2c/bin/p2t2c sot drift --staged
```

### Project CI Gate Example

```bash
./.p2t2c/bin/p2t2c sot lint --profile strict
./.p2t2c/bin/p2t2c sot drift --base origin/main
```

## 3. On-Demand Core Skills

- `.p2t2c/skills/core/SKILL.md`: Everyday core workflow summary.
- `.p2t2c/skills/sot-authoring/SKILL.md`: Four-layer SOT authoring, `applies_to` bindings, and lossless retirement.
- `.p2t2c/skills/r2-decision/SKILL.md`: R2 Decision Brief and `bind-truth` loop.
- `.p2t2c/skills/spec-verify/SKILL.md`: Clean-context Diff x SOT verification for high-risk R1 and all R2.
- `.p2t2c/skills/handoff/SKILL.md`: Minimal cross-session / multi-agent continuation protocol.

Verify new sessions on real task paths rather than asking the model to recite rules.
