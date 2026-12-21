#!/usr/bin/env bash
# probes/url/run.sh <build directory> [how many] [seed]: URLs at random; each
# one that ooSockets' URL accepts must have the same host and port for Node
# and for Python (which disagree with each other on many of those it refuses).
# rexx on PATH and its lib on LD_LIBRARY_PATH; node and python3.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; build="$(cd "$1" && pwd)"
export REXX_PATH="$build" LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 "$here/gen.py" "${2:-20000}" "${3:-1}" > "$work/urls"
rexx "$here/urls.rex" "$work/urls" > "$work/ours"
node "$here/others.js" "$work/urls" > "$work/node"
python3 "$here/compare.py" "$work/urls" "$work/ours" "$work/node"
