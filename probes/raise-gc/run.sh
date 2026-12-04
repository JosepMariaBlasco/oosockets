#!/usr/bin/env bash
# Runs the RAISE probes with the ooRexx on PATH, one line of results each:
#   probes/raise-gc/run.sh <label> <rounds>
# Never fails: a crash is recorded as its exit status.
here="$(cd "$(dirname "$0")" && pwd)"
label="$1"; rounds="${2:-200000}"
out="raise-gc-$label.log"; : > "$out"
rexx -v 2>&1 | head -1 | tee -a "$out"
one() {  # one <name> <command...>
  local name="$1"; shift
  echo "---- $name" >> "$out"
  "$@" > one.log 2>&1; local rc=$?
  cat one.log >> "$out"
  local got; got="$(grep -E 'wrong|bad of 200|other than 48.900|Tests ran:|Failures:|Errors:' one.log | tr -s ' ' | tr '\n' ' ')"
  printf '%-14s exit %3s  %s\n' "$name" "$rc" "$got" | tee -a summary-"$label".txt
}
one raisegc       rexx "$here/raisegc.rex"
one array1        rexx "$here/array1.rex"
one description1  rexx "$here/description1.rex"
one plain         rexx "$here/plain.rex" "$rounds" 16 0
one plain-guarded rexx "$here/plain.rex" "$rounds" 16 1
fw="$here/../../tests/framework"; command -v cygpath > /dev/null && fw="$(cygpath -w "$fw")"
REXX_PATH="$fw" one RAISE_GC rexx "$here/RAISE_GC.testGroup"
exit 0
