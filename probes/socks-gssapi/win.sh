#!/bin/bash
# In MSYS2, after ../negotiate/win-kdc.sh: two names more for the proxy, the
# server (Heimdal's library) and messages.exe, with SSPI.
set -x
W=/tmp/realm; export KRB5_CONFIG=$W/krb5.conf PATH=/usr/bin:/usr/sbin:/usr/libexec:/usr/lib/heimdal:$PATH
bash probes/negotiate/win-kdc.sh > $W.log 2>&1; tail -3 $W.log
for s in rcmd socks; do kadmin -l add --random-key --use-defaults $s/proxy.example.test; kadmin -l ext_keytab -k FILE:$W/socks.keytab $s/proxy.example.test; done
pacman -Ql heimdal-devel | grep -E 'gssapi.*(\.h|\.a)$'
g++ -std=gnu++11 -w -o server probes/socks-gssapi/server.cpp -lgssapi || exit 1
KRB5_KTNAME=FILE:$W/socks.keytab ./server 18889 > server.log 2>&1 &
sleep 2; ./messages.exe 127.0.0.1 18889 ana secret-test; rc=$?
cat server.log; exit $rc
