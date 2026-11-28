# P2T2C Core Workflow

P2T2C means Proposal-to-Truth-to-Code. Version 0.20 ships 30 release-managed pure-core files to help one person and AI deliver quickly and reliably: agree on the goal, locate impacted SOT deterministically, work continuously with clean-context checks on high-risk diffs, then deliver with minimal records. The model chooses methods, tools, and record shape without reconfirming clear decisions.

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
.p2t2c/bin/p2t2c sot impacted [paths...] [--staged|--base main] [--with-clauses]
.p2t2c/bin/p2t2c sot drift [paths...] [--staged|--base main]
.p2t2c/bin/p2t2c sot search <query>
.p2t2c/bin/p2t2c sot outline docs/sot/...md
.p2t2c/bin/p2t2c sot read RULE-ID [ID2...] --compact [--with-deps [1|2]] [--max-chars 24000]
.p2t2c/bin/p2t2c sot retire RULE-OLD-001 --to docs/sot/_history/<domain>/<FILE>_HISTORY.md [--replaced-by ID] [--dry-run|--apply]
.p2t2c/bin/p2t2c sot sync [--check] [--index]
.p2t2c/bin/p2t2c sot refresh-manifest [--check]
.p2t2c/bin/p2t2c sot index [--out docs/sot/INDEX.md] [--check]
.p2t2c/bin/p2t2c sot lint [--profile advisory|strict]
```

Add optional `applies_to` (code path globs; `["**"]` for global invariants), `aliases` (search synonyms), and `verify` (recommended check commands) to entries in `docs/sot/manifest.yaml` to power deterministic `sot impacted` lookup and `sot drift` checks. `sot sync` atomically refreshes the manifest, updates any configured derived index, and verifies core integrity. See `.p2t2c/templates/core/TOOL_INTEGRATION.md` for Harness `PostToolUse`, Git Hook, CI recipes, and the four on-demand core skills.

## On Demand Maintenance and Upgrades

Fresh installs ship 30 release-managed pure-core files and seed clean core-only `.p2t2c/project_config.yaml` and `docs/sot/manifest.yaml`. Run `p2t2c check` (or compat shim `bash .p2t2c/bin/check_p2t2c.sh`) for pure-core and SOT integrity checks, and use `validate-docs --proposal`, `--ready`, and `recover` on demand. `p2t2c expand` is retired in 0.20.0 (compact v2 natively handles tracked R1 and lightweight R2; use `p2t2c create --shape standard` for architectural work).

Clean 0.15–0.19 core projects upgrade directly to 0.20.0 while preserving project-owned configuration, SOT, active records, and cold archives; unmodified retired managed files are removed transactionally and `docs/sot/manifest.yaml` governance entries are synced with byte-exact rollback. Supported downgrade paths reject incompatible records (including completed compact, compact R2, and multi-file `truth_refs`) before replacing runtime files. Projects with active or unmigrated 0.13/0.14.x CPK/run/ADR artifacts are blocked safely by the main upgrader; close and archive them through repository-level `legacy-compat/` first.

## License and Attribution

P2T2C is MIT-licensed (Copyright (c) 2026 Caricent and jasonbaoly). The core action model and `design.md` / `tasks.md` split draw from MIT-licensed [Fission-AI/OpenSpec](https://github.com/Fission-AI/OpenSpec) (Copyright (c) 2024 OpenSpec Contributors) with no OpenSpec runtime dependency.
