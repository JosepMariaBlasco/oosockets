#!/usr/bin/env bash
# What Schannel does with resumed sessions, as a client and as a server; the
# other end is openssl, which says on its own whether a session was reused.
cd "$(dirname "$0")"; C=../../tests/certs; openssl version
gcc -o schannel.exe schannel.c -lws2_32 -lsecur32 -lcrypt32 || exit 1
for v in 1.2 1.3; do
  echo; echo "===== Schannel's client, TLS $v"; f=-tls${v/./_}
  (sleep 60) | openssl s_server -accept 127.0.0.1:39901 -cert server.pem -key server.pem -cert_chain server.pem -status_file $C/online/ok.ocsp $f > s.log 2>&1 &
  sleep 3; ./schannel.exe client 39901 $v; sleep 1; echo "openssl's view, connection by connection:"; grep -aE '^(Reused|SSL handshake|---$|CIPHER|ERROR|hello)|Reused' s.log | tr '\n' ' '; echo; echo "reused: $(grep -ac 'Reused session' s.log)"; wait
done
for v in 1.2 1.3; do for r in 0 1; do for m in 0 1; do
  echo; echo "===== Schannel's server, TLS $v, reconnects allowed: $r, asks for a certificate: $m"; f=-tls${v/./_}
  ./schannel.exe server 39902 $v $C/server.p12 $r $m 3 & sleep 2; rm -f sess
  for i in 1 2 3; do in=""; [ -s sess ] && in="-sess_in sess"
    (sleep 1.5) | timeout 10 openssl s_client -connect 127.0.0.1:39902 -cert client.pem -key client.pem $f -sess_out sess $in 2>&1 | grep -aE '^(New|Reused),|Session-ID:|ticket lifetime|rror:' | head -5 | tr '\n' ' '; echo; done
  sleep 1; taskkill //F //IM schannel.exe >/dev/null 2>&1; wait
done; done; done
