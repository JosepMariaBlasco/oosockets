#!/usr/bin/env bash
# make-pki.sh dir: a CA of its own and three server certificates for
# 127.0.0.1 and localhost (good, revoked, aia: the last with an OCSP
# address, http://127.0.0.1:8888), PEM with the key; index.txt; OCSP
# responses good.ocsp and revoked.ocsp (DER, signed by the CA); ca.der.
set -euo pipefail
export MSYS2_ARG_CONV_EXCL="*"     # Git Bash: "/CN=..." is not a path
mkdir -p "$1"; cd "$1"
cat > ca.cnf <<'C'
[req]
distinguished_name=dn
[dn]
[ca_ext]
basicConstraints=critical,CA:true
keyUsage=critical,keyCertSign,cRLSign
[srv_ext]
basicConstraints=CA:false
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:localhost,IP:127.0.0.1
[aia_ext]
basicConstraints=CA:false
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:localhost,IP:127.0.0.1
authorityInfoAccess=OCSP;URI:http://127.0.0.1:8888
C
q() { "$@" > /dev/null 2>&1 || { echo "failed: $*"; "$@"; }; }
q openssl req -x509 -new -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 30 \
    -subj "/CN=Revocation Probe CA" -config ca.cnf -extensions ca_ext
openssl x509 -in ca.pem -outform der -out ca.der
now=$(date -u +%y%m%d%H%M%SZ); end=$(date -u -d "+20 days" +%y%m%d%H%M%SZ)
: > index.txt
for n in good revoked aia; do
  ext=srv_ext; [ $n = aia ] && ext=aia_ext
  q openssl req -new -newkey rsa:2048 -nodes -keyout $n.key -out $n.csr -subj "/CN=localhost $n" -config ca.cnf
  q openssl x509 -req -in $n.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out $n.crt -days 20 \
      -extfile ca.cnf -extensions $ext
  cat $n.crt $n.key > $n.pem
  serial=$(openssl x509 -in $n.crt -noout -serial | cut -d= -f2)
  if [ $n = revoked ]; then
    printf 'R\t%s\t%s,keyCompromise\t%s\tunknown\t/CN=localhost %s\n' "$end" "$now" "$serial" "$n" >> index.txt
  else
    printf 'V\t%s\t\t%s\tunknown\t/CN=localhost %s\n' "$end" "$serial" "$n" >> index.txt
  fi
done
for n in good revoked; do
  openssl ocsp -index index.txt -rsigner ca.pem -rkey ca.key -CA ca.pem -issuer ca.pem -cert $n.crt \
      -respout $n.ocsp -ndays 7 -resp_text 2>/dev/null | grep -E "Cert Status" | sed "s/^ */  $n.ocsp: /"
done
