---
name: p2t2c-sot-authoring
description: Maintain four-layer SOT in place, extract INV-* global invariants, configure applies_to/aliases/verify bindings, run lossless retirement, and sync manifests.
---

# SOT Authoring and Anti-Entropy Maintenance

Load on demand when adding, revising, or refactoring `docs/sot/**`.

## Core Principles

1. **Single-domain ownership**: Define each business semantic once in its primary domain; cite full IDs elsewhere without cross-domain prose duplication.
2. **Hoist shared guards to `INV-*`**: Place cross-clause hard constraints (security, privacy, fail-closed, data authority) in top-of-file `INV-*` blocks inherited by all domain clauses.
3. **Executable acceptance anchors**: Express `RULE-*` clauses with crisp **invariants + counter-examples + optional verification anchors** (test path or contract command) instead of vague prose.
4. **In-place convergence & physical layering**: Revise rules in place with no stacked patch banners or `Status: Superseded`; isolate large dictionaries/tokens/prompts in `*_RESOURCES.md` (`kind: "exact_resource"`).
5. **Code-to-SOT binding**: Add optional `applies_to` (code globs; `["**"]` for global invariants), `aliases` (search synonyms), and `verify` (recommended check commands) in `docs/sot/manifest.yaml` to power `p2t2c sot impacted` and `drift`.

## Change Closure

- For lossless cold retirement, extract still-active obligations into the replacement `RULE-*`, clear external active bare references, preview, then apply:
  ```bash
  .p2t2c/bin/p2t2c sot retire RULE-OLD-001 --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --replaced-by RULE-NEW-001 --dry-run
  .p2t2c/bin/p2t2c sot retire RULE-OLD-001 --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --replaced-by RULE-NEW-001 --apply
  ```
- After ordinary SOT edits, run `.p2t2c/bin/p2t2c sot sync` once to refresh `manifest.yaml`, refresh any configured derived index, and verify core integrity.
