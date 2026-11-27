---
name: p2t2c-spec-verify
description: Run clean-context Diff x SOT adversarial verification for high-risk R1 and all R2 changes to catch spec violations, missed invariants, and weakened tests.
---

# Clean-Context Diff x SOT Verification

Use for all R2 changes and high-impact R1 (security, permissions, billing, migrations, core state machines, or cross-module refactors). Skip for routine low-impact edits.

## Why Context Isolation Matters

The implementing session carries confirmation bias: it is prone to missing cross-cutting `INV-*` invariants, skipping counter-examples, or subtly weakening test assertions. A fresh read-only verifier looking only at canonical rules and actual diffs delivers far higher defect catch rate at low cost.

## Procedure

1. **Assemble deterministic inputs (omit long chat history)**:
   - Run `.p2t2c/bin/p2t2c sot impacted --with-clauses` (or `--base <ref>` / `--staged`) to extract every applicable `INV-*` and `RULE-*` verbatim;
   - Run `.p2t2c/bin/p2t2c sot drift` to detect dangling code-to-SOT references or unreviewed domain edits;
   - Collect the real `git diff` and concise actual test/command outputs.
2. **Run a fresh read-only verifier (prefer a native read-only subagent or isolated session)** fed only those three inputs, auditing three questions:
   - **Spec compliance**: Does the diff violate any `INV-*`, `RULE-*` boundary, exception, or counter-example?
   - **Acceptance honesty**: Do tests genuinely exercise changed behavior, with no weakened assertions, zero-test passes, or unrun required environment checks?
   - **Silent R2 drift**: Does the code silently alter external contracts or persistent semantics absent from SOT?
3. **Act on verdict**:
   - `clear`: No Critical findings; safe to finish (`Verify: clear` on tracked records).
   - `critical`: Any spec violation, security/data hazard, or false verification **blocks completion** (`Verify: critical`); fix and re-check the affected diff.
   - Minor non-blocking notes may be fixed or noted concisely without scope creep.
