#!/usr/bin/env bash
# Puts ooSockets' tests into a working copy of ooRexx's test/trunk:
#   integration/apply-tests.sh <working copy of test/trunk>
# tests/*.testGroup, peer.cls and certs/ (with certs/rev/ and certs/online/) -> ooRexx/extensions/sockets/.
# They run there as they are, with ooRexx's own runner:
#   rexx testOORexx.rex -R ooRexx/extensions/sockets
# (run.rex, ooSockets' own runner, stays here: under ooRexx's, the groups
# and tests that need OpenSSL 3 leave themselves out where there is none.)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
wc="$1"
[ -f "$wc/testOORexx.rex" ] && [ -d "$wc/ooRexx/extensions" ] || { echo "$wc is not ooRexx's test/trunk" >&2; exit 1; }
dest="$wc/ooRexx/extensions/sockets"
mkdir -p "$dest/certs"
# A group renamed here (Socket to TCPSocket, 6/12/2026) must not stay there
# under its old name.
rm -f "$dest"/*.testGroup
cp "$here"/../tests/*.testGroup "$here/../tests/peer.cls" "$dest/"
cp -R "$here"/../tests/certs/. "$dest/certs/"
echo "ooSockets' tests are in $dest" >&2
