#!/bin/sh
# Run st on the chains of public test sites: revoked certificates (the CAs'
# own test sites), good ones, and a server that sends no intermediates.
# Each three times: macOS's check was best effort in 2026-10 (v3).
cc -Wall -o st probes/macos-revocation/st.c -framework Security -framework CoreFoundation || exit 1
REVOKED="revoked-rsa-dv.ssl.com revoked-ecc-dv.ssl.com global-root-ca-revoked.chain-demos.digicert.com
 digicert-tls-rsa4096-root-g5-revoked.chain-demos.digicert.com revoked.grc.com revoked.badssl.com
 revoked-isrgrootx1.letsencrypt.org revoked-isrgrootx2.letsencrypt.org"
GOOD="test-dv-rsa.ssl.com valid-isrgrootx1.letsencrypt.org www.apple.com"
INCOMPLETE="incomplete-chain.badssl.com"
for round in 1 2 3; do
  echo "########## round $round"
  for h in $REVOKED $GOOD $INCOMPLETE; do
    echo | openssl s_client -connect "$h:443" -servername "$h" -showcerts 2>/dev/null \
      | sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p' > chain.pem
    if [ -s chain.pem ]; then
      ./st chain.pem "$h"
    else
      echo "$h: no certificates (not reached)"
    fi
  done
done
