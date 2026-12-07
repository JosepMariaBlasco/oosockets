#!/usr/bin/env bash
# Measures, on Windows, the list of authorities a server names when it asks
# its client for a certificate (Rony, 7/12/2026): what Schannel's server
# sends (seen by openssl s_client), what Schannel's client reads (from
# openssl s_server), and the two together; with the registry's
# SendTrustedIssuerList 0 and 1. $1: the directory with oosockets.dll.
# The results are in README.md.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
lib="$(cd "$1" && pwd)"
certs="$(cygpath -m "$here/../../tests/certs")"
export REXX_PATH="$(cygpath -w "$lib")"
export PATH="$lib:$PATH"
openssl version
port=45700
key='HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL'
sets=("clientca.pem" "client.pem" "otherclient.pem" "clientca.pem otherclient.pem" "clientca.pem client.pem")
for send in 0 1; do
  reg add "$key" //v SendTrustedIssuerList //t REG_DWORD //d $send //f > /dev/null
  echo "=================== SendTrustedIssuerList=$send"
  echo "--- Schannel's server, seen by openssl s_client (which presents client.pem)"
  for trusted in "${sets[@]}"; do
    for v in -tls1_2 -tls1_3; do
      port=$((port + 1))
      echo "trust: $trusted, $v"
      rexx "$(cygpath -w "$here/server.rex")" $port require "$certs" $trusted 2>&1 &
      sleep 2
      (sleep 2) | openssl s_client -connect 127.0.0.1:$port $v -cert "$certs/client.pem" -key "$certs/client.pem" \
          -pass pass:test -CAfile "$certs/ca.pem" 2>&1 \
        | awk '/Acceptable client certificate CA names/ {n = 0; on = 1; next}
               /^---/ && on {print "  s_client: " n " names, the first: " first; on = 0}
               on {n++; if (n == 1) first = $0}
               /No client certificate CA names sent/ {print "  s_client: no names sent"}'
      wait
    done
  done
  echo "--- Schannel's client, with openssl s_server (-CAfile clientca.pem: it names that one)"
  for v in -tls1_2 -tls1_3; do
    for file in client.pem ""; do
      port=$((port + 1))
      echo "$v, the client's certificate: ${file:-none}"
      openssl s_server -accept $port $v -verify 1 -CAfile "$certs/clientca.pem" -cert "$certs/server.pem" \
          -key "$certs/server.pem" -pass pass:test -quiet > /dev/null 2>&1 &
      pid=$!
      sleep 2
      rexx "$(cygpath -w "$here/client.rex")" $port "$certs" $file 2>&1
      kill $pid 2> /dev/null; wait 2> /dev/null
    done
  done
  echo "--- Schannel's server and Schannel's client"
  for trusted in "${sets[@]}"; do
    for file in client.pem otherclient.pem ""; do
      port=$((port + 1))
      echo "trust: $trusted, request, the client's certificate: ${file:-none}"
      rexx "$(cygpath -w "$here/server.rex")" $port request "$certs" $trusted 2>&1 &
      sleep 2
      rexx "$(cygpath -w "$here/client.rex")" $port "$certs" $file 2>&1
      wait
    done
  done
done
reg add "$key" //v SendTrustedIssuerList //t REG_DWORD //d 0 //f > /dev/null
