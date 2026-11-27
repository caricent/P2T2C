# Rule Block Writing Guidance

```text
## RULE-{AREA}-001: Rule title
Scope: {Module, version, or condition; omit when the heading is sufficient}
Depends on: {Specific RULE-/INV-/DEC- references; omit when absent}

- Rule first, explanation second: use MUST / MUST NOT / SHOULD / MAY for triggers, obligations, boundaries, and exceptions.
- Prefer compact tables for states, versions, and thresholds instead of dense repetitive prose.

Validation: {Verifiable invariant, key counterexample, or existing acceptance clause reference.}
```

Guidance:
- Express one coherent topic with a stable unique ID (multi-segment IDs such as `RULE-AREA-118-001` are supported).
- Current active clauses may omit `Status: Active`; centralize repeated guard boilerplate in file or domain `INV-*` blocks.
- Revise in place; never stack amendment banners or retain `Status: Superseded` / `Partially superseded`.
- Keep durable rationale in concise `DEC-*` blocks and executable requirements in `RULE-*`. Never drop active exceptions for brevity, and do not require Rule IDs on every code line or task.
