#!/bin/sh
# The Kerberos server of ../negotiate/kdc.sh (port 18888), with the names rcmd
# and socks for the proxy, and server.cpp on port 18889. Test accounts only.
# usage: host.sh [krb5's prefix]
set -e
cd "$(dirname "$0")"; P=$1
sh ../negotiate/kdc.sh ${P:+$P/sbin}
[ -n "$P" ] && PATH="$P/sbin:$P/bin:$PATH"; PATH="$PATH:/usr/sbin:/sbin"
W=$PWD/../negotiate/realm; KRB5_CONFIG=$W/krb5.conf KRB5_KDC_PROFILE=$W/kdc.conf; export PATH KRB5_CONFIG KRB5_KDC_PROFILE
for s in rcmd socks; do
  kadmin.local -q "addprinc -randkey $s/proxy.example.test" > /dev/null
  kadmin.local -q "ktadd -k $W/socks.keytab $s/proxy.example.test" > /dev/null
done
${CXX:-c++} -std=c++11 -w ${P:+-I$P/include} -o server server.cpp ${P:+-L$P/lib} -lgssapi_krb5
KRB5_KTNAME=FILE:$W/socks.keytab nohup ./server 18889 > server.log 2>&1 &
sleep 1; chmod -R a+rX "$W"; echo "server running"
