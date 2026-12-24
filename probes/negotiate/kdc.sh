#!/bin/sh
# A Kerberos server (MIT) for the probe, on this machine's port 18888, and in
# ./realm what a client needs: a ticket (cc), the proxy's keytab. Test
# accounts only. usage: kdc.sh [sbin directory of krb5]
set -e
cd "$(dirname "$0")"; W=$PWD/realm; rm -rf "$W"; mkdir -p "$W/db"
[ -n "$1" ] && PATH="$1:$1/../bin:$PATH"; PATH="$PATH:/usr/sbin:/sbin"; export PATH
sed "s/@KDC@/127.0.0.1/" krb5.conf.in > "$W/krb5.conf"
cat > "$W/kdc.conf" <<C
[kdcdefaults]
 kdc_listen = 0.0.0.0:18888
 kdc_tcp_listen = 0.0.0.0:18888
[realms]
 EXAMPLE.TEST = {
  database_name = $W/db/principal
  key_stash_file = $W/db/stash
 }
C
KRB5_CONFIG=$W/krb5.conf KRB5_KDC_PROFILE=$W/kdc.conf; export KRB5_CONFIG KRB5_KDC_PROFILE
kdb5_util create -s -r EXAMPLE.TEST -P master-test > /dev/null
kadmin.local -q "addprinc -pw secret-test ana" > /dev/null
kadmin.local -q "addprinc -pw secret-test eva" > /dev/null
kadmin.local -q "addprinc -pw secret-test -allow_tix lena" > /dev/null               # locked
kadmin.local -q "addprinc -pw secret-test -expire 2020-01-01 olga" > /dev/null       # expired
kadmin.local -q "addprinc -pw secret-test -pwexpire 2020-01-01 paul" > /dev/null     # its password
kadmin.local -q "addprinc -randkey HTTP/proxy.example.test" > /dev/null
kadmin.local -q "ktadd -k $W/http.keytab HTTP/proxy.example.test" > /dev/null
krb5kdc -P "$W/kdc.pid"; sleep 1
echo secret-test | kinit -c "FILE:$W/cc" ana > /dev/null
rm -rf "$W/db/acl"; chmod -R a+rX "$W"; echo "KDC running"
