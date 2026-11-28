# {Specification Topic}

Status: Active
Owner: {Owning role}

## Authority Scope

{Define the business semantics owned by this file, its target surface, and cross-domain authority links using full IDs only without duplicating prose.}

## INV-{AREA}: Domain Global Invariants

{Hard constraints shared across clauses (security, privacy, fail-closed guarantees, authoritative data sources). Domain rules inherit them by default. Omit if no standalone invariants apply.}

## RULE-{AREA}-001: Rule Name

Scope: {Module, version, or trigger condition; omit when obvious from the heading}

- {Rule first, rationale second: specify who MUST / MUST NOT / SHOULD produce which observable outcome, preserving edge cases, exceptions, and failure handling.}
- {Express multi-version compatibility or state matrices via compact tables revised in place rather than stacked amendment banners.}

| Version / State | Compatibility or Behavior Boundary |
|---|---|
| Current | {Current authoritative behavior} |
| Historical compatibility (if any) | {Minimal still-active compatibility boundary} |

- **Counter-example**: {Concrete input or failure condition that must reject, fail closed, or roll back.}
- **Acceptance anchor**: {Testable invariant, owning test path/command, or contract assertion reference.}

## DEC-{AREA}-001: Necessary Durable Decision

Date: YYYY-MM-DD

Decision: {Current choice, applicability boundary, core rationale, and key rejected options. Executable business or operational constraints belong in `RULE-*`, never buried inside one-off evaluation or process `DEC-*` records.}

---

Architecture and authoring reminders:
- **Single-domain ownership**: Define each semantic once in its primary owning domain; reference full IDs elsewhere.
- **Code-to-SOT binding**: Optionally configure `applies_to` (code globs; `["**"]` for global invariants), `aliases` (search synonyms), and `verify` (recommended check commands) on the entry in `docs/sot/manifest.yaml` to power `p2t2c sot impacted`, `drift`, and `search`.
- **In-place convergence and lossless retirement**: Revise evolving rules in place; move superseded clauses after extracting active obligations via `p2t2c sot retire <ID> --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --apply`. Active prose must not contain `Status: Superseded`, `Partially superseded`, or stacked patch banners.
- **Physical layering**: Isolate large dictionaries, token catalogs, and frozen prompts into `*_RESOURCES.md` (`kind: "exact_resource"` in `manifest.yaml`); keep individual active prose files under ~25,000 chars and split by sub-domain when larger.
- **Exclusions**: One-off trial spend logs, temporary tool-call IDs, single-run logs, and full test assertion scripts do not belong in active SOT.

## Optional SOT Anti-Entropy Policy (`.p2t2c/sot_policy.yaml`)

For larger SOT corpora (e.g. >= 15 active prose files or >= 100 KB), create `.p2t2c/sot_policy.yaml` to run `p2t2c sot lint` in `strict` mode in CI (defaults to `advisory` when absent):

```yaml
schema_version: 1
sot_policy:
  mode: advisory # off | advisory | strict
  active_prose_char_budget: 25000
  budget_exempt_paths: []
  forbid_partially_superseded: true
  forbid_stacked_amendments: true
  forbid_temp_noise_patterns:
    - "call_[0-9a-f]{10,}"
  derived_index_path: "none" # set to "docs/sot/INDEX.md" when enabling a derived index
  custom_forbidden_terms: []
```
