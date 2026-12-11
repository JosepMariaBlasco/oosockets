# Revocation probe: what Schannel does with OCSP stapling

For step 7, revocation (the API proposal to Rony of 11/12/2026, v41). Run by
the workflow *Revocation probe* on the branch `revocation-probe`, whose
library is built with `OOSOCKETS_REVOCATION_PROBE` (hooks that print
`probe:` lines; never in `main`).

1. Schannel's client against `openssl s_server`: does it ask for the status
   (`status_request`)? Is a stapled response on the server's certificate
   (`CERT_OCSP_RESPONSE_PROP_ID`)? Does Windows' chain engine use it
   (revocation of the end certificate, from the cache only, and online)?
2. Schannel's server against `openssl s_client -status`: does it staple a
   response set as `CERT_OCSP_RESPONSE_PROP_ID` on its certificate? Does it
   fetch one itself from the certificate's OCSP address (a local responder)?

`make-pki.sh` makes the CA, the certificates (good, revoked, one with an
OCSP address) and the responses.

## Results

(to be filled in from the runs)
