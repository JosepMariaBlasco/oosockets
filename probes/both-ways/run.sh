#!/usr/bin/env bash
# run.sh BUILD RUNS ROUNDS [LOAD]: both.rex, each run a process with its limit
build="$(cd "$1" && pwd)"; root="$(cd "$(dirname "$0")/../.." && pwd)"
if command -v cygpath >/dev/null 2>&1; then
  export REXX_PATH="$(cygpath -w "$build");$(cygpath -w "$root/tests");$(cygpath -w "$root/tests/framework")" PATH="$build:$PATH"
else
  export REXX_PATH="$build:$root/tests" LD_LIBRARY_PATH="$build${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
cd "$root/tests"
for i in $(seq "$2"); do timeout -k 5 "${LIMIT:-240}" rexx ../probes/both-ways/both.rex "$3" ${4:-0} 2>&1; echo "run $i exit $?"; done
