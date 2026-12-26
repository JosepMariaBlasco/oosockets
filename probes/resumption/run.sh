#!/usr/bin/env bash
# What Schannel does with resumed sessions, as a client and as a server; the
# other end is openssl, which says on its own whether a session was reused.
cd "$(dirname "$0")"; C=../../tests/certs; openssl version
gcc -o schannel.exe schannel.c -lws2_32 -lsecur32 -lcrypt32 || exit 1
for v in 1.2 1.3; do
  echo; echo "===== Schannel's client, TLS $v"; f=-tls${v/./_}; port=399${v/./}
  openssl s_server -www -accept 127.0.0.1:$port -cert server.pem -key server.pem -cert_chain chain.pem -status_file $C/online/ok.ocsp $f > s.log 2>&1 < /dev/null &
  P=$!; sleep 3; ./schannel.exe client $port $v; (sleep 1 | openssl s_client -connect 127.0.0.1:$port -status $f 2>&1 | grep -a -m2 "OCSP resp"); kill $P; cat s.log | head -20
done
exit 0
for v in 1.2 1.3; do for r in 0 1; do for m in 0 1; do
  echo; echo "===== Schannel's server, TLS $v, reconnects allowed: $r, asks for a certificate: $m"; f=-tls${v/./_}
  ./schannel.exe server 39902 $v $C/server.p12 $r $m 3 & sleep 2; rm -f sess
  for i in 1 2 3; do in=""; [ -s sess ] && in="-sess_in sess"
    (sleep 1.5) | timeout 10 openssl s_client -connect 127.0.0.1:39902 -cert client.pem -key client.pem $f -sess_out sess $in 2>&1 | grep -aE '^(New|Reused),|Session-ID:|ticket lifetime|rror:' | head -5 | tr '\n' ' '; echo; done
  sleep 1; taskkill //F //IM schannel.exe >/dev/null 2>&1; wait
done; done; done
