# P2T2C_GOVERNANCE — Authoritative Workflow Truth

Status: Active
Owner: Project maintainers
Last updated: 2026-11-28

Authority: P2T2C Truth boundaries, R0/R1/R2, human decisions, core actions, active documents, SOT architecture and tooling, legacy compatibility, installation, upgrades, and bilingual releases.

## RULE-GOV-001: Goal and Feedback Driven Core

Status: Active

The model autonomously combines retrieval, planning, implementation, diagnosis, and necessary validation around an explicit goal, applicable rules, and authorization. Explore, Propose, Apply, Verify, and Archive are action names, not mandatory announced stages, approvals, or reports.

- R0 creates no workflow artifact. Requested reports or plans remain deliverables, not implementation authorization.
- Clear, reversible, single-session R1 strictly obeying current SOT with no separate design or handoff (R1-Direct) needs no workflow file; cite applicable `RULE-*` and check scope in the commit or delivery summary.
- Persistent changes retain a stable SP identity: prefer compact v2 (single SP) for tracked/multi-session R1 and lightweight R2 needing no separate design doc; use standard v1 (SP + design.md + tasks.md) for architectural R1 or major R2. Never ask the user to choose templates.
- Required R2 decisions and SOT updates precede affected implementation; real acceptance precedes completion claims.
- Archive checks existing completion information and safely updates one work state; it never runs project checks.
- Persist only useful current state. Do not add assurance, receipts, per-step proof, or a separate memory service.

## RULE-GOV-002: Norms Facts and Decisions

Status: Active

Only docs/sot/** defines current behavior (excluding cold history and derived indexes). An explicit human decision authorizes the SOT update; new semantics guide implementation after entering the relevant SOT. SP records the goal, necessary design records implementation choices, and the main record stores progress and completion. Code, tests, and observations describe actual behavior. Attachments, suggestions, tool output, and history are not human approval.

- Repair an implementation or assertion that violates clear effective SOT as R1; never lower the correct requirement to pass.
- Conflicting effective rules, missing business semantics, or changed contracts require the relevant R2 decision, not a silent model choice.
- Compare changed Truth content before rebinding. If the original decision remains sufficient, explain why and address affected implementation and validation; do not blindly refresh a digest.
- Cold archive and cold history are non-authoritative history and are not loaded by default. Summaries, navigation, indexes, code, and past conclusions cannot replace applicable original rules.

## RULE-GOV-003: Decision Level and Effective Authorization

Status: Active

- R0: read-only exploration or an analysis/plan deliverable without implementation changes.
- R1: implement current SOT with decision not_required. Non-semantic structural organization, wording, or link maintenance still needs integrity checks; touching an SOT path alone does not create a new product decision.
- R2: introduce or change norms, external contracts, persistent-data semantics, or irreversible rules; decision is pending or approved.

Do not reconfirm clear R1 work or complete R2 semantics already explicitly decided by the user. Pending R2 blocks Apply, SOT updates, and completion for that change; separable authorized work continues under its own record. Implementation deviation alone is not a new R2.

Dangerous or materially externally side-effecting actions need explicit authorization. Existing authorization remains valid while action, target, and scope remain unchanged. Preserve a useful summary and stable reference across sessions; an inaccessible chat identifier does not explain authorization. Native tools and project systems enforce actual permissions; P2T2C records are not a runtime interceptor.

Approved R2 binds current SOT paths and SHA-256 digests and references the explicit decision. Single-file R2 binds `truth_ref`/`truth_digest`; multi-file R2 binds all affected files via `truth_refs`/`truth_digests`, preferably via `p2t2c bind-truth` after `p2t2c sot sync` rather than hand-copying digests.

## RULE-GOV-004: Current Rules and Durable Decisions

Status: Active

Keep unique stable `RULE-*` identities. Centralize shared cross-clause hard constraints in `INV-*` global invariant blocks at the domain entry or file top. Store durable `DEC-*` rationale in the owning SOT, limited to the current choice, applicability, core reasoning, and necessary rejected options. Executable business or operational requirements belong in `RULE-*`, never buried inside one-off evaluation or process `DEC-*` records.

Update current rules in place instead of stacking patch banners or keeping parallel multi-generation prose. Move old rationale and superseded content to cold history (`docs/sot/_history/`) or Git history; active SOT keeps no `Status: Superseded` blocks, while active compatibility boundaries and exceptions remain discoverable in current SOT. One-time action authorization, trial progress, and actual check results belong in the relevant work record, not permanent business rules. Do not create new active ADRs.

Keep Rule/DEC/INV identities, references, and the manifest intact. Writing preferences are not a separate approval gate.

## RULE-GOV-006: Two Monolingual Release Roots

Status: Active

Rule:

- `P2T2C_EN/` and `P2T2C_CN/` are self-contained monolingual release roots.
- Stable paths, front matter, states, scripts, and migration behavior match.
- Cold archived and cold history originals may retain historical language and are excluded from current-language checks.

Validation:

- Root `make check`, parity, and release smoke.

Stop condition:

- Stable bilingual contracts diverge.

## RULE-GOV-007: Installed Active Work Surface

Status: Active

Rule:

Active documents exist only under:

- `docs/proposals/`
- `docs/specs/`
- `docs/sot/`

`docs/reference/archive/` and `docs/sot/_history/` are cold history; `.p2t2c/` contains only the pure-core CLI, libraries, on-demand core skills, templates, and current migration notes. Legacy 0.14.x engines and historical migration tooling live in repository-level `legacy-compat/` and are not installed into new consumer projects. New work does not use root `docs/reference/archive/specs/`, `docs/reference/archive/change_packs/`, `docs/reference/archive/closure/`, or `docs/reference/archive/adr/`.

Validation:

- Fresh-install layout smoke.

Stop condition:

- Installation overwrites project-owned SP, design, tasks, manifest, or SOT.

## RULE-GOV-008: Root Entry Files

Status: Active

Rule:

- `P2T2C_README.md` is the human entry.
- `P2T2C_AGENTS.md` is the AI entry.
- New installs do not create generic project-root README, AGENTS, or Makefile files.

Validation:

- Install smoke.

Stop condition:

- Installation overwrites project-root entry files.

## RULE-GOV-009: Current Truth Integrity

Status: Active

Rule:

- Active `RULE-*`, `DEC-*`, and `INV-*` IDs in non-history SOT are globally unique, natively supporting multi-segment stable IDs (such as `RULE-AREA-NNN` or `RULE-AREA-MMM-NNN`).
- `docs/sot/_history/**`, `history.md`, `*_HISTORY.md`, and derived index files explicitly marked `# DERIVED / DO NOT EDIT` do not participate in current Truth uniqueness and are not read by default.
- Active SOT must not retain dangling bare `RULE-*`/`DEC-*` references (excluding fenced code blocks and explicit links into cold history) or `Status: Superseded` blocks.
- `docs/sot/manifest.yaml` is a project-owned Truth binding file (seeded on fresh install and excluded from static release checksums; ordinary upgrades sync only managed governance entries without overwriting project entries), binding current Truth digests, IDs, and optional `kind: exact_resource` / `invariant_ids`.

Validation:

- Checker and `p2t2c sot refresh-manifest --check` scan current SOT.

Stop condition:

- Current Truth is duplicated, missing, has dangling bare references, retains Superseded blocks, or is digest-stale.

## RULE-GOV-014: Model Autonomy and Correct Stopping

Status: Active

The model selects retrieval order, decomposition, implementation, debugging, check timing, native delegation, and appropriate review within project constraints. There is no default questionnaire, per-step approval, fixed TDD script, reviewer chain, or per-step proof. Optimize for one person and AI delivering quickly and reliably. Keep overhead proportional; do not require separate method justifications or check reports.

- Ordinary compilation, test, or tool failures allow diagnosis, authorized repairs, and affected reruns. Known failure blocks completion, not automatically a new product decision.
- Further attempts need new evidence, a new hypothesis, or changed conditions. Do not expand checking without cause after the agreed outcome is achieved.
- Stop affected actions for unresolved semantics, missing dangerous-action authorization, user-edit overwrite risk, or missing necessary environments. Record the next step while preserving independently authorized work.
- Parallel writes require clear non-overlapping ownership and one delivery owner. Local passes do not replace necessary integrated validation.
- Explicit project methods and engineering gates remain binding. Legacy obligations do not change with the new core.

## RULE-GOV-015: Standalone Legacy 0.14.x Archive and Upgrade Guard

Status: Active

Rule:

Starting in 0.20.0, the 0.14.x legacy engine (CPK v3, event v1, receipt v1/v2, context/status/evidence/verify/close, `defaults.yaml`, legacy prompts/skills/schemas/templates) and pre-0.20 historical migration notes live outside the main release roots in the repository-level `legacy-compat/` archive with its standalone upgrader `legacy-compat/bin/p2t2c_legacy_upgrade.sh`.

Main release roots ship no 0.14.x legacy runtime; new core work never creates legacy artifacts. `p2t2c_upgrade.sh` must refuse with zero writes whenever a target project still contains active or unmigrated 0.13/0.14.x artifacts (`.p2t2c/runs/*`, `docs/change_packs/CPK-*.md`, `docs/closure/CR-*.md`, `specs/*/spec.md|work.md`, `docs/adr/ADR-*.md`, `docs/submit_proposals/SP-*.md`), directing users to close and archive via `legacy-compat/bin/p2t2c_legacy_upgrade.sh` before upgrading.

Validation:

- The main upgrader rejects 0.14.x projects with active legacy artifacts non-zero with zero writes.
- `legacy-compat/bin/p2t2c_legacy_upgrade.sh` validates legacy CPK/CR artifacts, runs `docs-migrate` dry-run/apply/rollback, and cleanly upgrades closed+migrated legacy projects to 0.20.0.

Stop conditions:

- 0.14.x legacy runtime files return to the main release roots or active legacy artifacts bypass the upgrade guard.
- Core Archive invokes any legacy verification or closure engine.

## RULE-GOV-016: Minimal Active Records and Compatibility

Status: Active

| Case | Active artifacts |
|---|---|
| R0 (read-only exploration / plan) | No mandatory workflow artifact |
| R1-Direct (clear, reversible, single-session R1 strictly obeying current SOT with no separate design or handoff) | No mandatory workflow artifact (cite applicable `RULE-*` and checks in commit/delivery summary) |
| Tracked/multi-session R1, or lightweight R2 needing no separate design doc | One compact proposal v2 (supports single- or multi-file `truth_refs`) |
| Architectural R1 or major R2 needing dedicated design/migration docs | standard proposal v1 + design v1 + tasks v1 |

The model chooses record persistence by impact and continuation need without line/file/time thresholds or asking the user to select templates.

SP paths are `docs/proposals/SP-YYYYMMDD-short-title.md`. Standard `docs/specs/<NNN-short-title>/` contains exactly `design.md` and `tasks.md`. Do not compress existing standard work; completed records remain in place. Optional boilerplate sections in standard v1 (`Non-goals`, `Interfaces and data flow`, `Data or migration design`, `Risks and trade-offs`, `Open questions`) may be omitted instead of writing `- None`. Compact creates no placeholder specs: proposal `schema_version` is 2, `shape` is `compact`, `work_status` owns execution state, and `specs_ref` is `none`. Compact R1 starts in `in_progress` and pending compact R2 starts in `planned`; R1 keeps `truth_ref`/`truth_digest` as `none`, while R2 binds all affected current SOT files.

Compact prose may use paragraphs, lists, or existing project tables; only stable front matter and Completion have fixed structure. A controlled Tasks section is optional; if present, validate checkboxes and deferrals without treating fenced examples as tasks.

Starting in 0.20.0, `p2t2c expand` is retired: because compact v2 natively supports both R1 and lightweight R2, work that grows into an architectural initiative either records design notes in its compact SP or creates a standard SP via `p2t2c create --shape standard`. No reverse compression, legacy conversion, or completed reopening.

## RULE-GOV-017: On Demand Context and Continuation

Status: Active

Entry points locate the version, work identity, authority, and necessary boundaries. Scale SOT reading to corpus size and path bindings: when `docs/sot/manifest.yaml` declares `applies_to`, prefer `p2t2c sot impacted [<paths...>] --with-clauses` to surface affected `INV-*`, `RULE-*`, and suggested verify commands deterministically; read compact domain files directly (< 15 KB, or total active prose < 30 KB) to maximize cache hits and avoid omissions; for larger corpora, route via a derived index and native `p2t2c sot search|outline|read --compact --with-deps` (with alias/CJK-aware search and budgeted dependency expansion). Existing unnumbered SOT still requires relevant sections; broaden reading for uncertainty or conflict. No default rereading of every entry point, full `manifest.yaml`, or entire very large files on each step.

Native `p2t2c sot` parses clauses directly from standard Markdown headings without special comment markers. After editing SOT, run `p2t2c sot sync` (or trigger it via Harness/Git Hooks) to refresh `docs/sot/manifest.yaml`, refresh any configured derived index, and verify core integrity in one step. Manifests, indexes, and summaries locate authority, not another manually maintained business specification.

Reuse still-valid content. Refresh affected context when goals, branches, related SOT, dependencies, or workspace content change. For tracked work, persist necessary next actions, pending decisions/blockers, branch/code state, unsynchronized work, and evidence/environment limitations in compact SP or standard tasks. Omit empty handoffs. Use native session capabilities rather than a separate state service. A record does not synchronize code or local evidence; never implicitly commit/push, and report missing required validation environments honestly.

## RULE-GOV-018: Real Acceptance and Project Engineering

Status: Active

Projects define required tests, CI, device acceptance, and release obligations. The model selects sufficient checks based on impact, without full regression after every step or invented tests for low-impact reversible text edits. Reuse applicable results; relevant changes or new failures trigger affected rechecks. Observable outcomes must be clear but may use paragraphs, lists, or existing project records, not a mandatory six-column matrix. Before reusing results, confirm relevant code, dependencies, configuration, environment, and originals remain applicable. Otherwise rerun or report unverified scope. Zero matched tests never count as a pass.

Record actual methods, coverage, checked state, and sources without copying long logs or forcing commits. Explain not-run, inapplicable, and stale results in prose; do not extend v1 Tests enums. Unmet necessary acceptance or stale evidence must set Known blockers: present; standard also retains unfinished obligations. Never silently narrow scope at completion.

Verify and independent review depend on impact. For high-risk R1 (security, permissions, billing, migrations, core state machines) and all R2 changes, follow `.p2t2c/skills/spec-verify/SKILL.md` to run clean-context read-only verification fed only `p2t2c sot impacted --with-clauses`, `git diff`, and actual test output alongside `p2t2c sot drift`. Absence alone does not block, but known failed tests or unresolved Critical findings must be recorded and block completion. Fields and Archive do not independently prove product correctness; project checks and behavioral evaluation detect missing or false declarations.

Archive runs no tests, review, CI, or release smoke. P2T2C release checks run explicitly for this framework release, not on ordinary consumer tasks.

## RULE-GOV-019: Completion and Safe Archive

Status: Active

Compact and standard share four required Completion fields—`Tests`, `Verify`, `Known blockers`, and `Summary`—using v1 enums; `Dangerous operations` and `Authorization ref` are optional and default to `none` when omitted (validated strictly when present). Archive requires:

- Approved SP with a non-pending decision; ready design for standard.
- One in_progress execution state, no controlled unfinished tasks, and an explicit decision reference for deferrals.
- Tests is not failed, Verify is not critical, and Known blockers is none.
- Dangerous operations (when present) is not pending; approved actions carry an authorization reference.
- Summary is not pending, and every active R2 binding (`truth_ref` and any multi-file `truth_refs`) matches the current file and manifest.

Preserve archive --spec arguments and JSON. archive --proposal resolves the real main record without fictional tasks/design paths for compact. Safely update only compact work_status or standard tasks.status. Completed records are idempotent and are not rebound or reopened by later SOT changes.

The model maintains completion fields rather than asking the user to fill forms. Normal closure invokes Archive once and reuses its document checks, without preceding structural, readiness, repository-wide validation, or `sot lint`. Those tools serve diagnosis, maintenance, or explicit project requirements. Structural valid does not mean ready to archive. Targeted and global validation share rules for the same mode. The core checks explicit declarations and references, not every natural-language obligation. Archive creates no receipt, sidecar, or CR and runs no project commands. Before/after validation, concurrent-edit protection, and interruption recovery are required. Project-owned cleanup reports separately after core success.

## RULE-GOV-020: Explicit Document Migration (`legacy-compat/`)

Status: Active

Rule:

Normal upgrade never moves project-owned documents. Historical 0.13/0.14.x layout migration tooling lives in repository-level `legacy-compat/` and runs only explicitly via:

```text
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target <project> --dry-run
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target <project> --apply
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target <project> --rollback <report>
```

Migration moves SP, ADR, CPK, CR/evidence, and legacy specs leaf by leaf; archived originals remain byte-exact. ADR requires an explicit old-ADR to SOT DEC-anchor mapping written by a human first; the migrator never interprets decisions.

Active legacy runs, unclosed CPKs, path collisions, unknown references, symlink/hardlink inputs, or invalid DEC mappings block. The transaction uses a project lock, journal, backups, and after-image verification; rollback refuses with zero writes if concurrent edits exist.

Validation:

- Dry-run performs zero writes.
- Apply/rollback is byte-exact.
- Failure injection and concurrency fixtures pass.
- Cold archive is excluded from current checker semantics.

Stop conditions:

- Upgrade automatically migrates documents.
- Archived originals are rewritten.
- Template rollback targets a runtime that cannot read the layout before restoring a compatible document layout.

## RULE-GOV-024: SOT Architecture and Content Governance

Status: Active

SOT holds current effective rules constraining future implementation or acceptance across four architectural layers:

1. **Active rule prose (`docs/sot/<domain>/*.md`)**: define each business meaning once in its primary owning domain; reference full IDs elsewhere and state only local responsibility without cross-domain prose duplication.
2. **Global invariants (`INV-*`)**: centralize cross-clause hard constraints in `INV-*` blocks at domain entries or file tops; domain rules inherit them by default instead of repeating guard boilerplate.
3. **Exact/machine resources (`*_RESOURCES.md` or `kind: exact_resource` in `manifest.yaml`)**: separate large dictionaries, token catalogs, asset registries, and frozen prompts from rule prose so they stay outside default search and prose budgets.
4. **Cold history (`docs/sot/_history/<domain>/*_HISTORY.md`)**: store retired rules, old rationale, and migration records physically outside active domain directories.

Update evolving rules in place and express still-valid historical compatibility via compact tables or single sentences. Active SOT must not contain stacked amendment banners (`Amendment:`, stacked successor banners), `Status: Superseded` / `Partially superseded`, one-off experiment/trial spend logs, temporary tool-call IDs, single-run logs, or full test assertion scripts. Keep `manifest.yaml` `topics` to short locator terms.

Structural reorganization and cold retirement are R1 and must never silently alter semantics or drop active exceptions. Retiring or merging old IDs follows a lossless three-step closure: extract all still-active obligations into target current `RULE-*` clauses, clear external active bare references, then run `p2t2c sot retire <ID> --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --apply` (or the equivalent manual steps) to preserve original text verbatim in cold history and sync `docs/sot/manifest.yaml`. Manifest entries may optionally declare `applies_to`, `aliases`, and `verify` to power deterministic impact lookup and drift checks.

Core structural integrity (`RULE-GOV-009`) always applies. Single-file active prose budgets (default advisory 25,000 chars), anti-stacking/noise rules, and derived index freshness checks are configured per project scale via optional `.p2t2c/sot_policy.yaml` (`advisory` or `strict`), invoked on demand or in CI via `p2t2c sot lint` without binding into everyday `archive` or requiring whole-repository cleanup for ordinary work.

## RULE-GOV-025: Document Operations and Recovery

Status: Active

`create` generates mechanical scaffolding. Omitting the shape retains standard for compatibility; the model explicitly selects `--shape compact` for tracked R1 or lightweight R2 and may pass repeatable `--truth-ref` values. R2 starts pending; after the human decision enters SOT and `p2t2c sot sync` completes, `p2t2c bind-truth` transactionally binds single- or multi-file SHA-256 digests and advances compact execution state. `p2t2c expand` and legacy subcommands are retired in 0.20.0 and return an explicit exit-4 notice. Structural validation is read-only. Optional readiness diagnostics share Archive gates and are not another mandatory step. Unknown declared versions fail explicitly.

Creation, truth binding, and compact Archive use transactions bound to target identity, paths, and before/after content, preserving concurrent user edits; historical `expand` journals remain readable for upgrades. Interruption is recoverable; retries do not allocate duplicate work or overwrite existing files. Recovery, migration, and downgrade must not corrupt shared layout. Unrelated record problems do not become a global prerequisite for targeted work.

## RULE-GOV-026: Upgrade Downgrade and Release Evidence

Status: Active

The main release package converges to 30 release-managed pure-core files (single zero-dependency Perl CLI `.p2t2c/bin/p2t2c`, `Documents.pm`, `SOT.pm`, four on-demand core skills, and minimal templates). Compact v2 is stable for tracked R1 and lightweight R2; clear single-session R1 uses R1-Direct without a workflow file. Fresh installs seed pure core `.p2t2c/project_config.yaml` and `docs/sot/manifest.yaml`. Release validation focuses on changed functionality, content protection, compatibility, and claimed consumer support; reuse valid evidence.

Clean 0.15–0.19 core projects upgrade directly to 0.20.0 while preserving project-owned configuration, SOT, active records, and cold archives; unmodified retired managed files listed in `0.19.0-to-0.20.0.md` are removed transactionally with byte-exact rollback. For project-owned `docs/sot/manifest.yaml`, upgrade transactionally backs up the file and syncs only managed governance entries and cold-history roots while preserving all project entries. Projects with active 0.13/0.14.x legacy artifacts close and archive them through `legacy-compat/` before upgrading. Returning to a layout-compatible runtime, such as standard v1 on 0.15, does not require undoing an already compatible layout; unfinished migration still requires recovery. Supported downgrade paths check target format capabilities and unfinished transactions before replacing runtime files. Reject any record unsupported by the target runtime (including completed compact, compact R2, or multi-file `truth_refs`) with its path rather than converting it. Failed-install rollback restores only state created by the installation and preserves user additions.

## DEC-GOV-013: Method skills have no Truth authority

Status: Active foundation
Date: 2026-07-10

Decision:

P2T2C Truth remains authoritative for method governance. Project method skills may assist execution but cannot override SOT. Full context and consequences remain in [P2T2C_GOVERNANCE_HISTORY.md](../_history/governance/P2T2C_GOVERNANCE_HISTORY.md#DEC-013).

## DEC-GOV-017: Adopt Core Actions and Three-domain Document Governance

Status: Active
Date: 2026-08-31
Supersedes: assurance-based 0.15 preview

Decision:

New P2T2C work uses Explore, Propose, Apply, optional Verify, and Archive. Active documents are proposals, specs, and SOT. Code quality returns to the project engineering system; P2T2C governs Truth, human decisions, known blockers, and document safety. Superseded 0.14/0.14.1 and withdrawn candidate records remain in [P2T2C_GOVERNANCE_HISTORY.md](../_history/governance/P2T2C_GOVERNANCE_HISTORY.md#DEC-014).

## DEC-GOV-020: Goal Driven Autonomy and Controlled Compact Trial

Status: Active
Date: 2026-11-09
Supersedes: DEC-GOV-017 for new core work where stated

Decision: Follow the user's 0.16 implementation request and subsequent explicit direction to enable fast, reliable collaboration between one person and AI without workflow-induced slowdown. Center goals, real outcomes, necessary decisions, and minimal continuation. The model owns methods and prefers one record for eligible simple R1 when integration supports it. Preserve standard v1 and legacy compatibility. Avoid repeated closure checks and mandatory long-term comparative trials; complete impact-appropriate checks, preserve user content, and disclose unverified scope. Internal safeguards do not become everyday approval steps.

## DEC-GOV-021: Four-Layer SOT Architecture, Zero-Annotation Native CLI, and Tiered Guardrails

Status: Active
Date: 2026-11-28

Decision: Preserve the lightweight solo-plus-AI core of `DEC-GOV-020` while adding architectural and tooling foundations for long-lived SOT evolution:
1. Establish four SOT layers—active prose, `INV-*` global invariants, exact/machine resources, and `docs/sot/_history/` cold history—plus lossless cold-retirement obligation preservation; retire superseded DEC blocks from active governance prose.
2. Provide a zero-dependency pure-Perl `p2t2c sot` CLI (`search`, `outline`, `read`, `refresh-manifest`, `index`, `lint`) that slices clauses directly from standard Markdown headings with no manual HTML boundary comments and lets larger projects decouple startup routing from `manifest.yaml`.
3. Tier enforcement by severity: ID uniqueness (including multi-segment IDs), dangling active references, and forbidding `Status: Superseded` always enforce; prose size budgets, anti-stacking, and temporary-noise checks default to `advisory` via optional `.p2t2c/sot_policy.yaml` and escalate to `strict` when projects choose, without attaching to everyday `archive`.
4. Move `docs/sot/manifest.yaml` to install-seeded project ownership and move `P2T2C_GOVERNANCE_HISTORY.md` into `docs/sot/_history/governance/` to eliminate managed-checksum friction on ordinary SOT updates.

## DEC-GOV-022: 0.18 Friction Reduction, Four-Tier Records, and Single-Step SOT Sync

Status: Active
Date: 2026-11-28

Decision: Align P2T2C with modern long-context, prompt-cached, harness-native models by cutting routine process ceremony and config split-brain:
1. **Eliminate fresh-install config split-brain**: seed pure core `.p2t2c/project_config.yaml` without duplicating legacy `p2t2c-adaptive-v2` `methodology` blocks, gate legacy advisory warnings in `Checker.pm` on actual legacy artifacts, and retain `.p2t2c/defaults.yaml` for 0.14.x upgrade compatibility.
2. **Establish R1-Direct and stable compact R1/R2**: exempt clear, reversible single-session R1 from SP files; promote compact v2 to stable for tracked R1 and lightweight R2 with `in_progress` R1 defaults and optional `Dangerous operations` fields; make boilerplate standard v1 sections optional instead of requiring `- None` placeholders.
3. **Multi-file R2 binding and `p2t2c bind-truth`**: validate optional `truth_refs`/`truth_digests` arrays across all bound SOT files and provide transactional `p2t2c bind-truth` to eliminate hand-copied SHA-256 digests.
4. **Adaptive SOT reading and single-step sync**: read small domain SOT directly while adding `p2t2c sot sync` and budgeted `p2t2c sot read --with-deps` for larger corpora.

## DEC-GOV-023: 0.19 Code-to-SOT Impact Mapping, Drift Checks, Cold-Retirement Helper, and Clean-Context Verification

Status: Active
Date: 2026-11-28

Decision: Keep the low-overhead core of 0.18 while strengthening contract discovery and real verification for high-quality AI delivery:
1. **Deterministic code-to-SOT mapping**: extend `docs/sot/manifest.yaml` with optional `applies_to`, `aliases`, and `verify` metadata, and add `p2t2c sot impacted` (paths / `--staged` / `--base` / `--with-clauses`) plus `p2t2c sot drift` (flagging unreviewed domain edits and failing on dangling code-to-SOT references) to prevent missed `INV-*` invariants and silent drift.
2. **Smarter search & lossless retirement**: upgrade `p2t2c sot search` with alias weighting and CJK 2-gram / multi-term fuzzy fallback, and add `p2t2c sot retire` to enforce and automate `RULE-GOV-024` lossless cold retirement.
3. **Clean-context verification & modern skills/hooks**: ship four on-demand core skills (`sot-authoring`, `r2-decision`, `spec-verify`, `handoff`), add deterministic Harness `PostToolUse`, Git Hook, and CI recipes in `TOOL_INTEGRATION.md`, and upgrade SOT templates and the 6-scenario behavioral eval rubric.

## DEC-GOV-024: 0.20 Legacy 0.14.x Split-Out, 30-File Release Convergence, and `expand` Retirement

Status: Active
Date: 2026-11-28

Decision: Strip historical baggage out of the main distributable release roots while preserving a safe standalone upgrade path for legacy consumers:
1. **Split Legacy 0.14.x out into `legacy-compat/`**: move the 34 legacy 0.14.x files (~4,400 lines of engine, defaults, prompts, skills, schemas, templates), `docs-migrate`, 22 pre-0.20 historical migration notes, and archived `docs/reference/` records out of `P2T2C_{EN,CN}/` into repository-level `legacy-compat/` with standalone `legacy-compat/bin/p2t2c_legacy_upgrade.sh` (`--check`, `--close`, `--migrate-docs`, `--upgrade-to`), and move behavioral eval rubrics to repository-level `evals/`. The main upgrader blocks targets with active/unmigrated legacy artifacts zero-write until closed and archived.
2. **Converge main release managed files to 30 (112 → 30, -73%)**: unify `.p2t2c/bin/p2t2c` as a single zero-dependency executable Perl CLI (`create`, `bind-truth`, `archive`, `validate-docs`, `recover`, `compatibility`, `sot`, `check`, `runtime-guard`), consolidate safe-FS primitives, transactions, and pure-core integrity checks into `P2T2C::Documents`, and keep `check_p2t2c.sh` as a minimal compatibility shim.
3. **Retire the `p2t2c expand` transaction engine**: `expand` existed solely because 0.16 trial compact forbade R2; since 0.18, compact v2 natively handles both tracked R1 and lightweight R2 (including multi-file `truth_refs` and `bind-truth`), removing the need for staged 3-file format-migration transactions. Architectural initiatives use `p2t2c create --shape standard`; invoking `expand` exits 4 with explicit guidance while existing historical `expand` journals remain readable.
