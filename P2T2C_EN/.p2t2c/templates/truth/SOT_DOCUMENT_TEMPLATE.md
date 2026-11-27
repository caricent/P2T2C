# {Specification Topic}

Status: Active
Owner: {Maintainer role}

## Authority

{Primary semantics owned by this file, applicability, and specific authoritative ID references for adjacent domains without duplicating prose.}

## INV-{AREA}: Domain Global Invariants

{Shared hard constraints across clauses (security, privacy, fail-closed, data authority). Clauses in this domain inherit these by default instead of repeating guard boilerplate. Omit if none.}

## RULE-{AREA}-001: Rule title

Scope: {Module, version, or trigger condition; omit when the heading is sufficient}

- {Rule first, explanation second: specify what actors MUST / MUST NOT / SHOULD observe, including necessary boundaries, exceptions, and failure handling.}
- {Prefer compact tables for version compatibility or state matrices; revise in place without stacking patch banners.}

| Version / State | Compatibility or behavior boundary |
|---|---|
| Current | {Authoritative current behavior} |
| Legacy compatibility (if any) | {Minimal still-active compatibility boundary} |

Validation: {Verifiable invariant, key counterexample, or test-clause reference.}

## DEC-{AREA}-001: Necessary Durable Decision

Date: YYYY-MM-DD

Decision: {Current choice, scope, core rationale, and necessary rejected options. Executable business or operational constraints belong in `RULE-*`, not one-off evaluation or process DEC blocks.}

---

Architecture and writing notes:
- **Single-domain ownership**: define each semantic once in its primary domain; cite full IDs elsewhere.
- **In-place consolidation**: update evolving clauses in place; move retired text verbatim to `docs/sot/_history/<domain>/` after extracting still-active obligations. Keep no `Status: Superseded`, `Partially superseded`, or stacked amendment banners in active SOT.
- **Layering**: separate large dictionaries, token tables, registries, or frozen prompts into `*_RESOURCES.md` (`kind: "exact_resource"` in `manifest.yaml`). Keep active prose files within ~25,000 chars and split by subtopic when needed.
- **Keep out of active SOT**: one-off trial/spend logs, temporary tool-call IDs, run logs, and full test assertion scripts.
