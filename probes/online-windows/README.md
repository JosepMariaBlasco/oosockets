# Online Windows probe

Rony's (i) of 13/12/2026 (his answer on revocation step 3): "never" must
hold everywhere: whether a connection is accepted must not depend on what
the process did before. On Windows, a client with
`TLSOptions~fetchIntermediates = .false` was seen (CI, 13/12/2026) to use
an intermediate Windows had fetched earlier in the process. He asked for a
chain engine of the verification's own (`CertCreateCertificateChainEngine`)
and a measurement. He also asked two questions about Windows' own TLS
server, which asks its certificate's OCSP responders and fetches its
intermediates by itself:

* can that be turned off per credentials, so that a Windows server goes
  online only when the program says so?
* does Schannel staple a response set as `CERT_OCSP_RESPONSE_PROP_ID`? (No:
  measured on 11 and 12/12/2026, `probes/revocation/README.md` on the
  branch `revocation-probe`, parts 2 and 3. Not measured again here.)

Run by the workflow *Online Windows probe* on the branch
`online-engine-probe`, whose library is built with
`OOSOCKETS_ONLINE_PROBE` (hooks that print `probe:` lines, and
`PROBE_ENGINE=old` for the system's engine as before; never in `main`).
`run.sh` runs `probe.rex` once per case, each in a process of its own;
the certificates are `tests/certs/online/`'s.

1. A Schannel client that trusts root.pem explicitly connects to an OpenSSL
   server that sends its certificate alone, fetching (`y`) or not (`n`):
   with the system's engine (old) and with one of its own (new).
2. Windows' own server, with ok.pem (OCSP /ocsp/ok) and aiaoff.pem (its
   issuer at /unfetched.cer, which the client trusts itself), credentials'
   flags added (hexadecimal): 0, `SCH_CRED_CACHE_ONLY_URL_RETRIEVAL_ON_CREATE`
   (20000), `SCH_CRED_CACHE_ONLY_URL_RETRIEVAL` (8000), both, and
   `SCH_CRED_REVOCATION_CHECK_CACHE_ONLY` (4000); with the root not in the
   machine's store, then in it.
3. A client of the system's trust (root.pem in LocalMachine\Root).

## Results

Round 1: run 49259808633 (14/12/2026). Round 2: below.
