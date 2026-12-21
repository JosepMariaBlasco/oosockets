#!/usr/bin/env bash
# probes/proxies/run.sh <build directory>: viaProxy through real proxies, on
# this machine: tinyproxy, squid (HTTP, with and without a password) and
# microsocks (SOCKS5, the same), to an echo server of Rexx's, by name and by
# address. Needs them installed (apt-get install tinyproxy squid microsocks);
# rexx on PATH and its lib on LD_LIBRARY_PATH.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; build="$(cd "$1" && pwd)"
export REXX_PATH="$build" LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}"
work="$(mktemp -d)"; chmod 777 "$work"; pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true; sleep 1; rm -rf "$work"' EXIT
conf() { printf 'Port %s\nListen 127.0.0.1\nTimeout 30\nMaxClients 20\n' "$1"; }
conf 18881 > "$work/t1"; { conf 18882; echo 'BasicAuth ana secret'; } > "$work/t2"
tinyproxy -d -c "$work/t1" > /dev/null 2>&1 & pids+=($!)
tinyproxy -d -c "$work/t2" > /dev/null 2>&1 & pids+=($!)
cat > "$work/squid.conf" <<EOF
http_port 127.0.0.1:18883
acl all_ports port 1-65535
http_access allow localhost all_ports
http_access deny all
cache deny all
access_log none
cache_log $work/squid.log
pid_filename $work/squid.pid
coredump_dir $work
EOF
squid -N -f "$work/squid.conf" > /dev/null 2>&1 & pids+=($!)
microsocks -i 127.0.0.1 -p 18884 > /dev/null 2>&1 & pids+=($!)
microsocks -i 127.0.0.1 -p 18885 -u ana -P secret > /dev/null 2>&1 & pids+=($!)
sleep 3
rexx "$here/through.rex"
