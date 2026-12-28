#!/usr/bin/env bash
# Draw tests/charts/*.mmd and compare each SVG with the one in tests/golden.
#
# Usage: tests/golden.sh DRAW_PROGRAM [--update]
# DRAW_PROGRAM is examples/svg.roc, built. --update writes the drawings to tests/golden: look
# at each one before you commit it.
set -euo pipefail
draw=$(realpath "$1")
cd "$(dirname "$0")"
out=golden
if [ "${2:-}" != --update ]; then
  out=$(mktemp -d)
  trap 'rm -rf "$out"' EXIT
fi
mkdir -p "$out"
args=()
for f in charts/*.mmd; do
  args+=("$f" "$out/$(basename "$f" .mmd).svg")
done
"$draw" "${args[@]}"
[ "$out" = golden ] || diff -r golden "$out"
echo "ok   $((${#args[@]} / 2)) charts: the drawings are those of tests/golden"
