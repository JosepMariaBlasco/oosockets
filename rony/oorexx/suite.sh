#!/usr/bin/env bash
# suite.sh <test/trunk>: ooRexx's whole test suite, one directory after the other (so that one that hangs costs only itself): the sums, and
# which tests failed -> $RONY_OUT/suite.txt, $RONY_OUT/failed.txt
cd "$1"; if [ "$RUNNER_OS" = Windows ]; then export PATH="$PWD:$PWD/framework:$PATH" REXX_PATH="$(cygpath -w "$PWD");$(cygpath -w "$PWD/framework")"; else export PATH="$PWD:$PWD/framework:$PATH"; fi
lim() { local t=$1; shift; "$@" & local p=$!; ( sleep $t; echo "(ended after $t s)"; kill -9 $p ) 2> /dev/null & local k=$!; wait $p; kill $k 2> /dev/null; }
: > "$RONY_OUT/all.txt"; dirs=""
for d in ooRexx/*/; do d="${d#ooRexx/}"; if [ "$d" = extensions/ ]; then for e in ooRexx/extensions/*/; do dirs="$dirs ${e#ooRexx/}"; done; else dirs="$dirs $d"; fi; done; echo "$dirs"
for d in $dirs; do
  case "$d" in *ooDialog*|*oodialog*) continue;; esac
  start=$SECONDS; lim 900 rexx testOORexx.rex -R "ooRexx/${d%/}" > "$RONY_OUT/one.txt" 2>&1 < /dev/null
  tr -d '\r' < "$RONY_OUT/one.txt" > "$RONY_OUT/one2.txt"; cat "$RONY_OUT/one2.txt" >> "$RONY_OUT/all.txt"
  awk -v d="$d" -v s=$((SECONDS-start)) '/^Tests ran:/{r=$3} /^Failures:/{f=$2} /^Errors:/{e=$2} /ended after/{x=$0} END{printf "%-28s %6s tests, %3s failures, %3s errors, %d s %s\n", d, (r == "" ? "no" : r), f, e, s, x}' "$RONY_OUT/one2.txt" >> "$RONY_OUT/suite.txt"
done
awk '/^\[failure\]|^\[error\]/{k=$1} /^  Test:/{t=$2} /^  File:/{f=$2; sub(/.*\//,"",f); print k, f, t}' "$RONY_OUT/all.txt" | sort | uniq -c > "$RONY_OUT/failed.txt"
