#!/usr/bin/env bash
# The online-windows probe (README.md). $1: the directory of the library.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
lib="$(cygpath -w "$1")"
export REXX_PATH="$lib" PATH="$1:$PATH"
p() { echo; echo "== $*"; rexx "$(cygpath -w "$here/probe.rex")" "$@" 2>&1 | grep -E "^probe:"; }
c() { echo; echo "== PROBE_ENGINE=$1 client ${*:2}"; PROBE_ENGINE="$1" rexx "$(cygpath -w "$here/probe.rex")" client "${@:2}" 2>&1 | grep -E "^probe:"; }
s() { echo; echo "== PROBE_SERVER_FLAGS=$1 server ${*:2}"; PROBE_SERVER_FLAGS="$1" rexx "$(cygpath -w "$here/probe.rex")" server "${@:2}" 2>&1 | grep -E "^probe:"; }

echo "#### 1. A client that does not fetch, after one that did (Rony's (i))"
echo "# the system's engine (old): aia.pem, whose issuer is fetched.cer"
c old n aia.pem
c old yn aia.pem
c old n aia.pem
echo "# an engine of the verification's own (new): aiap7.pem, fetchedp7.p7c"
c new n aiap7.pem
c new yn aiap7.pem
c new n aiap7.pem

echo; echo "#### 2. Windows' own server: does it go online, per credentials' flags?"
echo "# the root not in the machine's store"
s 0 ok.pem
s 0 aiaoff.pem unfetched.cer
certutil -addstore Root "$(cygpath -w "$here/../../tests/certs/online/root.pem")" > /dev/null && echo "(root.pem added to LocalMachine\\Root)"
echo "# the root in the machine's store"
for f in 0 20000 8000 28000 4000; do
  s $f ok.pem
done
for f in 0 20000 28000; do
  s $f aiaoff.pem unfetched.cer
done

echo; echo "#### 3. A client of the system's trust that does not fetch, after one that did (new)"
c new n aia.pem system
c new yn aia.pem system
