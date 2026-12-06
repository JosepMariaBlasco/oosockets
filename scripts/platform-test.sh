#!/usr/bin/env bash
# One platform, start to end: gets ooRexx (SourceForge's build for the
# platform, or from SVN), builds oosockets against it, runs every test.
#   scripts/platform-test.sh <build> [trunk|svn] [cmake arguments...]
#   build: SourceForge's platform name (fedora43.x86_64, freebsd14.amd64, ...)
# The tools: scripts/platform-tools.sh.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$1"; version="${2:-trunk}"; shift; [ $# -gt 0 ] && shift
cd "$root"
echo "===== $(uname -srm); $(c++ --version 2>&1 | head -1); $(cmake --version | head -1)"
echo "===== OpenSSL: $(openssl version 2>&1 || echo 'no openssl command')"
home="$(scripts/get-oorexx.sh "$version" "$build" "${OOREXX_DEST:-$root/.oorexx}")"
export PATH="$home/bin:$PATH"
export LD_LIBRARY_PATH="$home/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
rexx -v > /dev/null          # it runs here at all
echo "===== $(rexx -v | head -1); $(rexx -v | grep -i 'addressing')"
rm -rf build-platform
cmake -S . -B build-platform -DCMAKE_BUILD_TYPE=Release -DOOREXX_HOME="$home" "$@"
cmake --build build-platform
scripts/get-oorexxunit.sh
# OOSOCKETS_GROUPS: only these groups (a system without OpenSSL 3: not TLS's)
# shellcheck disable=SC2086
# PROBE (openssl4-probe): each group alone, five minutes at most, TLS
# first and DTLS last, so that one that hangs does not hide the others.
rc=0
echo "===== probes/openssl4/keytool.rex"
REXX_PATH="$root/build-platform" LD_LIBRARY_PATH="$root/build-platform:$LD_LIBRARY_PATH" \
  timeout 300 rexx probes/openssl4/keytool.rex "$root/tests/certs" || echo "===== keytool.rex: exit $?"
for g in DTLSSocket; do   # the others passed (run 47638728959)
  [ -f "$root/tests/$g.testGroup" ] || continue
  timeout 300 scripts/test.sh "$root/build-platform" $g || { echo "===== $g: exit $?"; rc=1; }
done
exit $rc
