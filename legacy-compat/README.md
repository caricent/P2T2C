# P2T2C Legacy 0.13 / 0.14.x Compatibility Archive & Upgrader

Starting with **P2T2C 0.20.0**, the 0.14.x legacy engine (`CPK v3`, `event v1`, `receipt v1/v2`, `context/status/evidence/verify/close`, `defaults.yaml`, legacy prompts/skills/schemas/templates), `docs-migrate`, and pre-0.20 historical migration notes were split out of the main distributable release roots (`P2T2C_EN/` and `P2T2C_CN/`) into this standalone `legacy-compat/` archive.

New projects installing `P2T2C_EN/` or `P2T2C_CN/` receive only the lean **30-file Core + SOT** release.

## Who Needs `legacy-compat/`?

Only existing consumer repositories that still have **unclosed or unmigrated 0.13.x / 0.14.x legacy artifacts**:

- Open `.p2t2c/runs/*` directories
- Unmigrated `docs/change_packs/CPK-*.md`, `docs/closure/CR-*.md`, `docs/closure/evidence/EV-*.jsonl`
- Legacy `specs/*/spec.md`, `specs/*/work.md`, `docs/adr/ADR-*.md`, or `docs/submit_proposals/SP-*.md`

Projects already on clean P2T2C Core (`0.15.0`–`0.19.0` with no active legacy CPK/run/ADR/specs) can upgrade directly via `P2T2C_{EN,CN}/.p2t2c/bin/p2t2c_upgrade.sh --apply --source <P2T2C_CN|P2T2C_EN>`.

## Standalone CLI: `legacy-compat/bin/p2t2c_legacy_upgrade.sh`

Run from the P2T2C repository root (or by absolute path):

```bash
# 1. Validate an existing 0.13/0.14.x project's legacy CPK / CR / evidence state
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --check --target /path/to/project

# 2. Close any remaining open 0.14.x work (optional helper wrappers)
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --context --target /path/to/project status --work-id CPK-...
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --verify  --target /path/to/project --work-id CPK-... --profile impacted
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --close   --target /path/to/project --work-id CPK-... --verification-profile impacted

# 3. Transactionally move closed legacy docs to docs/reference/archive/ (dry-run -> apply; byte-exact rollback supported)
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target /path/to/project --dry-run [--decision-map map.json] --json
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target /path/to/project --apply   [--decision-map map.json] --json
# Rollback if needed:
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target /path/to/project --rollback .p2t2c/docs-migrate/<ID>/report.json --json

# 4. Upgrade the cleanly migrated project to P2T2C 0.20.0 (CN or EN)
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --upgrade-to P2T2C_CN --target /path/to/project --dry-run
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --upgrade-to P2T2C_CN --target /path/to/project --apply
```

## Directory Contents

- `bin/`: Standalone upgrader (`p2t2c_legacy_upgrade.sh`), legacy `p2t2c_evidence.pl`, `p2t2c_context.pl`, `p2t2c_run.sh`, `p2t2c_close.{pl,sh}`, `p2t2c_verify.pl`, `p2t2c_docs_migrate.pl`, and `check_p2t2c.pl`.
- `lib/P2T2C/`: Archived `Checker.pm` (full legacy CPK/CR/methodology validator) and `DocsMigration.pm`.
- `defaults.yaml` & `schemas/`: Archived `0.14.x` methodology defaults and JSON schemas (`cpk-v3`, `event-v1`, `closure-receipt-v1/v2`, `context-capsule-v1`, etc.).
- `cn/` & `en/`: Archived localized prompts, retired legacy skills, legacy templates (`adr`, `closure`, `execution`, `install`, `upgrade`), pre-0.20 migration guides (`0.1.0` through `0.19.0`), `adaptive-v2-scenarios.md`, and historical `docs/reference/` archive records.
