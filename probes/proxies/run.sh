#!/usr/bin/env bash
# probes/proxies/run.sh <build directory>: viaProxy through real proxies, on
# this machine: tinyproxy (HTTP, Basic, closing after its 407), squid (HTTP;
# Digest and Basic, keeping the connection), microsocks (SOCKS5, with and
# without a password) and Dante (SOCKS4 and SOCKS5; it takes no SOCKS4a), and
# over TLS (https://) squid and stunnel in front of tinyproxy, to an echo
# server of Rexx's, by name and by address. Needs them installed (apt-get
# install tinyproxy squid-openssl stunnel4 microsocks dante-server
# apache2-utils); rexx on PATH and its lib on LD_LIBRARY_PATH; as root (Dante).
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
https_port 127.0.0.1:18888 tls-cert=$work/proxy.pem
acl all_ports port 1-65535
http_access allow localhost all_ports
http_access deny all
cache deny all
access_log none
cache_log $work/squid.log
pid_filename $work/squid.pid
coredump_dir $work
EOF
cp "$here/../../tests/certs/selfsigned.pem" "$work/proxy.pem"; chmod 644 "$work/proxy.pem"
printf 'foreground = yes\npid =\n[p]\naccept = 127.0.0.1:18889\nconnect = 127.0.0.1:18882\ncert = %s\n' "$work/proxy.pem" > "$work/stunnel.conf"
stunnel4 "$work/stunnel.conf" > /dev/null 2>&1 & pids+=($!)
squid -N -f "$work/squid.conf" > /dev/null 2>&1 & pids+=($!)
# squid with Digest (MD5: all it has) and Basic, for ana and secret
echo "ana:realm1:$(printf 'ana:realm1:secret' | md5sum | cut -d' ' -f1)" > "$work/digest.pw"
htpasswd -bc "$work/basic.pw" ana secret 2> /dev/null
sed -e "s/18883/18886/" -e "/^https_port/d" -e "s#\(pid_filename\|cache_log\) $work/squid#\1 $work/squid2#" \
    -e "/^http_access allow/i auth_param digest program /usr/lib/squid/digest_file_auth -c $work/digest.pw\nauth_param digest realm realm1\nauth_param basic program /usr/lib/squid/basic_ncsa_auth $work/basic.pw\nauth_param basic realm realm1\nacl auth proxy_auth REQUIRED" \
    -e "s/^http_access allow localhost all_ports/http_access allow localhost auth all_ports/" "$work/squid.conf" > "$work/squid2.conf"
squid -N -f "$work/squid2.conf" > /dev/null 2>&1 & pids+=($!)
cat > "$work/danted.conf" <<EOF
logoutput: $work/danted.log
internal: 127.0.0.1 port = 18887
external: 127.0.0.1
socksmethod: none
clientmethod: none
user.privileged: root
user.unprivileged: nobody
client pass { from: 127.0.0.0/8 to: 0.0.0.0/0 }
socks pass { from: 127.0.0.0/8 to: 0.0.0.0/0 protocol: tcp }
EOF
danted -f "$work/danted.conf" > /dev/null 2>&1 & pids+=($!)
microsocks -i 127.0.0.1 -p 18884 > /dev/null 2>&1 & pids+=($!)
microsocks -i 127.0.0.1 -p 18885 -u ana -P secret > /dev/null 2>&1 & pids+=($!)
sleep 3
rexx "$here/through.rex" "$here/../../tests/certs/"
