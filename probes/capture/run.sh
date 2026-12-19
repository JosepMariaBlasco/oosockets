#!/bin/sh
# Compiles and runs probe.c as root (P12: packet capture).
cd "$(dirname "$0")" || exit 1
uname -a
cc=cc; command -v cc >/dev/null 2>&1 || cc=gcc
libs=; [ "$(uname -s)" = SunOS ] && libs="-lsocket -lnsl -ldlpi"
$cc -O1 -w -o /tmp/capture-probe probe.c $libs || exit 1
if [ "$(id -u)" = 0 ]; then /tmp/capture-probe; else sudo /tmp/capture-probe; fi
