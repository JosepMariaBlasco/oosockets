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
  Linux)  export LD_LIBRARY_PATH="$WITH/lib" PATH="$PWD:$PWD/framework:$PATH" ;;
  *)      export PATH="$(cygpath -u "$WITH")/bin:$PWD:$PWD/framework:$PATH" REXX_PATH="$(cygpath -w "$PWD");$(cygpath -w "$PWD/framework")" ;;
esac
P0="$PATH"
for k in WITHOUT WITH; do
  export LD_LIBRARY_PATH="${!k}/lib" PATH="${!k}/bin:$P0"; echo "################ $k: $(rexx -v | head -1)"
  rexx testOORexx.rex -R ooRexx/base > "$RUNNER_TEMP/$k.log" 2>&1; echo "exit $?"
  grep -A6 -E '^\[(failure|error)\]' "$RUNNER_TEMP/$k.log" | cut -c1-220 | head -150; grep -E '^(Tests ran|Assertions|Failures|Errors|Total time)' "$RUNNER_TEMP/$k.log"
done
