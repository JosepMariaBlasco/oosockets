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

part1() {
echo "=================== 1. Schannel's client, openssl s_server; $mode"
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
    openssl s_server -www -accept $port -naccept 1 $v -cert "$work/$cert.pem" -key "$work/$cert.pem" \
        "${extra[@]}" -status_verbose < /dev/null > "$work/s_server.log" 2>&1 &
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
    grep -v -E "^ |^-----|^[A-Za-z0-9+/=]{40,}$" "$work/s_server.log" | head -8 | sed 's/^/  s_server log: /'
    if [ "$status" = aia ]; then kill $rpid 2> /dev/null; wait $rpid 2> /dev/null; fi
  done
done

}

# The client's credentials as ooSockets makes them (SCH_CRED_MANUAL_CRED_VALIDATION, 0x8), then
# with SCH_CRED_REVOCATION_CHECK_END_CERT (0x100), then that without 0x8 (Schannel validates:
# the CA in the machine's Root store).
if [ "${ONLY3:-}" != 1 ]; then
mode="as built"; part1
export OOSOCKETS_PROBE_CLIENT_SET=100
mode="+ REVOCATION_CHECK_END_CERT"; part1
certutil -addstore Root "$(cygpath -w "$work/ca.pem")" > /dev/null && echo "(the CA added to the machine's Root store)"
export OOSOCKETS_PROBE_CLIENT_CLEAR=8
mode="+ REVOCATION_CHECK_END_CERT - MANUAL_CRED_VALIDATION, the CA in the machine's Root store"; part1
unset OOSOCKETS_PROBE_CLIENT_SET OOSOCKETS_PROBE_CLIENT_CLEAR
fi
part3() {
# 3. Schannel's server with its certificate in the machine's MY store (as IIS
# and HTTP.sys use it), the CA in the machine's Root store: does it staple a
# response set on the store's certificate, or one Windows fetched itself?
certutil -addstore Root "$(cygpath -w "$work/ca.pem")" > /dev/null && echo "(the CA added to the machine's Root store)"
for case in good:good aia:aia; do
  staple="${case%%:*}"; cert="${case##*:}"
  openssl pkcs12 -export -in "$work/$cert.crt" -inkey "$work/$cert.key" -out "$work/$cert.p12" -passout pass:probe
  certutil -f -p probe -importpfx My "$(cygpath -w "$work/$cert.p12")" > /dev/null && echo "($cert imported into LocalMachine\\My)"
  export OOSOCKETS_PROBE_MYSTORE=$(openssl x509 -in "$work/$cert.crt" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)
  for v in -tls1_2 -tls1_3; do
    port=$((port + 1))
    echo "=================== 3. MY store, $v, certificate $cert, staple: $staple; one server, three clients"
    if [ "$staple" = good ]; then export OOSOCKETS_PROBE_STAPLE="$w/good.ocsp"; else unset OOSOCKETS_PROBE_STAPLE; fi
    [ "$staple" = aia ] && responder
    rexx "$(cygpath -w "$here/server.rex")" $port "$w/$cert.pem" 3 2>&1 &
    xpid=$!
    sleep 2
    echo "  client 1, at once"; sclient $port $v
    sleep 3
    echo "  client 2, 3 s later"; sclient $port $v
    sleep 10
    echo "  client 3, 10 s later"; sclient $port $v
    wait $xpid 2> /dev/null
    if [ "$staple" = aia ]; then
      n=$(grep -c 'OCSP Request Data' "$work/responder.log" 2> /dev/null); echo "  responder: ${n:-0} requests logged"
      kill $rpid 2> /dev/null; wait $rpid 2> /dev/null
    fi
  done
done
unset OOSOCKETS_PROBE_MYSTORE OOSOCKETS_PROBE_STAPLE
}
sclient() {        # $1 port, $2 version: what s_client says of the status
  (sleep 3) | openssl s_client -connect 127.0.0.1:$1 $2 -status -CAfile "$work/ca.pem" > "$work/s_client.log" 2>&1
  grep -E "^OCSP response:|OCSP Response Status|Cert Status|no response sent|no OCSP response" "$work/s_client.log" \
    | sed 's/^ */  s_client: /' | head -3
  grep -E "^Protocol|Protocol version|error|alert" "$work/s_client.log" | head -3 | sed 's/^ */  s_client log: /'
}
if [ "${ONLY3:-}" = 1 ]; then part3; exit 0; fi
[ "${PART2:-}" = 1 ] || exit 0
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
    echo "--- $v, certificate $cert, given to staple: $staple; one server, three clients"
    if [ "$staple" = good ]; then export OOSOCKETS_PROBE_STAPLE="$w/good.ocsp"; else unset OOSOCKETS_PROBE_STAPLE; fi
    [ "$staple" = aia ] && responder
    rexx "$(cygpath -w "$here/server.rex")" $port "$w/$cert.pem" 3 2>&1 &
    xpid=$!
    sleep 2
    echo "  client 1, at once"; sclient $port $v
    sleep 3
    echo "  client 2, 3 s later"; sclient $port $v
    sleep 10
    echo "  client 3, 10 s later"; sclient $port $v
    wait $xpid 2> /dev/null
    if [ "$staple" = aia ]; then
      n=$(grep -c 'OCSP Request Data' "$work/responder.log" 2> /dev/null); echo "  responder: ${n:-0} requests logged"
      kill $rpid 2> /dev/null; wait $rpid 2> /dev/null
    fi
  done
done
done
unset OOSOCKETS_PROBE_STAPLE
