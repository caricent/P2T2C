# Changelog

All notable changes to P2T2C are documented here.

## 0.20.0 - 2026-11-28

- Split Legacy 0.14.x completely out of the main distributable release roots (`DEC-GOV-024`, `RULE-GOV-015`, `RULE-GOV-020`): moved the 34 legacy 0.14.x files (4,413 lines: `p2t2c_evidence.pl`, `p2t2c_context.pl`, `p2t2c_run.sh`, `p2t2c_close.*`, `p2t2c_verify.pl`, `defaults.yaml`, legacy prompts/skills/schemas/templates, `adaptive-v2-scenarios.md`), `docs-migrate`, archived `Checker.pm`, historical pre-0.20 migration guides (`0.1.0`–`0.19.0`), and old `docs/reference/` records into repository-level `legacy-compat/` with standalone CLI `legacy-compat/bin/p2t2c_legacy_upgrade.sh` (`--check`, `--close`, `--context`, `--verify`, `--migrate-docs`, `--upgrade-to`); moved behavioral eval rubrics to repository-level `evals/`.
- Converged the main release package from 112 managed files down to **30** (-73%): unified `.p2t2c/bin/p2t2c` as a single zero-dependency Perl CLI (`create`, `bind-truth`, `archive`, `validate-docs`, `recover`, `compatibility`, `sot`, `check`, `runtime-guard`), consolidated safe-FS primitives, journaled document transactions, and pure-core integrity checking into `P2T2C::Documents`, and kept `.p2t2c/bin/check_p2t2c.sh` as a 6-line compatibility wrapper.
- Retired the `p2t2c expand` transaction engine (`RULE-GOV-016`, `RULE-GOV-025`): because `compact v2` natively supports both tracked R1 and lightweight R2 (including multi-file `truth_refs` and `p2t2c bind-truth`), staged 3-file format-expansion transactions are no longer needed; architectural initiatives use `p2t2c create --shape standard`. Invoking `p2t2c expand` returns an explicit exit-4 retirement message while historical `expand` journals remain readable during upgrades.
- Hardened `p2t2c_upgrade.sh` with a zero-write active-legacy guard (blocking targets with open `.p2t2c/runs/*`, `CPK-*`, `CR-*`, `ADR-*`, `submit_proposals/SP-*`, or `specs/*/spec.md|work.md` and directing them to `legacy-compat/`) plus exhaustive transactional cleanup of retired pre-0.20 managed paths via `.p2t2c/migrations/0.19.0-to-0.20.0.md` with byte-exact rollback to `0.15.0`.

## 0.19.0 - 2026-11-28

- Added deterministic code-to-SOT binding and impact/drift engine (`DEC-GOV-023`, `RULE-GOV-017`, `RULE-GOV-018`, `RULE-GOV-024`): optional `applies_to` (glob patterns including global `**`), `aliases`, and `verify` fields on `docs/sot/manifest.yaml` entries (preserved across `refresh-manifest` / `sync` and path-validated by `Checker.pm`), plus `p2t2c sot impacted [<paths...>] [--staged|--base REF] [--with-clauses] [--max-chars N]` and `p2t2c sot drift [<paths...>] [--staged|--base REF]`.
- Upgraded `p2t2c sot search` with `aliases` weighting and CJK 2-gram / multi-term fuzzy fallback when exact AND matching yields no hits, while preserving zero-hit precision for unknown single ASCII tokens and exact-resource/cold-history exclusions.
- Added lossless cold-retirement helper `p2t2c sot retire <ID> --to docs/sot/_history/...md [--replaced-by ID] [--dry-run|--apply]`, blocking whenever external active bare references remain and otherwise preserving verbatim text in cold history, removing the active block cleanly, and running `p2t2c sot sync`.
- Shipped four focused on-demand core skills (`sot-authoring`, `r2-decision`, `spec-verify` for clean-context Diff x SOT adversarial verification, and `handoff`), expanded `TOOL_INTEGRATION.md` with Claude Code `PostToolUse`, Git Hook, and CI recipes, upgraded SOT/rule templates with counter-example and acceptance anchors, and updated `.p2t2c/evals/core-v2-scenarios.md` with a 6-scenario behavioral evaluation rubric.

## 0.18.0 - 2026-11-28

- Eliminated fresh-install config split-brain (`DEC-GOV-022`): seeded `.p2t2c/project_config.yaml` is now pure core-only without duplicating legacy `p2t2c-adaptive-v2` `methodology` blocks, and `Checker.pm` gates legacy advisory warnings on actual legacy `CPK/CR/specs` artifacts while `.p2t2c/defaults.yaml` preserves full 0.14.x upgrade compatibility.
- Established four-tier record persistence (`RULE-GOV-001`, `RULE-GOV-016`, `RULE-GOV-019`, `RULE-GOV-025`, `RULE-GOV-026`): added `R1-Direct` (no SP file needed for clear, reversible single-session R1), promoted `compact v2` from `trial` to `stable` supporting both tracked R1 and lightweight R2, started R1 compact in `work_status: in_progress` with optional `Dangerous operations`/`Authorization ref` completion fields, and made boilerplate standard v1 sections (`Non-goals`, `Interfaces and data flow`, `Data or migration design`, `Risks and trade-offs`, `Open questions`) optional.
- Added multi-file R2 Truth binding (`truth_refs`/`truth_digests` inline arrays validated against both `docs/sot/manifest.yaml` and disk bytes) plus transactional `p2t2c bind-truth --proposal SP-... --decision-ref REF` to compute and bind current SOT digests without hand-copying SHA-256 values, backed by downgrade compatibility guards.
- Upgraded `p2t2c sot` with single-step `p2t2c sot sync [--check] [--index]` (manifest refresh + optional derived index + core integrity check) and budgeted `p2t2c sot read --with-deps [1|2] [--max-chars N]`, plus corpus-size adaptive SOT reading guidance (`RULE-GOV-017`).

## 0.17.0 - 2026-11-28

- Established a four-layer SOT architecture contract (`RULE-GOV-004`, `RULE-GOV-009`, `RULE-GOV-017`, `RULE-GOV-024`, `DEC-GOV-021`): single-domain active prose revised in place, `INV-*` global invariant blocks, isolated exact/machine resources (`*_RESOURCES.md` or `kind: "exact_resource"`), and first-class `docs/sot/_history/` cold history with a lossless three-step cold-retirement protocol.
- Retired superseded historical DEC blocks (`DEC-GOV-014`, `DEC-GOV-015`, `DEC-GOV-016`) from active `P2T2C_GOVERNANCE.md` and moved `P2T2C_GOVERNANCE_HISTORY.md` into `docs/sot/_history/governance/` with transactional obsolete-path cleanup on upgrade.
- Added zero-dependency pure-Perl `P2T2C::SOT` and `p2t2c sot` CLI (`search`, `outline`, `read --compact`, `refresh-manifest`, `index`, `lint`) that slices clauses directly from standard Markdown headings without manual HTML boundary comments and decouples compact AI routing indexes from `docs/sot/manifest.yaml`.
- Upgraded `Checker.pm`, `Documents.pm`, and `DocsMigration.pm` to natively support multi-segment `RULE-*`/`DEC-*`/`INV-*` IDs, recognize `docs/sot/_history/**` and `# DERIVED / DO NOT EDIT` index files, and enforce core structural integrity (unique IDs, no dangling active bare references, no active `Status: Superseded`).
- Added optional `.p2t2c/sot_policy.yaml` (template in `.p2t2c/templates/truth/sot_policy.example.yaml`) for tiered `off`/`advisory`/`strict` anti-entropy checks (per-file prose char budget, `Partially superseded`, stacked amendment banners, temporary noise patterns, custom forbidden terms, and derived index freshness) without attaching to everyday `archive`.
- Moved `docs/sot/manifest.yaml` to install-seeded project ownership (excluded from static release checksums; seeded from `.p2t2c/templates/truth/manifest.example.yaml` on fresh install; upgrades transactionally back up and sync only managed governance entries and cold-history roots with byte-exact rollback).

## 0.16.0-rc.1 - 2026-11-09

- Release candidate for fast, reliable solo collaboration with AI. Prefer compact for eligible simple R1 in supported integrations; retain standard elsewhere and when create omits its shape. Scope is P2T2C templates and isolated tool validation; consumer repository integration is excluded. No stable-release or fixed-speed claim.
- Clarified model-owned methods, applicable-rule reading, impact-appropriate checks, evidence reuse, effective authorization, and truthful completion. Normal closure archives once without stacked diagnostic checks. Removed mandatory long-term comparative trials; SOT writing guidance remains advisory.
- Added compact proposal v2, mechanical creation, targeted validation/readiness, proposal-based Archive, explicit recovery, and source-bound expansion into standard v1 with the same SP identity. No tasks v2 or mandatory acceptance matrix.
- Added target-bound, recoverable document transactions with before/after validation and concurrent-edit preservation. Successful transactions discard their payload copies; unresolved conflicts retain recovery material.
- Preserved standard archive --spec JSON and existing legacy configuration/evidence. Supported runtime replacement holds the document mutation lock and rejects incompatible records before downgrade, including completed compact.
- Added bilingual contract, safety, and fault tests; the complete release regression passed.
- Kept proposals/specs as empty template entry points with README files only; moved completed framework maintenance records outside the template repository.

## 0.15.0 - 2026-08-31

- Replaced the unreleased assurance-heavy candidate with an OpenSpec-inspired core: optional Explore, Propose, Apply, optional Verify, and Archive.
- Reduced new-work documents to `docs/proposals/SP-*` plus `docs/specs/<change>/{design.md,tasks.md}`; SOT remains the only current behavioral authority and Decision Records replace active ADR files.
- Added lightweight document validation and an Archive command that only marks tasks completed after known blockers clear; it runs no tests, review, CI, release smoke, or evidence projection.
- Added explicit, journaled `docs-migrate` dry-run/apply/rollback for byte-preserving cold archival and reference rewriting; normal upgrade never moves project documents.
- Preserved adaptive-v2 CPK v3, event v1, receipt v1/v2, context/evidence/verify/close, and frozen 0.14.x upgrades for active legacy work.

## 0.14.1 - 2026-08-27

- Added bounded deterministic `context`, `status`, and `evidence summary` views, managed defaults plus a compact project-owned configuration overlay, and three phase skills so routine Agents load only the active decision surface while exact Truth and cold evidence remain authoritative.
- Added receipt v2 with content-addressed evidence sidecars and cold failure logs while preserving historical inline receipt v1 closures without rewriting them.
- Replaced repeated checker parsing with a one-process index and narrowly scoped closed-proof cache; added coverage-aware batch verification with explicit `read_only`, `parallel_group`, and `covers` command metadata.
- Split release smoke into `contract`, `security`, `transaction`, `migration`, `locale`, and `all`; language-neutral behavior runs once only after exact parity, while locale and migration workers run EN/CN in isolated parallel workspaces with quiet retained failure logs.
- Added a registry-driven `smoke-daily` changed-path selector while keeping `all` as the only release proof; bounded sanitized failure tails, global worker barriers, and executable registry checks prevent hidden dispatch or log amplification.
- Added deterministic managed-file mode policy and transactional same-byte mode repair; install/upgrade rollback tests now compare the entire target path, byte, and mode inventory outside transaction-report directories.
- Hardened install/upgrade leaves and transactions: owner/nlink/mode checks reject hardlinks, checksum-frozen source and parent identities are revalidated through relative `O_NOFOLLOW` reads, destination parents are frozen before relative atomic writes, and unified failure/signal traps restore the complete pre-mutation target state.
- Replaced large-file race timing with bounded marker-only test pauses that never skip validation, and set release proof to three global lanes (`transaction`, `contract→migration`, `security→locale`) so the worker cap remains three while preserving focused security coverage.
- Added a digest-pinned, byte-exact 0.14.0 release fixture and real 0.14.0-to-0.14.1 upgrade/rollback coverage, while retaining the 0.13 long-hop and protecting project configuration, historical artifacts, active runs, cache state, and evidence sidecars.
- Kept `methodology.profile: p2t2c-adaptive-v2`; this release does not include the deferred 0.14.1-C Agent dispatch, model-routing, review-capsule, or compaction experiments.

## 0.14.0 - 2026-08-26

- Added orthogonal `execution_shape: spike | bounded | architectural` routing while retaining R0/R1/R2 Truth authority and Gate A/B controls.
- Replaced fixed R1/R2 document ceremony with schema v3 adaptive artifacts: zero-document R0 by default, one CPK for bounded R1, optional `work.md` for architectural work, and complete Truth/audit controls for R2.
- Added SHA-bound JSONL execution and review evidence, deterministic schemas, runner and atomic closure commands, Truth ref+digest, Gate A/B exploration controls, ownership-batch/re-review evidence, total path mapping, stale-evidence rejection, and controller-only Agent fan-out rules.
- Added `.p2t2c/managed-files.txt` as the shared install, upgrade, checksum, lock, and required-asset inventory; source checksums are verified before apply and failed post-apply validation automatically restores the prior state.
- Shipped adaptive-v2 in advisory rollout mode pending real 0.13-versus-v2 Agent A/B results; the checked-in 3×3 scenarios are definitions, not claimed results or a reason to promote required enforcement.
- Added project-owned required-mode configuration for the bilingual release roots, including complete full/root-smoke and governance profiles; installed projects still start from the advisory example with an upward catch-all mapping.
- Added bilingual install/upgrade and evidence smoke coverage without adding Superpowers as a runtime dependency, while preserving project-owned configuration and historical schema v2 artifacts.

## 0.13.0 - 2026-07-10

- Added a native Truth-governed execution method layer: design refinement, risk-aware TDD, root-cause debugging, independent review, and workspace isolation.
- Added `RULE-GOV-014` and `RULE-GOV-015`, optional `methodology` project config with required/advisory enforcement, and schema_version 2 CPK/CR templates with method evidence plus `verification_policy: fresh_pass`.
- Wired method skills into prompts, install/upgrade managed paths, release smoke tests, and the `0.12.0-to-0.13.0` migration while keeping historical projects compatible in advisory mode.
- Recorded Superpowers methodology attribution without adding an upstream plugin dependency.

## 0.12.0 - 2026-06-10

- Replaced the seven-stage per-task workflow with five-stage risk routing: Intent Admission, Risk Routing and Truth, Work Batch Execution, Verification and Repair, and Drift and Closure.
- Added R0/R1/R2 contracts, persistent `docs/change_packs/CPK-*`, compact R1/R2 execution trios, and mandatory `docs/closure/CR-*` verification summaries.
- Retired current-workflow requirements for code Rule anchors, per-line EARS Rule tags, phase maps, per-task Actual results, and `Acceptance scope`.
- Added CPK/spec/CR contract validation, Gate A pending enforcement, bounded repair guidance, release-root parity checks, and the `0.11.0-to-0.12.0` migration.

## 0.11.0 - 2026-05-29

- Added single_task acceptance self-reporting: every task records `Acceptance scope:` and any retried or stopped failure records a triage label plus retry count.
- Added R1/R2/R3 to Prompt 05 for task-chain acceptance merging, environment-failure single retry discipline, and four-label failure triage.
- Added `RULE-GOV-013` to both release roots and let `check_p2t2c.sh` generate phase maps that include it for `single_task` and `acceptance`.
- Updated execution task templates, migration notes, install/upgrade file lists, checksums, and locks for the `0.11.0` release.

## 0.10.1 - 2026-05-24

- Refined Gate A routing after SP-to-CPK generation: SPs that do not require SoT/ADR changes stay on Fast Path and generate CPK directly, while SPs that require SoT/ADR changes enter Gate A with explicit human decision options.
- Added `SoT / ADR change required` and `Gate A required` routing fields to the Change Pack template and updated prompts 02/03/04 so execution docs can proceed without Gate A only when existing SoT/ADR already cover the SP.
- Renamed the Gate A label in manifests and project config templates to applying SoT/ADR changes.
- Applied the change to both English and Chinese release roots; bumped both to `0.10.1` with migration note `0.10.0-to-0.10.1.md`.

## 0.10.0 - 2026-05-24

- Allowed AI-assisted Submit Proposal drafting to create or update `docs/submit_proposals/SP-*.md` before Gate A; pre-Gate-A write restrictions now explicitly apply to Truth, ADRs, execution docs, code, tests, and database files instead of the SP draft itself.
- Changed Gate A handling so AI presents a bounded decision option list after Change Pack generation and waits for a human-selected option before applying Truth changes.
- Updated both English and Chinese release roots, including SP docs, Change Pack template, prompts 02/03, governance docs, install/upgrade/check scripts, and migration note `0.9.0-to-0.10.0.md`.
- Relaxed `check_p2t2c.sh` so installed projects with project-owned `SP-*.md` or `ADR-*.md` instance files no longer fail the shared workflow check.

## 0.9.0 - 2026-05-22

- Added `RULE-GOV-012` phase-scoped reading and Active/History layering: each Active governance rule declares a `Phases` field, and the AI reads only the rules a phase needs instead of the whole governance file. The per-phase rule list is generated by `make check` into `.p2t2c/generated/phase_rules.txt` and is never hand-maintained.
- Split each governance file into a lean Active layer (`P2T2C_GOVERNANCE.md`, keeping only Phases/Rule/Validation/Stop-the-line) and a new History layer (`P2T2C_GOVERNANCE_HISTORY.md`, holding lifecycle metadata and the superseded `RULE-GOV-005`). The History file is in `forbidden_default_reads`.
- Updated the SoT integrity scan (`RULE-GOV-009`) to scan the Active and History layers combined, so the split keeps a single machine-checkable lifecycle graph.
- Updated the Rule Block template, `docs/sot/manifest.yaml` (phases list, phase_rule_map, governance_history), `P2T2C_AGENTS.md` (phase-scoped reading order and stage `Phase token` column), and prompts `02`–`06` (per-phase governance reading note).
- Applied the change to both release roots; bumped both to `0.9.0` with migration note `0.8.1-to-0.9.0.md`. Governance-structure and reading-mechanism change only; no workflow semantics change.

## 0.8.1 - 2026-05-21

- Disambiguated the `CP` abbreviation, which previously meant both Change Proposal and Change Pack. Submit Proposal is now `SP`; Change Pack is now `CPK`.
- Renamed `docs/change_proposals/` to `docs/submit_proposals/`, `CP_TEMPLATE.md` to `SP_TEMPLATE.md`, and the proposal instance prefix from `CP-` to `SP-`.
- Renamed `.p2t2c/templates/change_pack/` to `.p2t2c/templates/change_packs/`.
- Updated governance stage table, AGENTS/README abbreviation notes, ownership, manifests, and check/install/upgrade scripts to the new naming. Naming-only change; no workflow semantics change.

## 0.8.0 - 2026-05-21

- Added `RULE-GOV-009` rule identifier integrity: `make check` now scans `docs/sot/**` for duplicate RULE-IDs, dangling lifecycle references, broken bidirectional supersede links, and superseded-yet-Active rules.
- Added `RULE-GOV-010` code-to-Truth back-reference anchors: implementing code carries a pointer-only `Implements: RULE-...` comment; the scan is soft and runs only when a `src/` tree exists.
- Added `RULE-GOV-011` EARS acceptance binding: each EARS acceptance statement and task acceptance step names the rule identifier it verifies.
- Updated truth, spec, and tasks templates and the execution-pack prompt to project the new rules.

## 0.7.0 - 2026-05-20

- Renamed installed P2T2C entry files to `P2T2C_README.md` and `P2T2C_AGENTS.md`.
- Moved release metadata files under `.p2t2c/` to avoid project-root filename conflicts.
- Stopped installing a root-level Makefile; project checks run through `.p2t2c/bin/check_p2t2c.sh`.

## 0.6.0 - 2026-05-20

- Moved internal prompts, templates, scripts, and migration notes under `.p2t2c/`.
- Kept installed project-root P2T2C work surfaces focused on `docs/` and `specs/`.
- Added safe upgrade handling for removing unchanged legacy root-level internal assets.

## 0.5.0 - 2026-05-19

- Prepared the bilingual P2T2C release selector for public MIT publication.
- Published independent English and Chinese release roots with checksums, upgrade metadata, install scripts, and governance checks.
- Added safe install and upgrade flows with dry-run, conflict detection, lock files, and rollback support.
