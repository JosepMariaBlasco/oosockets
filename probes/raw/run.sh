#!/bin/sh
# Compiles the probe and runs it (as root if it can), with the default
# gateway and a public address besides the loopback ones.
uname -a
LIBS=; [ "$(uname -s)" = SunOS ] && LIBS="-lsocket -lnsl"
CC=cc; command -v cc > /dev/null 2>&1 || CC=gcc
$CC -Wall -o /tmp/rawprobe "$(dirname "$0")/probe.c" $LIBS || exit 1
GW=$(netstat -rn 2> /dev/null | awk '($1 == "default" || $1 == "0.0.0.0") && $2 ~ /^[0-9.]+$/ { print $2; exit }')
[ -z "$GW" ] && GW=$(ip route 2> /dev/null | awk '$1 == "default" { print $3; exit }')
echo "gateway: $GW"
ls -l /bin/ping /sbin/ping /usr/bin/ping /usr/sbin/ping /sbin/ping6 2> /dev/null
[ -r /proc/sys/net/ipv4/ping_group_range ] && echo "ping_group_range: $(cat /proc/sys/net/ipv4/ping_group_range)"
S=; [ "$(id -u 2> /dev/null)" != 0 ] && command -v sudo > /dev/null 2>&1 && S=sudo
$S /tmp/rawprobe $GW 1.1.1.1
