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

Windows Server 2022 (10.0.20348) and 2025 (10.0.26100), the same on both;
TLS 1.2 and 1.3 alike. Runs 48778293483 (part 2) and 48779679404 (part 1),
11/12/2026.

**Schannel's client.**

- As ooSockets makes its credentials (`SCH_CRED_MANUAL_CRED_VALIDATION`,
  flags `0x00400018`), it **does not ask** for the status: s_server's
  status callback is never called, and nothing is stapled.
- With **`SCH_CRED_REVOCATION_CHECK_END_CERT`** added (`0x00400118`, still
  manual validation) it asks (`status_request`), and a stapled response is
  on the server's certificate as **`CERT_OCSP_RESPONSE_PROP_ID`** (the
  response's DER, 1314 / 1338 bytes) when ooSockets looks at it, before its
  next flight, in TLS 1.2 and 1.3. Schannel does not refuse a revoked one
  by itself (the handshake ends well); Windows' chain engine uses it from
  the cache only (`CERT_CHAIN_REVOCATION_CHECK_CACHE_ONLY`): good, status 0;
  revoked, `CERT_TRUST_IS_REVOKED`, `CRYPT_E_REVOKED` (80092010). No
  response: `CRYPT_E_NO_REVOCATION_CHECK` (80092012).
- The same without manual validation and with the CA in the machine's Root
  store: the same (asks, the property, the handshake ends well even with a
  revoked response).
- Online, with the certificate's OCSP address answered by a local
  responder, the chain engine asks it and gets "good" (status 0), and later
  checks from the cache find it.

So ooSockets' client can ask with that flag and read the response from the
certificate (`stapledResponse`), and decide itself.

**Schannel's server** (its certificate in memory, its key persisted under
ooSockets' name, as ooSockets makes it): **never staples**, against
`openssl s_client -status`:

- a response set as `CERT_OCSP_RESPONSE_PROP_ID` on its certificate before
  the credentials are made (`CertSetCertificateContextProperty` ok): no
  response sent, to three clients of one server, at once, 3 s and 10 s
  later;
- a certificate with an OCSP address and a responder: with the CA not
  trusted by the machine, Windows does not ask the responder; with it in
  the machine's Root store, it asks (2 requests per server) but still
  staples nothing, to any of the three clients.

**Part 3 (12/12/2026, run 48987473092, WS 2022 and 2025 alike): the
certificate in the machine's `MY` store**, as IIS and HTTP.sys use it
(imported with `certutil -importpfx My`, the CA in the machine's Root store,
the credentials made with the store's certificate context, found by its
thumbprint; `ONLY3=1`): still **never staples**, to three clients of one
server, at once, 3 s and 10 s later, TLS 1.2 and 1.3:

- a response set as `CERT_OCSP_RESPONSE_PROP_ID` on the store's certificate
  (persisted, `ok`): no response sent;
- the certificate with an OCSP address: Windows asks the local responder (3
  requests in TLS 1.2's server, 2 in TLS 1.3's) and staples nothing.

So Schannel's server, as an application can use it, does not staple; only
HTTP.sys does (in the kernel, for its own bindings), which ooSockets cannot
use. A Schannel server given a response, or asked to fetch one, is 48.4
"OCSP stapling needs OpenSSL"; `OOSOCKETS_TLS=openssl` does it.
