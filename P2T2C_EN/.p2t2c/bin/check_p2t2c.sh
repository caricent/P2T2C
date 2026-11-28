#!/usr/bin/env bash
set -euo pipefail
[[ -d .p2t2c && -d docs && ! -L .p2t2c ]] || { echo "ERROR: run from a safe project root containing .p2t2c and docs" >&2; exit 2; }
script_dir="$(cd "$(dirname "$0")" && pwd)"
cli="$script_dir/p2t2c"
[[ -f "$cli" && ! -L "$cli" ]] || { echo "ERROR: missing or unsafe P2T2C CLI: $cli" >&2; exit 2; }
exec perl "$cli" check "$@"
