#!/usr/bin/env bash
# Three questions of Rony's mail of 11/12/2026 about P16's rest, on Windows
# (branch rony/windows-unix-peer; the library is built with
# OOSOCKETS_PAIR_PROBE, which prints "probe:" lines from UnixSocket~pair).
# $1: the directory with oosockets.dll and oosockets.cls.
#  1. UnixSocket~pair: can another process of the same user connect to the
#     pair's listener before the pair's own connect (as CPython's
#     CVE-2024-3219)? How long is the window, as it is and widened?
#  2. peerProcess, peerUser, peerUserId after the peer has ended: what they
#     say, and, once its process id has gone to another process (of the
#     same user, of another user), whose user they name.
#  3. A standard user's server and an elevated client, and the other way
#     round: peerUser; and what OpenProcessToken, WTSEnumerateProcessesEx
#     and WMI's GetOwner tell the standard user about the elevated process.
set -uo pipefail
export MSYS_NO_PATHCONV=1
here="$(cd "$(dirname "$0")" && pwd)"
lib="$(cd "$1" && pwd)"
export REXX_PATH="$(cygpath -w "$lib")"
export PATH="$lib:$PATH"
work="$(mktemp -d)"
rx() { rexx "$(cygpath -w "$here/$1")" "${@:2}"; }
psf() { powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$here/$1")" "${@:2}"; }
show() { for f in "$@"; do [ -s "$f" ] && sed 's/\r$//' "$f"; done; return 0; }

cmd /c ver | grep -i version
winwhoami=/c/Windows/System32/whoami.exe
echo "runner: $($winwhoami | tr -d '\r'), $($winwhoami /groups | grep -i 'mandatory label' | sed 's/  */ /g' | cut -c1-70)"

echo
echo "=================== 1. UnixSocket~pair and another process of the same user"
echo "--- 1a. the window as it is: ten pairs, nobody watching"
rx pair.rex 10 2>&1 | grep -E "probe: from|pair [0-9]+:" | sed 's/^/  /'
echo "--- 1b. the window widened to 500 ms (OOSOCKETS_PROBE_PAIR_DELAY), an attacker watching"
rx attacker.rex 20 > "$work/attacker1.txt" 2>&1 &
apid=$!
sleep 3
OOSOCKETS_PROBE_PAIR_DELAY=500 rx pair.rex 1 2>&1 | sed 's/^/  /'
wait $apid
show "$work/attacker1.txt" | sed 's/^/  /'
echo "--- 1c. the window as it is, an attacker watching, 300 pairs"
rx attacker.rex 45 > "$work/attacker2.txt" 2>&1 &
apid=$!
sleep 3
rx pair.rex 300 > "$work/pairs.txt" 2>&1
echo "  pairs made: $(grep -c '^pair [0-9]*: this' "$work/pairs.txt"); failed: $(grep -c 'pair failed' "$work/pairs.txt");" \
     "connected to ANOTHER PROCESS: $(grep -c 'ANOTHER PROCESS' "$work/pairs.txt")"
grep -E "probe: from" "$work/pairs.txt" | awk '{print $8}' | sort -n | awk '{a[NR]=$1} END {if (NR) print "  window (microseconds): min " a[1] ", median " a[int((NR+1)/2)] ", max " a[NR] " (" NR " pairs)"}'
grep -E "ANOTHER|failed" "$work/pairs.txt" | head -5 | sed 's/^/  /'
wait $apid
show "$work/attacker2.txt" | sed 's/^/  /'

echo
echo "=================== the standard user oosprobe, and a folder both users may use"
export OOSPROBE_PASS='Oos-Probe-2026!x'
powershell -NoProfile -Command "New-LocalUser -Name oosprobe -Password (ConvertTo-SecureString \$env:OOSPROBE_PASS -AsPlainText -Force) -PasswordNeverExpires | Out-Null; Add-LocalGroupMember -Group Users -Member oosprobe; 'New-LocalUser oosprobe, in Users: ' + (((Get-LocalGroupMember Users).Name -match 'oosprobe') -join ' ')"
powershell -NoProfile -Command "Set-Service seclogon -StartupType Manual; Start-Service seclogon; 'seclogon: ' + (Get-Service seclogon).Status"
mkdir -p /c/oosprobe/probe /c/oosprobe/lib
cp "$here"/* /c/oosprobe/probe/
cp -r "$lib"/. /c/oosprobe/lib/
cp -r "$OOREXX_HOME" /c/oosprobe/oorexx
icacls 'C:\oosprobe' /grant 'Everyone:(OI)(CI)F' /T /Q > /dev/null && echo "icacls C:\\oosprobe Everyone full: done"
printf '@echo off\r\nset REXX_PATH=C:\\oosprobe\\lib\r\nset PATH=C:\\oosprobe\\lib;C:\\oosprobe\\oorexx\\bin;%%PATH%%\r\n"C:\\oosprobe\\oorexx\\bin\\rexx.exe" %%*\r\n' > /c/oosprobe/rx.cmd
asuser() {    # asuser name exe arguments...: run as oosprobe and wait; show its output
  local name="$1" exe="$2"; shift 2
  ASUSER_ARGS="$*" psf asuser.ps1 -Exe "$exe" -Out "C:\\oosprobe\\$name.txt"
  show "/c/oosprobe/$name.txt" "/c/oosprobe/$name.txt.err" | sed 's/^/  | /'
}
asuser whoami 'C:\Windows\System32\whoami.exe' /groups

echo
echo "=================== 2. the peer's credentials after the peer has ended"
echo "--- 2a. control: how soon Windows gives the id of a process that ended again, nobody connected to it"
psf hunt.ps1 -Control -Go 'C:\oosprobe\control.go' | sed 's/^/  /'
for phase in ended same closed other; do
  close=""
  case $phase in
    ended)  echo "--- 2b. the peer has ended; our connection open; its id not hunted" ;;
    same)   echo "--- 2c. the peer has ended; our connection open; processes of the same user started until one gets its id" ;;
    closed) echo "--- 2d. the peer has ended; our connection closed first; processes of the same user hunt its id"; close=close ;;
    other)  echo "--- 2e. the peer has ended; our connection open; processes of oosprobe hunt its id" ;;
  esac
  sock="C:\\oosprobe\\$phase.sock"; pidf="C:\\oosprobe\\$phase.pid"; go="C:\\oosprobe\\$phase.go"
  rm -f "/c/oosprobe/$phase.pid" "/c/oosprobe/$phase.go"
  rx server.rex "$sock" 1 "$pidf" "$go" $close > "$work/server-$phase.txt" 2>&1 &
  spid=$!
  rx client.rex "$sock" 3 | sed 's/^/  /'
  for i in $(seq 1 100); do [ -s "/c/oosprobe/$phase.pid" ] && break; sleep 0.1; done
  target=$(tr -dc '0-9' < "/c/oosprobe/$phase.pid")
  echo "  the peer's process id: $target; still there? $(tasklist /FI "PID eq $target" /NH | tr -d '\r' | grep -v '^$' | head -1)"
  case $phase in
    ended) echo "not hunted" > "/c/oosprobe/$phase.go" ;;
    same|closed) psf hunt.ps1 -TargetPid "$target" -Go "$go" | sed 's/^/  /' ;;
    other) asuser hunt-other powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\oosprobe\probe\hunt.ps1' -TargetPid "$target" -Go "$go"
           [ -s "/c/oosprobe/$phase.go" ] || echo "hunt as oosprobe did not run" > "/c/oosprobe/$phase.go" ;;
  esac
  wait $spid
  show "$work/server-$phase.txt" | sed 's/^/  /'
  echo "  process $target now: $(tasklist /FI "PID eq $target" /V /FO CSV /NH | tr -d '\r' | head -1 | cut -d, -f1,2,7)"
done
taskkill /F /IM PING.EXE > /dev/null 2>&1

echo
echo "=================== 3. a standard user's server, an elevated client"
rx client.rex 'C:\oosprobe\elev.sock' 40 > "$work/client-elev.txt" 2>&1 &
cpid=$!
asuser server-std 'C:\oosprobe\rx.cmd' 'C:\oosprobe\probe\server.rex' 'C:\oosprobe\elev.sock' 1
target=$(grep -m1 "peerProcess:" /c/oosprobe/server-std.txt | tr -dc '0-9\n' | head -1)
if [ -n "$target" ]; then
  echo "--- what oosprobe can learn of the elevated process $target"
  asuser wts-std powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\oosprobe\probe\wts.ps1' -TargetPid "$target"
  echo "--- the same, asked by the elevated runner"
  psf wts.ps1 -TargetPid "$target" | sed 's/^/  /'
fi
wait $cpid
show "$work/client-elev.txt" | sed 's/^/  /'
echo "--- 3b. an elevated server, oosprobe's client"
rx server.rex 'C:\oosprobe\std.sock' 1 > "$work/server-elev.txt" 2>&1 &
spid=$!
sleep 2
asuser client-std 'C:\oosprobe\rx.cmd' 'C:\oosprobe\probe\client.rex' 'C:\oosprobe\std.sock' 3
wait $spid
show "$work/server-elev.txt" | sed 's/^/  /'
