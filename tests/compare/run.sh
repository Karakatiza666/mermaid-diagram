#!/usr/bin/env bash
# Compare this package with packages/diagram of Boink, where its first code comes from: for the
# kinds of diagram that both draw, the trees, the messages and the places must be equal.
#
# Usage: tests/compare/run.sh BOINK_DIR FILE.mmd...
# ROC=/path/to/roc, default tools/roc/roc.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ $# -ge 2 ] && [ -f "$1/packages/diagram/main.roc" ] || { echo "usage: tests/compare/run.sh BOINK_DIR FILE.mmd..." >&2; exit 2; }
ROC=${ROC:-$PWD/tools/roc/roc}
mkdir -p .tmp
ln -sfn "$(cd "$1/packages/diagram" && pwd -P)" .tmp/boink-diagram
shift
"$ROC" build --opt=dev --output=.tmp/compare tests/compare/app.roc
.tmp/compare "$@"
rm .tmp/compare
