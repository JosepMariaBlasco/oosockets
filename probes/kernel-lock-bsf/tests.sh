#!/usr/bin/env bash
# tests.sh: ooRexx's own tests of its base (with the two new ones of the patch), with $WITH
here="$(cd "$(dirname "$0")" && pwd)"; t="$RUNNER_TEMP/test-trunk"; root="$here/../.."
if command -v svn > /dev/null; then
  svn checkout -q --depth immediates -r "$OOREXX_TEST_REV" https://svn.code.sf.net/p/oorexx/code-0/test/trunk "$t"
  svn update -q --set-depth infinity "$t/framework"; svn update -q --set-depth immediates "$t/ooRexx"; svn update -q --set-depth infinity "$t/ooRexx/base"
else
  "$root/scripts/svn-fetch.py" --immediates test/trunk "$OOREXX_TEST_REV" "$t"
  "$root/scripts/svn-fetch.py" test/trunk/framework "$OOREXX_TEST_REV" "$t/framework"
  "$root/scripts/svn-fetch.py" test/trunk/ooRexx/base "$OOREXX_TEST_REV" "$t/ooRexx/base"
fi
patch -p1 -d "$t" < "$here/2207-test.patch"; cd "$t"
case "$(uname -s)" in
  Darwin) export DYLD_LIBRARY_PATH="$WITH/lib" PATH="$WITH/bin:$PWD:$PWD/framework:$PATH" ;;
  Linux)  export LD_LIBRARY_PATH="$WITH/lib" PATH="$WITH/bin:$PWD:$PWD/framework:$PATH" ;;
  *)      export PATH="$(cygpath -u "$WITH")/bin:$PWD:$PWD/framework:$PATH" REXX_PATH="$(cygpath -w "$PWD");$(cygpath -w "$PWD/framework")" ;;
esac
rexx testOORexx.rex -R ooRexx/base/concurrency | tail -25
rexx testOORexx.rex -R ooRexx/base > "$RUNNER_TEMP/base.log" 2>&1; echo "exit $?"
grep -A12 -E '^\[(failure|error)\]' "$RUNNER_TEMP/base.log" | cut -c1-220 | head -120; tail -18 "$RUNNER_TEMP/base.log"
