#!/usr/bin/env bash
# Josep Maria's delivery of 11/12/2026 (main e3d7801), checked on Linux,
# macOS and Windows (branch rony/unix-peer-ended; no change to the library).
# $1: the directory with the library and oosockets.cls.
#  A. A peer that has ended: what peerProcess, peerUser and peerUserId say
#     while it runs and after it has ended, on each system.
#  A2. A peer that ended before its connection was accepted.
#  B. Windows: the pair's check (CVE-2024-3219): an attacker watching the
#     temporary directory, with the window widened to 500 ms
#     (OOSOCKETS_TEST_PAIR_DELAY), and 300 pairs as they are.
#  C. Linux and macOS: UnixDatagramSocket without a path (answered; its
#     file removed by close) and sendTimeout.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
lib="$(cd "$1" && pwd)"
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) win=1 ;; *) win=0 ;; esac
if [ $win = 1 ]; then
  export MSYS_NO_PATHCONV=1
  wp() { cygpath -w "$1"; }
  export REXX_PATH="$(cygpath -w "$lib")"
else
  wp() { echo "$1"; }
  export REXX_PATH="$lib"
  export LD_LIBRARY_PATH="$lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export DYLD_LIBRARY_PATH="$lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
fi
export PATH="$lib:$PATH"
work="$(mktemp -d)"
rx() { rexx "$(wp "$here/$1")" "${@:2}"; }
echo "system: $(uname -s) $(uname -r) $(uname -m); ooRexx: $(rexx -v 2>&1 | head -1)"

echo
echo "=================== A. a peer that has ended"
sock="$(wp "$work/ended.sock")"; pidf="$(wp "$work/ended.pid")"; go="$(wp "$work/ended.go")"
rx server.rex "$sock" 1 "$pidf" "$go" > "$work/server.txt" 2>&1 &
spid=$!
rx client.rex "$sock" 2 | sed 's/^/  /'
for i in $(seq 1 100); do [ -s "$work/ended.pid" ] && break; sleep 0.1; done
sleep 1
echo "the peer has ended" > "$work/ended.go"
wait $spid
sed 's/\r$//; s/^/  /' "$work/server.txt"

echo
echo "=================== A2. a peer that ended before its connection was accepted"
sock2="$(wp "$work/late.sock")"; go2="$(wp "$work/late.go")"
rx late.rex "$sock2" "$go2" > "$work/late.txt" 2>&1 &
spid=$!
rx client.rex "$sock2" 0 | sed 's/^/  /'
sleep 1
echo "the peer has ended" > "$work/late.go"
wait $spid
sed 's/\r$//; s/^/  /' "$work/late.txt"

if [ $win = 1 ]; then
  echo
  echo "=================== B. the Windows pair and another process of the same user"
  echo "--- B1. the window widened to 500 ms (OOSOCKETS_TEST_PAIR_DELAY), an attacker watching"
  rx attacker.rex 20 > "$work/attacker1.txt" 2>&1 &
  apid=$!
  sleep 3
  OOSOCKETS_TEST_PAIR_DELAY=500 rx pair.rex 3 2>&1 | sed 's/^/  /'
  wait $apid
  sed 's/\r$//; s/^/  /' "$work/attacker1.txt"
  echo "--- B2. 300 pairs as they are, an attacker watching"
  rx attacker.rex 45 > "$work/attacker2.txt" 2>&1 &
  apid=$!
  sleep 3
  rx pair.rex 300 > "$work/pairs.txt" 2>&1
  echo "  pairs made: $(grep -c '^pair [0-9]*: this' "$work/pairs.txt"); failed: $(grep -c 'pair failed' "$work/pairs.txt");" \
       "an end whose peer is not this process: $(grep '^pair [0-9]*: this' "$work/pairs.txt" | awk '{gsub(",","",$5); gsub(",","",$8); if ($5 != $8 || $5 != $11) n++} END {print n+0}')"
  grep -E "failed|got nothing" "$work/pairs.txt" | head -5 | sed 's/^/  /'
  wait $apid
  sed 's/\r$//; s/^/  /' "$work/attacker2.txt"
else
  echo
  echo "=================== C. UnixDatagramSocket without a path, and sendTimeout"
  rx dgram.rex 2>&1 | sed 's/^/  /'
fi
