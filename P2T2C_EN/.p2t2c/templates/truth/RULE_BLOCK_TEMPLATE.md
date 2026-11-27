# Rule Block Authoring Guide

```text
## RULE-{AREA}-001: Rule Name
Scope: {Module, version, or trigger condition; omit when obvious from heading}
Depends on: {Specific RULE-/INV-/DEC- references; omit if none}

- Rule first, rationale second: use MUST / MUST NOT / SHOULD / MAY to specify trigger, obligation, boundaries, and exceptions.
- Use compact tables for multi-state, multi-version, or threshold mappings instead of repetitive prose.
- Counter-example: {Critical boundary input that must reject, roll back, or fail closed}

Acceptance: {Verifiable invariant, test path/command anchor, or acceptance clause reference.}
```

Guidelines:
- One rule captures one complete topic with a stable unique ID (multi-segment IDs like `RULE-AREA-118-001` are natively supported).
- Current rules may omit `Status: Active`; centralize shared guards in top-of-file `INV-*` blocks rather than repeating boilerplate.
- Revise in place with no stacked amendment banners or `Status: Superseded` / `Partially superseded`; retire obsolete clauses losslessly with `p2t2c sot retire`.
- Put durable trade-offs in concise `DEC-*` and executable constraints in `RULE-*`; never drop active exceptions while simplifying, and do not mandate per-line code Rule tags.
