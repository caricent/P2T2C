# P2T2C Core Workflow

P2T2C means Proposal-to-Truth-to-Code. Version 0.18 helps one person and AI deliver quickly and reliably: agree on the goal, read SOT scaled to corpus size, work continuously with necessary checks, then deliver with minimal records. The model chooses methods, tools, and record shape without reconfirming clear decisions.

## Everyday Work

Read compact domain SOT files directly (< 15 KB, or active prose < 30 KB); for larger SOT corpora, route via a derived index and `p2t2c sot search|outline|read --compact --with-deps` to load exact clauses, same-file `INV-*` invariants, and core dependencies. Repair ordinary failures within authorization; ask the user only for missing business decisions or explicit action authorization.

Match checks to impact. Reuse applicable results; relevant changes or new failures trigger affected reruns. Avoid full regression after every step and invented tests for low-impact text edits. Necessary project checks remain binding; known failures and missing necessary acceptance cannot be called complete.

## Tiered Records (Zero-Doc → Single SP → Standard Trio)

- **R0 (Read-only / Plans)**: No workflow artifact.
- **R1-Direct (Zero persistent SP)**: Clear, reversible, single-session R1 strictly obeying existing SOT with no cross-session handoff or separate design needs no SP file; cite applicable `RULE-*` and check scope in the commit/PR or delivery summary.
- **compact v2 (Single SP, stable)**: Tracked or cross-session R1 and lightweight R2 needing no separate design doc. Keeps only `docs/proposals/SP-*.md`, starts R1 directly in `work_status: in_progress` with a concise 4-field Completion (`Tests`, `Verify`, `Known blockers`, `Summary`; `Dangerous operations` optional), and supports multi-file `truth_refs`.
- **standard v1 (SP + design.md + tasks.md)**: Architectural R1 or major R2 needing dedicated design/migration docs; optional boilerplate sections (`Non-goals`, `Open questions`, etc.) may be omitted instead of writing `- None`.

```bash
# Tracked R1 (compact v2)
.p2t2c/bin/p2t2c create --id SP-20261128-small-fix --shape compact --risk R1 --json

# Lightweight R2 (single or multiple --truth-ref)
.p2t2c/bin/p2t2c create --id SP-20261128-rule-change --shape compact --risk R2 \
  --truth-ref docs/sot/billing/BILLING.md --truth-ref docs/sot/product/CHECKOUT.md --json

# After user decision and SOT update: sync manifest + auto-bind SHA-256 digests
.p2t2c/bin/p2t2c sot sync
.p2t2c/bin/p2t2c bind-truth --proposal SP-20261128-rule-change --decision-ref user-20261128 --json
```

Omitting `--shape` retains `standard` for compatibility.

## Archive Once for Tracked Closure

R1-Direct needs no archive. For tracked records, update completion facts and invoke Archive once (or use the project wrapper):

```bash
.p2t2c/bin/p2t2c archive --proposal SP-20261128-small-fix --json
```

Existing standard may also use `archive --spec NNN-change --json`. Archive includes document checks, so do not precede it with `validate-docs`, `--ready`, repository-wide validation, or `sot lint`. It runs no project tests, review, CI, or release smoke and produces no extra evidence report. Completed records support idempotent retry and are not reopened by later SOT changes.

## SOT Architecture and Native Tooling

Current rules live only in `docs/sot/**` (excluding cold history in `docs/sot/_history/` and derived indexes) across four layers: active prose (single-domain ownership, revised in place), `INV-*` global invariants, exact/machine resources (`*_RESOURCES.md` or `kind: "exact_resource"`), and cold history. `docs/sot/manifest.yaml` is project-owned, seeded on fresh install, and excluded from static release checksums.

```bash
.p2t2c/bin/p2t2c sot search <query>
.p2t2c/bin/p2t2c sot outline docs/sot/...md
.p2t2c/bin/p2t2c sot read RULE-ID [ID2...] --compact [--with-deps [1|2]] [--max-chars 24000]
.p2t2c/bin/p2t2c sot sync [--check] [--index]
.p2t2c/bin/p2t2c sot refresh-manifest [--check]
.p2t2c/bin/p2t2c sot index [--out docs/sot/INDEX.md] [--check]
.p2t2c/bin/p2t2c sot lint [--profile advisory|strict]
```

`sot sync` atomically refreshes the manifest, refreshes the derived index when configured, and runs core integrity checks (unique multi-segment IDs, no dangling active references, no `Status: Superseded` blocks). Prose budgets (default advisory 25,000 chars), anti-stacking, and temporary-noise checks remain configurable via optional `.p2t2c/sot_policy.yaml` in `advisory` or `strict` mode.

## On Demand Maintenance and Upgrades

Fresh installs seed a clean core-only `.p2t2c/project_config.yaml` without duplicating legacy `methodology` rules. Use `validate-docs --proposal`, `--ready`, `expand`, and `recover` on demand.

Ordinary upgrades preserve project-owned configuration, SOT, active records, and legacy bytes without moving project documents. For project-owned `docs/sot/manifest.yaml`, upgrade transactionally backs it up and syncs only managed governance entries and cold-history roots with byte-exact rollback. Supported downgrade paths reject incompatible records (including completed compact, compact R2, and multi-file `truth_refs`) before replacing runtime files; open 0.14.x CPK/run work continues through the legacy engine.
