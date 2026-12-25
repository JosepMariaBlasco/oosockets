#!/usr/bin/env bash
# probes/socks-gssapi/run.sh <build directory> <sockd>: viaProxy through Dante
# with Kerberos (RFC 1961; MIT's KDC, on port 18890), on this machine alone. As
# root: it adds proxy.example.test to /etc/hosts. Test accounts only.
#   apt-get install krb5-kdc krb5-admin-server krb5-user
# sockd: Dante's, built with libkrb5-dev there (Ubuntu's package has no GSS-API).
# rexx on PATH and its lib on LD_LIBRARY_PATH.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; build="$(cd "$1" && pwd)"; sockd="$2"
export REXX_PATH="$build:$here/../../tests" LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}" PATH="$PATH:/usr/sbin:/sbin"
unset http_proxy https_proxy all_proxy no_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY
W="$(mktemp -d)"; chmod 755 "$W"; pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true; sleep 1; rm -rf "$W"' EXIT
grep -q proxy.example.test /etc/hosts || printf '127.0.0.1 proxy.example.test\n127.0.0.2 other.example.test\n' >> /etc/hosts
cat > "$W/krb5.conf" <<C
[libdefaults]
 default_realm = EXAMPLE.TEST
 dns_lookup_kdc = false
 dns_lookup_realm = false
 rdns = false
[realms]
 EXAMPLE.TEST = {
  kdc = 127.0.0.1:18890
  kdc = tcp/127.0.0.1:18890
 }
[domain_realm]
 .example.test = EXAMPLE.TEST
C
cat > "$W/kdc.conf" <<C
[kdcdefaults]
 kdc_listen = 127.0.0.1:18890
 kdc_tcp_listen = 127.0.0.1:18890
[realms]
 EXAMPLE.TEST = {
  database_name = $W/principal
  key_stash_file = $W/stash
 }
C
export KRB5_CONFIG="$W/krb5.conf" KRB5_KDC_PROFILE="$W/kdc.conf"
# socks2.example.test: a proxy whose service is "socks" and no other
grep -q socks2.example.test /etc/hosts || echo '127.0.0.1 socks2.example.test' >> /etc/hosts
{ kdb5_util create -s -r EXAMPLE.TEST -P master-test
  kadmin.local -q "addprinc -pw secret-test ana"
  kadmin.local -q "addprinc +requires_preauth -pw secret-test eva"
  for s in rcmd/proxy socks/socks2 own/proxy; do
    kadmin.local -q "addprinc -randkey $s.example.test"
    kadmin.local -q "ktadd -k $W/${s%/*}.keytab $s.example.test"
  done; } > "$W/kdc.log" 2>&1
chmod 644 "$W"/*.keytab
krb5kdc -n > "$W/kdc.out" 2>&1 & pids+=($!)
dante() {                       # port, method, service, levels
  local g=""
  [ "$3" = - ] || g="gssapi.servicename: $3
 gssapi.keytab: FILE:$W/$3.keytab
 gssapi.enctype: $4"
  cat > "$W/$1.conf" <<C
logoutput: $W/$1.log
internal: 127.0.0.1 port = $1
external: lo
clientmethod: none
socksmethod: $2
user.privileged: root
user.unprivileged: nobody
client pass { from: 0/0 to: 0/0
 $g }
socks pass { from: 0/0 to: 0/0
 socksmethod: $2
 $g
 log: error connect disconnect }
C
  "$sockd" -f "$W/$1.conf" -p "$W/$1.pid" -N 1 > "$W/$1.out" 2>&1 & pids+=($!)
}
dante 19001 gssapi rcmd "clear integrity confidentiality"
dante 19002 gssapi socks "integrity confidentiality"
dante 19003 gssapi rcmd "integrity"
dante 19004 gssapi rcmd "clear"
dante 19005 gssapi own "confidentiality"
dante 19006 "gssapi none" rcmd "confidentiality"
sleep 2
cd "$here"
echo "== without a ticket"
KRB5CCNAME="FILE:$W/none" rexx through.rex none
echo "== with one"
echo secret-test | kinit -c "FILE:$W/cc" ana > /dev/null
KRB5CCNAME="FILE:$W/cc" rexx through.rex ticket
