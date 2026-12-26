#!/usr/bin/env bash
# What Schannel does with resumed sessions, as a client and as a server; the
# other end is openssl, which says on its own whether a session was reused.
cd "$(dirname "$0")"; C=../../tests/certs; openssl version
gcc -o schannel.exe schannel.c -lws2_32 -lsecur32 -lcrypt32 || exit 1
# Rony, 26/12/2026: the server's half, and its client sends its chain (client.pem and the intermediate, chain.pem).
for v in 1.2 1.3; do for r in 1 0; do
  echo; echo "===== Schannel's server, TLS $v, reconnects allowed: $r, asks for a certificate"; f=-tls${v/./_}
  ./schannel.exe server 39902 $v $C/server.p12 $r 1 3 & sleep 2; rm -f sess
  for i in 1 2 3; do in=""; [ -s sess ] && in="-sess_in sess"
    (sleep 1.5) | timeout 10 openssl s_client -connect 127.0.0.1:39902 -cert client.pem -key client.pem -cert_chain chain.pem $f -sess_out sess $in 2>&1 | grep -aE '^(New|Reused),|rror:' | head -3 | tr '\n' ' '; echo; done
  sleep 1; taskkill //F //IM schannel.exe >/dev/null 2>&1; wait
done; done
