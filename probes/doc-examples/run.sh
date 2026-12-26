#!/usr/bin/env bash
# Runs every Rexx example of the chapter against servers on this machine:
#   probes/doc-examples/run.sh <build directory> [example...]
# (rexx on PATH and its lib on LD_LIBRARY_PATH; examples without "exa").
# As root, on Linux: it uses ports 7, 80, 443, 587 and 1080, and adds names to
# /etc/hosts while it runs (put back at the end).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; build="$(cd "$1" && pwd)"; shift
export CHAPTER="$here/../../doc/rexxextensions/en-US/socketscls.xml"
export REXX_PATH="$build" LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}"
work="$(mktemp -d)"; cd "$work"
python3 "$here/make-certs.py"            # needs Python's cryptography
openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1" \
  -keyout selfsigned.pem -out selfsigned.pem 2> /dev/null
openssl x509 -in selfsigned.pem -out server-cert.pem
keytool -genkeypair -alias mysrv -keyalg RSA -dname "CN=localhost" \
  -ext "SAN=dns:localhost,ip:127.0.0.1,ip:::1" -ext EKU=serverAuth \
  -validity 825 -keystore mySrvKeystore.p12 -storepass 123456 2> /dev/null
export SSL_CERT_FILE="$work/ca.pem"      # what "the system trusts"
cp /etc/hosts hosts.bak
python3 "$here/services.py" & a=$!
rexx "$here/partners.rex" > partners.out 2>&1 & b=$!
trap 'kill -9 $a $b 2>/dev/null; cat "$work/hosts.bak" > /etc/hosts; rm -rf "$work"' EXIT
echo "127.0.0.1 www.example.org www.example.com mail.example.org server.example.org server.example.com server smtp.example.com proxy.example echo.example.org" >> /etc/hosts
sleep 2
python3 "$here/runall.py" "$@"
