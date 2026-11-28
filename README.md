# P2T2C Release Selector

P2T2C means **Proposal-to-Truth-to-Code**. This release ships **0.20.0**. The model chooses how to retrieve context, implement, diagnose, and check; goals, Truth, necessary decisions, actual acceptance, and safe document completion remain explicit.

Version 0.20.0 cleanly separates the 0.14.x legacy engine out of the distributable release packages: moves the 34 legacy 0.14.x files (~4,400 lines), `docs-migrate`, and pre-0.20 migration guides into repository-level `legacy-compat/` (with standalone upgrader `legacy-compat/bin/p2t2c_legacy_upgrade.sh`), converges each release root to **30 managed pure-core files** (-73% from 112) powered by a unified zero-dependency Perl CLI (`.p2t2c/bin/p2t2c`), and retires the obsolete `p2t2c expand` transaction engine.

Clear single-session R1 needs no workflow file (`R1-Direct`); tracked R1 and lightweight R2 prefer compact v2 with one SP (including multi-file `truth_refs` and `p2t2c bind-truth`); architectural R1 and major R2 retain standard v1 with SP, design.md, and tasks.md. Existing work is not converted; `create` without an explicit shape retains standard compatibility.

## Repository Layout

- `P2T2C_EN/`: English pure-core release root (30 managed files)
- `P2T2C_CN/`: Chinese pure-core release root (30 managed files)
- `legacy-compat/`: Standalone archive and upgrader (`legacy-compat/bin/p2t2c_legacy_upgrade.sh`) for existing 0.13 / 0.14.x projects
- `evals/`: Maintainer behavioral evaluation scenarios (not installed into consumer projects)

The repository root is only a selector and aggregate release-check surface. Current Truth lives inside each release root under `docs/sot/**`.

Release templates keep `docs/proposals/` and `docs/specs/` empty except for their README files. Reusable templates live in `.p2t2c/templates/core/`; actual SP, design, and tasks records are created only when a project starts work. Framework maintenance records are kept outside the template repository.

## Release Checks

```bash
make check
make checksums
bash scripts/release_smoke_test.sh
```

These commands certify P2T2C itself and are not part of ordinary project Apply or Archive.

## Install

Choose one release root:

```bash
cd P2T2C_EN
make p2t2c-install-dry-run TARGET=/path/to/project
make p2t2c-install TARGET=/path/to/project
```

or:

```bash
cd P2T2C_CN
make p2t2c-install-dry-run TARGET=/path/to/project
make p2t2c-install TARGET=/path/to/project
```

## Attribution and License

The core action model and design/tasks split draw from Fission-AI/OpenSpec. P2T2C and OpenSpec are MIT-licensed; see `P2T2C_README.md` inside each release root.
