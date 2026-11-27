---
name: p2t2c-handoff
description: Record minimal resumable continuation state inside the main work record only when work spans sessions, days, or parallel agents.
---

# Minimal Resumable Handoff

Load only when work cannot finish in the current session, must resume across sessions/machines, or hands off across parallel agents. Never write placeholder handoffs for single-session work.

## Where to Write

- compact v2: Append a brief `## Continuation` section in the active `docs/proposals/SP-*.md`.
- standard v1: Record inside the active `docs/specs/<NNN-change>/tasks.md`.
- Never create a separate `HANDOFF.md` or external state service.

## Keep Only 5 High-Signal Facts

1. **Workspace state**: Branch name, latest commit (if any), uncommitted file ownership, and unsynchronized status (never implicitly commit/push).
2. **Verified vs unverified scope**: Commands actually run and still valid, plus exact unverified environments or paths.
3. **Active blockers / pending decisions**: Missing environments, pending R2 Decision Brief summary, or known failures (with `Known blockers: present`).
4. **Exact next action**: The first concrete step and target file for the next session.
5. **Parallel write ownership (multi-agent only)**: Non-overlapping path ownership per worker and the single integration owner.
