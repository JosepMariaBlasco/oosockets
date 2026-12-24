#!/bin/sh
# The table (confine.cpp), then the engine itself under each profile.
cd "$(dirname "$0")" || exit 1
sw_vers -productVersion; uname -m; clang++ --version | head -1
t=$(mktemp -d)
clang++ -std=c++17 -O2 -Wall -fno-builtin -o "$t/confine" confine.cpp || exit 1
R="$HOME/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports"
reports() { ls $R 2>/dev/null | grep -c '^[a-z]*confine\|^confine'; }
for a in "quiet read-file" "quiet mach-msg" "quiet take-cpu" "none limit-cpu" "final read-file"; do
  n=$(reports); "$t/confine" $a > /dev/null 2>&1; echo "$a: ended $?, "; sleep 6; echo "   reports: $(($(reports) - n))"; done
R="$HOME/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports"; ls $R 2>/dev/null | sort > "$t/before"
"$t/confine"
echo "== crash reports written"; sleep 5; ls $R 2>/dev/null | sort | diff "$t/before" - | cut -c1-60 | sort | uniq -c | head -20
echo "== under sandbox-exec"; sandbox-exec -p '(version 1)(allow default)' "$t/confine" deny read-file 1; echo
echo "== why, when a profile is refused"; for m in quiet; do printf "$m: "; "$t/confine" $m nothing | head -c 600; echo; done
echo "== the system's log"; log show --last 3m --style compact --predicate 'eventMessage CONTAINS "Sandbox: confine"' 2>/dev/null | sed 's/^.*Sandbox: //' | sed 's/confine([0-9]*)/confine/' | sort | uniq -c | sort -rn | head -40
echo "== the engine"
../../scripts/get-quickjs.sh
q=../../quickjs
for f in quickjs libregexp libunicode dtoa; do clang -std=c11 -O2 -w -D_GNU_SOURCE -I$q -c $q/$f.c -o "$t/$f.o" || exit 1; done
for m in none quiet; do for l in 0 1; do
  clang++ -std=c++17 -O2 -DPAC_MODE="\"$m\"" -DPAC_LIMIT=$l -DOOSOCKETS_TEST_SWITCHES -Iprobes -I. -I$q ../../src/pac.cpp "$t"/*.o -o "$t/pac-$m-$l" || exit 1
done; done
for i in 1 2 3 4 5; do for m in none quiet; do for l in 0 1; do
  echo "round $i, profile $m, setrlimit $l: $(python3 drive-pac.py "$t/pac-$m-$l" | grep '^bad\|^loop\|^memory\|^file' | tr '\n' ' ')"
done; done; done
python3 pac-cpu.py "$t/pac-quiet-0"
