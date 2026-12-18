#!/usr/bin/env bash
# Checks src/idna.h against Unicode's own tests (see README.md):
#   probes/idna/run.sh [directory with Unicode's files, downloaded if not there] [name...]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
files="${1:-$here/../../build-idna}"; shift || true
python3 "$here/../../scripts/make-idna-data.py" "$files"     # makes src/idna_data.h again
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
"${CXX:-c++}" -std=c++11 -Wall -Wextra -O2 -o "$tmp/idnatest" "$here/idnatest.cpp"
"$tmp/idnatest" "$files/IdnaTestV2.txt" "$files/NormalizationTest.txt" "$@"
