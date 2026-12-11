#!/usr/bin/env bash
# What Schannel does with OCSP stapling (step 7, revocation; v41,
# 11/12/2026). $1: the directory with oosockets.dll, built with
# OOSOCKETS_REVOCATION_PROBE (branch revocation-probe), which prints
# "probe:" lines. The results are in README.md.
#   1. Schannel's client against openssl s_server: does it ask for the
#      status (s_server's "cert_status: callback called")? Is the stapled
#      response on the certificate (CERT_OCSP_RESPONSE_PROP_ID)? Does
#      Windows' chain engine use it (revocation from the cache only)?
#   2. Schannel's server against openssl s_client -status: does it staple
#      a response set as CERT_OCSP_RESPONSE_PROP_ID on its certificate?
#      Does it fetch and staple one itself from the certificate's OCSP
#      address (a local responder)?
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
lib="$(cd "$1" && pwd)"
export REXX_PATH="$(cygpath -w "$lib")"
export PATH="$lib:$PATH"
openssl version
work="$(mktemp -d)"
bash "$here/make-pki.sh" "$work"
w="$(cygpath -m "$work")"
export OOSOCKETS_PROBE_CA="$w/ca.der"
cmd //c ver | grep -i version
port=46100

responder() {      # a local OCSP responder for the aia certificate
  openssl ocsp -index "$work/index.txt" -port 8888 -rsigner "$work/ca.pem" -rkey "$work/ca.key" \
      -CA "$work/ca.pem" -nmin 5 -text > "$work/responder.log" 2>&1 &
  rpid=$!
  sleep 2
  [ -n "${checked:-}" ] && return
  checked=1      # once: does the responder answer?
  openssl ocsp -url http://127.0.0.1:8888 -issuer "$work/ca.pem" -cert "$work/aia.crt" -CAfile "$work/ca.pem" 2>&1 \
    | grep -E "aia.crt|Response verify" | sed 's/^/  responder check: /'
}

echo "=================== 1. Schannel's client, openssl s_server"
for v in -tls1_2 -tls1_3; do
  for case in good:good none:good revoked:revoked aia:aia; do
    status="${case%%:*}"; cert="${case##*:}"
    port=$((port + 1))
    echo "--- $v, certificate $cert, s_server staples: $status"
    extra=()
    case "$status" in
      good|revoked) extra=(-status_file "$work/$status.ocsp") ;;
      aia) extra=(-status) ; responder ;;
    esac
    sleep 8 | openssl s_server -accept $port -naccept 1 $v -cert "$work/$cert.pem" -key "$work/$cert.pem" \
        "${extra[@]}" -status_verbose > "$work/s_server.log" 2>&1 &
    spid=$!
    sleep 2
    rexx "$(cygpath -w "$here/client.rex")" $port "$w/ca.pem" 2>&1
    wait $spid 2> /dev/null
    if grep -q "cert_status: callback called" "$work/s_server.log"; then
      echo "  s_server: the client asked for the status (status_request)"
      grep -E "cert_status: (ocsp response sent|no status|error|AIA)" "$work/s_server.log" | sed 's/^/  s_server: /' | head -3
    else
      echo "  s_server: the client did not ask for the status"
    fi
    grep -i -E "error|alert|unable|fail" "$work/s_server.log" | head -3 | sed 's/^/  s_server log: /'
    if [ "$status" = aia ]; then kill $rpid 2> /dev/null; wait $rpid 2> /dev/null; fi
  done
done

for root in untrusted machine; do
if [ $root = machine ]; then
  certutil -addstore Root "$(cygpath -w "$work/ca.pem")" > /dev/null && echo "(the CA added to the machine's Root store)"
fi
echo "=================== 2. Schannel's server, openssl s_client -status; the CA: $root"
sclient() {        # $1 port, $2 version: what s_client says of the status
  (sleep 3) | openssl s_client -connect 127.0.0.1:$1 $2 -status -CAfile "$work/ca.pem" > "$work/s_client.log" 2>&1
  grep -E "^OCSP response:|OCSP Response Status|Cert Status|no response sent|no OCSP response" "$work/s_client.log" \
    | sed 's/^ */  s_client: /' | head -3
  grep -E "^Protocol|Protocol version|error|alert" "$work/s_client.log" | head -3 | sed 's/^ */  s_client log: /'
}
for v in -tls1_2 -tls1_3; do
  for case in good:good none:good aia:aia; do
    staple="${case%%:*}"; cert="${case##*:}"
    port=$((port + 1))
    echo "--- $v, certificate $cert, given to staple: $staple"
    if [ "$staple" = good ]; then export OOSOCKETS_PROBE_STAPLE="$w/good.ocsp"; else unset OOSOCKETS_PROBE_STAPLE; fi
    [ "$staple" = aia ] && responder
    rexx "$(cygpath -w "$here/server.rex")" $port "$w/$cert.pem" 2>&1 &
    xpid=$!
    sleep 2
    sclient $port $v
    wait $xpid 2> /dev/null
    if [ "$staple" = aia ]; then
      # a second server and client on the same certificate, a few seconds
      # later: Windows may fetch the response in the background
      sleep 5
      port=$((port + 1))
      echo "--- $v, certificate aia again, 5 seconds later"
      rexx "$(cygpath -w "$here/server.rex")" $port "$w/$cert.pem" 2>&1 &
      xpid=$!
      sleep 2
      sclient $port $v
      wait $xpid 2> /dev/null
      n=$(grep -c 'OCSP Request Data' "$work/responder.log" 2> /dev/null); echo "  responder: ${n:-0} requests logged"
      kill $rpid 2> /dev/null; wait $rpid 2> /dev/null
    fi
  done
done
done
unset OOSOCKETS_PROBE_STAPLE
