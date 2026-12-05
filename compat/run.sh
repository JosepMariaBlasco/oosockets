#!/usr/bin/env bash
# Runs the draft socket.cls and streamsocket.cls (this directory) with
# ooRexx's test groups for them (rxsock/test) and compatDemo.rex, against
# the ooSockets built in <build>:
#   compat/run.sh [build]            (default build/; Windows: build/Release)
# The draft and the test groups are copied into a scratch directory, so that
# ::requires finds them before ooRexx's. smtp.cls is ooRexx's own: trunk has
# had the fixed one since r13738.
# Fails on any failure but the known one: test_hostinfo_name wants the
# host's name for 127.0.0.1, which needs ooSockets' P10.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$(cd "${1:-$root/build}" && pwd)"
[ -f "$root/tests/framework/ooTest.frm" ] || "$root/scripts/get-oorexxunit.sh"
d="$(mktemp -d)"
cp "$root"/compat/socket.cls "$root"/compat/streamsocket.cls "$root"/compat/compatDemo.rex \
   "$root"/rxsock/test/*.testGroup "$d"/
if command -v cygpath > /dev/null 2>&1; then
  export REXX_PATH="$(cygpath -w "$build");$(cygpath -w "$root/tests/framework")"
  export PATH="$build:$PATH"
else
  export REXX_PATH="$build:$root/tests/framework"
  export LD_LIBRARY_PATH="$build${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export DYLD_LIBRARY_PATH="$build${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
fi
cd "$d"
rc=0
echo "== compatDemo.rex"
rexx compatDemo.rex > demo.log 2>&1 || rc=1
cat demo.log
grep -q "all checks passed" demo.log || rc=1
for g in streamSocketClass socketClass; do
  echo "== $g.testGroup"
  rexx $g.testGroup > $g.log 2>&1
  grep -E 'Tests ran|Failures:|Errors:' $g.log
  bad="$(grep -A1 -E '^\[(failure|error)\]' $g.log | sed -n 's/^ *Test: *//p' | grep -v '^TEST_HOSTINFO_NAME$')"
  grep -B1 -A12 -E '^\[(failure|error)\]' $g.log | head -60
  if [ -n "$bad" ]; then echo "unexpected: $bad"; rc=1; fi
done
exit $rc
