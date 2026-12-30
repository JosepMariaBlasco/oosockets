#!/usr/bin/env bash
# What a Schannel server's sessions do; openssl s_client comes back with them.
# Connections: 1 new; 2 and 3 with the session of the one before; 4 with the first one's again.
cd "$(dirname "$0")"; C=../../tests/certs; openssl version
gcc -w -o ss.exe schannel-server.c -lws2_32 -lsecur32 -lcrypt32 || exit 1
port=39920
for v in 1.2 1.3; do for m in 0 1; do for way in NONE=1 CRED=2 DISABLE=1 DISABLE=2 KEEPCTX=1; do
  port=$((port+1)); echo; echo "===== TLS $v, asks for a certificate: $m, $way"; rm -f s1 s2 s3 s4 out.txt
  env $way ./ss.exe server $port $v $C/server.p12 1 $m 4 > out.txt 2>&1 & P=$!; sleep 1
  for i in 1 2 3 4; do
    case $i in 1) use="";; 2) use=s1;; 3) use=s2;; 4) use=s1;; esac
    in=""; [ -n "$use" ] && { [ -s $use ] && in="-sess_in $use" || echo "   (no session $use)"; }
    printf "  client %d (%s): " $i "${use:-new}"
    (sleep 1.2) | timeout 10 openssl s_client -connect 127.0.0.1:$port -cert $C/client.pem -key $C/client.pem -pass pass:test -tls${v/./_} -sess_out s$i $in 2>&1 | grep -aoE '^(New|Reused),|error:[^:]*:.*' | head -2 | tr '\n' ' '; echo
  done
  sleep 1; kill $P 2>/dev/null; wait $P 2>/dev/null; cut -c1-175 out.txt
done; done; done
