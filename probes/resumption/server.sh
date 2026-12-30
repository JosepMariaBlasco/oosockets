#!/usr/bin/env bash
# What ooSockets' server does with sessions that openssl's own client offers:
# the same name, another, none; after clearSessions; without the extended
# master secret. (Windows' own TLS 1.3 resumes for no name too: the same
# certificate, as RFC 8446 allows; "WRONG" there is expected.) PORT; oosockets.cls and its library found by rexx.
cd "$(dirname "$0")"; port=${1:-40111}
printf 'openssl_conf = a\n[a]\nssl_conf = b\n[b]\nsystem_default = c\n[c]\nOptions = -ExtendedMasterSecret\n' > noems.cnf
rexx server.rex $port & sleep 3
c() { # what is expected, the line sent, and openssl's options
  want=$1; line=$2; shift 2
  got=$( (echo $line; sleep 1.5) | timeout 10 openssl s_client -connect 127.0.0.1:$port "$@" 2>&1 | grep -aoE "server: .*" | tr -d '\r')
  [ "${got#server: resumed $want}" != "$got" ] && echo "ok:   $want, $got" || echo "WRONG: expected $want, got '$got' ($*)"
}
for v in 1_2 1_3; do echo "== TLS $v"
  c 0 hi -tls$v -servername localhost -sess_out s; c 1 hi -tls$v -servername localhost -sess_in s
  c 0 hi -tls$v -servername localhost -sess_out s; c 0 hi -tls$v -servername other.example -sess_in s
  c 0 hi -tls$v -servername localhost -sess_out s; c 0 hi -tls$v -noservername -sess_in s   # the same certificate
  c 0 hi -tls$v -servername localhost -sess_out s; c 0 clear -tls$v -servername localhost
  sleep 1; c 0 hi -tls$v -servername localhost -sess_in s
  c 0 hi -tls$v -servername localhost -sess_out s; c 1 hi -tls$v -servername localhost -sess_in s
done
echo "== TLS 1.2 without the extended master secret"; export OPENSSL_CONF=noems.cnf
c 0 hi -tls1_2 -servername localhost -sess_out s; c 0 hi -tls1_2 -servername localhost -sess_in s
unset OPENSSL_CONF; c 0 stop -tls1_2; wait; rm -f s noems.cnf
