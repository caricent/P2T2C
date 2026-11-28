#!/usr/bin/env bash
set -euo pipefail

echo "P2T2C release check mode: core"
exec bash .p2t2c/bin/check_p2t2c.sh
