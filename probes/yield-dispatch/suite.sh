#!/usr/bin/env bash
# Runs ooRexx's own test suite (test/trunk at OOREXX_TEST_REV, without
# native_api) with the ooRexx whose home is $2, in a copy of its own:
#   probes/yield-dispatch/suite.sh <label> <ooRexx home> <test/trunk checkout>
# Writes suite-<label>.log, its counts to summary-suite.txt and the names
# of the tests that failed to suite-<label>-fails.txt. Never fails.
label="$1"; home="$2"; tests="$3"
export PATH="$home/bin:$PATH" LD_LIBRARY_PATH="$home/lib" DYLD_LIBRARY_PATH="$home/lib"
copy="$RUNNER_TEMP/ootest-$label"
rm -rf "$copy"; cp -R "$tests" "$copy"
to() { if command -v timeout > /dev/null; then timeout "$@"; else shift; "$@"; fi; }
start=$(date +%s)
(cd "$copy" && to 3600 rexx testOORexx.rex -X native_api) > "suite-$label.log" 2>&1
rc=$?
grep -A4 -E '^\[(failure|error)\]' "suite-$label.log" | grep -E 'Test:' | sort > "suite-$label-fails.txt"
counts="$(grep -E '^(Tests ran|Failures|Errors):' "suite-$label.log" | tail -3 | tr -s ' ' | tr '\n' ' ')"
printf '%-6s exit %3s  %s %ss\n' "$label" "$rc" "$counts" "$(( $(date +%s) - start ))" | tee -a summary-suite.txt
exit 0
