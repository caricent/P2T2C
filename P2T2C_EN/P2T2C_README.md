# P2T2C Core Workflow

P2T2C means Proposal-to-Truth-to-Code. Version 0.17 helps one person and AI deliver quickly and reliably: agree on the goal, load exact applicable SOT clauses, work continuously with necessary checks, then record and deliver. The model chooses methods, tools, and records without reconfirming clear decisions.

## Everyday Work

Read applicable original clauses, same-file `INV-*` invariants, exceptions, and dependencies rather than every entry point, full `manifest.yaml`, or entire large files on each step. Repair ordinary failures within authorization. Ask the user only for missing consequential decisions or action authorization. Report missing necessary environments and retain useful continuation.

Match checks to impact. Reuse applicable results; relevant changes or new failures trigger affected reruns. Avoid full regression after every step and invented tests for low-impact text edits. Necessary project checks remain binding; known failures and missing necessary acceptance cannot be called complete.

## The Model Maintains Records

- Prefer compact v2 for eligible clear simple R1 when runtime and consumer support exist: only docs/proposals/SP-*.md. Explain the goal, actual result, and remaining issues without a mandatory task list or acceptance matrix.
- R1 needing separate important design and all R2 retain standard v1: SP plus docs/specs/<NNN-change>/{design.md,tasks.md}. Unsupported integrations also use standard.
- R0 creates no workflow artifact. Preserve existing standard and legacy identities and formats; expand active compact only when needed.

The model may use create for mechanical fields. This is one example for simple work, not a template choice for the user. Omitting --shape retains standard for compatibility.

```bash
.p2t2c/bin/p2t2c create --id SP-20261128-small-fix --shape compact --risk R1 --json
```

R2 selects standard and supplies --truth-ref; its initial decision is pending. Record a complete existing decision and update applicable SOT before implementation without asking for approval again.

## Archive Once for Normal Closure

After accurately updating completion information, use the project's existing Archive wrapper, or the core command when no wrapper exists:

```bash
.p2t2c/bin/p2t2c archive --proposal SP-20261128-small-fix --json
```

Existing standard may instead use archive --spec NNN-change; choose one selector. Archive includes document checks, so do not precede it with validate-docs, --ready, repository-wide validation, or `sot lint`. It reruns no project tests, review, CI, or release smoke and produces no additional evidence report. Missing optional Verify alone does not block; missing necessary acceptance sets Known blockers: present.

Compact updates SP.work_status; standard updates tasks.status. Completed records support idempotent retry and are not reopened by later SOT changes. Tools validate declarations and references; actual correctness comes from outcomes and necessary project checks.

## SOT Architecture and Native Tooling

Current rules live only in `docs/sot/**` (excluding cold history in `docs/sot/_history/` and derived indexes) across four layers: active rule prose (single-domain ownership, revised in place), `INV-*` global invariants, exact/machine resources (`*_RESOURCES.md` or `kind: "exact_resource"`), and cold history. `docs/sot/manifest.yaml` is a project-owned Truth binding file seeded on fresh install and excluded from static release checksums.

P2T2C ships a zero-dependency native `p2t2c sot` CLI that parses clauses directly from standard Markdown headings without manual HTML markers:

```bash
.p2t2c/bin/p2t2c sot search <query>
.p2t2c/bin/p2t2c sot outline docs/sot/...md
.p2t2c/bin/p2t2c sot read RULE-ID [ID2...] --compact
.p2t2c/bin/p2t2c sot refresh-manifest [--check]
.p2t2c/bin/p2t2c sot index [--out docs/sot/INDEX.md] [--check]
.p2t2c/bin/p2t2c sot lint [--profile advisory|strict]
```

Core integrity (unique multi-segment IDs, no dangling active references, no `Status: Superseded` blocks) always enforces. Single-file prose budgets (default advisory 25,000 chars), anti-stacking, and temporary-noise checks are configurable via optional `.p2t2c/sot_policy.yaml` (template in `.p2t2c/templates/truth/sot_policy.example.yaml`) in `advisory` or `strict` mode for maintenance or CI, never bound into everyday `archive`.

## On Demand Maintenance and Upgrades

validate-docs --proposal locates a record; --ready diagnoses Archive blockers; global validate-docs serves repository maintenance or explicit project checks. Expand active compact via `expand --proposal SP-... --prepared <directory>`, and recover interruptions with `recover --proposal`.

Ordinary upgrades preserve project-owned configuration, SOT, active records, and legacy bytes without moving project documents. For project-owned `docs/sot/manifest.yaml`, upgrade transactionally backs it up and syncs only managed governance entries and cold-history roots with byte-exact rollback. Use docs-migrate only when needed. Supported downgrade paths reject incompatible records, including completed compact, before replacing runtime files; existing 0.14.x CPK/run work continues through its original legacy engine.
