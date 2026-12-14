#!/usr/bin/env bash
# The online-windows probe (README.md). $1: the directory of the library.
# Round 2 (14/12/2026): where the intermediate Windows fetched is kept, and
# an engine whose intermediates are restricted to the peer's.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
lib="$(cygpath -w "$1")"
export REXX_PATH="$lib" PATH="$1:$PATH"
stores() {
  echo "probe: CurrentUser\\CA has: $(certutil -user -store CA 2>/dev/null | grep -i -c 'ooSockets online') of ours;" \
       "LocalMachine\\CA: $(certutil -store CA 2>/dev/null | grep -i -c 'ooSockets online');" \
       "URL cache: $(certutil -urlcache 2>/dev/null | grep -c '127.0.0.1:39847')"
}
c() { echo; echo "== PROBE_ENGINE=$1 client ${*:2}"; PROBE_ENGINE="$1" rexx "$(cygpath -w "$here/probe.rex")" client "${@:2}" 2>&1 | grep -E "^probe:"; stores; }

echo "#### 1. Where it is kept, and an engine restricted to the peer's intermediates"
stores
echo "# restricted (now ooSockets' way): aia.pem, whose issuer is fetched.cer"
c restricted n aia.pem
c restricted yn aia.pem
c restricted n aia.pem
echo "# a server that sends its intermediate: accepted, restricted or not"
c restricted n ok.pem
echo "# own (an engine of its own, the system's intermediates allowed): aiap7.pem"
c own n aiap7.pem
c own yn aiap7.pem
c own n aiap7.pem
echo "# the URL cache emptied (certutil -urlcache * delete), then own again"
certutil -urlcache '*' delete > /dev/null 2>&1; stores
c own n aiap7.pem

echo; echo "#### 2. A client of the system's trust (root.pem in LocalMachine\\Root), restricted"
certutil -addstore Root "$(cygpath -w "$here/../../tests/certs/online/root.pem")" > /dev/null && echo "(root.pem added to LocalMachine\\Root)"
c restricted n aiaoff.pem system
c restricted yn aiaoff.pem system
c restricted n aiaoff.pem system
c restricted n ok.pem system
