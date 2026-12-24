#!/usr/bin/env bash
# probes/negotiate/run.sh <build directory>: viaProxy through squid with
# Negotiate (Kerberos: MIT's KDC, on port 18890) and with NTLM (samba's
# ntlm_auth, which takes only NTLMv2), over http:// and https://, on this
# machine alone. As root: it adds proxy.example.test to /etc/hosts and, for the
# time it runs, an account "ana" of samba's and winbind's daemon. Test accounts only.
#   apt-get install krb5-kdc krb5-admin-server krb5-user squid-openssl samba winbind
# rexx on PATH and its lib on LD_LIBRARY_PATH.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; build="$(cd "$1" && pwd)"
export REXX_PATH="$build" LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}" PATH="$PATH:/usr/sbin:/sbin"
unset http_proxy https_proxy all_proxy no_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY
W="$(mktemp -d)"; chmod 755 "$W"; pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true; sleep 1; rm -rf "$W"' EXIT
grep -q proxy.example.test /etc/hosts || printf '127.0.0.1 proxy.example.test\n127.0.0.2 other.example.test\n' >> /etc/hosts
id ana > /dev/null 2>&1 || useradd -M -s /usr/sbin/nologin ana

# Kerberos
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
{ kdb5_util create -s -r EXAMPLE.TEST -P master-test
  kadmin.local -q "addprinc -pw secret-test ana"
  kadmin.local -q "addprinc +requires_preauth -pw secret-test eva"
  kadmin.local -q "addprinc -pw secret-test -allow_tix lena"
  kadmin.local -q "addprinc -pw secret-test -expire 2020-01-01 olga"
  kadmin.local -q "addprinc -pw secret-test -pwexpire 2020-01-01 paul"
  kadmin.local -q "addprinc -randkey HTTP/proxy.example.test"
  kadmin.local -q "ktadd -k $W/http.keytab HTTP/proxy.example.test"; } > "$W/kdc.log" 2>&1
chmod 644 "$W/http.keytab"
krb5kdc -n > "$W/kdc.out" 2>&1 & pids+=($!)

# samba: a standalone server that takes only NTLMv2
mkdir -p "$W"/smb/{p,lock,s,c,l,ncalrpc}
cat > "$W/smb.conf" <<C
[global]
 workgroup = PROBE
 netbios name = PROXYBOX
 server role = standalone server
 private dir = $W/smb/p
 lock directory = $W/smb/lock
 state directory = $W/smb/s
 cache directory = $W/smb/c
 pid directory = $W/smb/l
 log file = $W/smb/l/log.%m
 ncalrpc dir = $W/smb/ncalrpc
 interfaces = lo
 bind interfaces only = yes
 smb ports = 14450
 disable netbios = yes
 ntlm auth = ntlmv2-only
C
printf 'secret-test\nsecret-test\n' | smbpasswd -c "$W/smb.conf" -s -a ana > /dev/null
mkdir -p /run/samba                  # setsid: at their end they send SIGTERM to their whole process group
setsid smbd -F --no-process-group -s "$W/smb.conf" > /dev/null 2>&1 & pids+=($!)
setsid winbindd -F --no-process-group -s "$W/smb.conf" > /dev/null 2>&1 & pids+=($!)
usermod -a -G winbindd_priv proxy

# squid: Kerberos, NTLM, NTLM as Negotiate, Kerberos and Basic, and over TLS
openssl req -x509 -newkey rsa:2048 -nodes -days 3 -subj /CN=proxy.example.test \
  -addext 'subjectAltName=DNS:proxy.example.test' -keyout "$W/key.pem" -out "$W/cert.pem" 2> /dev/null
cat "$W/cert.pem" "$W/key.pem" > "$W/proxy.pem"; chmod 644 "$W/proxy.pem"
cat > "$W/none.sh" <<C
#!/bin/sh
while read -r line; do case \$line in 'ana secret-test') echo OK;; *) echo ERR;; esac; done
C
chmod 755 "$W/none.sh"
krb="auth_param negotiate program /usr/lib/squid/negotiate_kerberos_auth -k $W/http.keytab -s HTTP/proxy.example.test@EXAMPLE.TEST
auth_param negotiate children 2"
squid_() {                      # port, tls port, authentication
  mkdir -p "$W/$1"; chown proxy "$W/$1"
  cat > "$W/$1.conf" <<C
http_port 127.0.0.1:$1
http_port 127.0.0.2:$1
https_port 127.0.0.1:$2 tls-cert=$W/proxy.pem
visible_hostname proxy.example.test
$3
acl ports port 1-65535
acl known proxy_auth REQUIRED
http_access allow known ports
http_access deny all
cache deny all
access_log none
cache_log $W/$1/log
pid_filename $W/$1/pid
coredump_dir $W/$1
C
  squid -N -f "$W/$1.conf" > /dev/null 2>&1 & pids+=($!)
}
squid_ 18891 18896 "$krb"
squid_ 18892 18897 "auth_param ntlm program /usr/bin/ntlm_auth --configfile=$W/smb.conf --helper-protocol=squid-2.5-ntlmssp --domain=PROXYBOX
auth_param ntlm children 2"
squid_ 18893 18898 "auth_param negotiate program /usr/bin/ntlm_auth --configfile=$W/smb.conf --helper-protocol=gss-spnego --domain=PROXYBOX
auth_param negotiate children 2"
squid_ 18894 18899 "$krb
auth_param basic program $W/none.sh
auth_param basic realm r"
sleep 4
chgrp winbindd_priv "$W/smb/s/winbindd_privileged"     # where ntlm_auth, run by squid, asks
bad=0; echo secret-test | kinit -c "FILE:$W/cc" ana > /dev/null
chmod 600 "$W/cc"
KRB5CCNAME="FILE:$W/cc" rexx "$here/through.rex" ticket "$W/cert.pem" || bad=1
KRB5CCNAME="FILE:$W/none" rexx "$here/through.rex" none "$W/cert.pem" || bad=1
if [ -n "${HOLD:-}" ]; then echo "$W"; sleep "$HOLD"; fi   # to try by hand
exit $bad
