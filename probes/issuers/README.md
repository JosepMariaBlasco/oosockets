# The list of authorities a server names, with Schannel

When a server asks its client for a certificate, TLS lets it name the
authorities it accepts (`certificate_authorities`; TLS 1.2: the
CertificateRequest's list). With OpenSSL, ooSockets' servers name the
certificates their `TLSOptions~trust` has, and a client reads the names with
`acceptedIssuers` (Rony, 7/12/2026). This probe measures what Windows' own
TLS (Schannel) does: `run.sh`, run by the workflow *Issuers probe* on
`windows-2022` (Windows Server 2022), with Git for Windows' `openssl`
(3.5.9) as the other end. `server.rex` is a `TLSServerSocket` that asks,
`client.rex` a `TLSSocket`; the certificates are the tests'.

Measured on 7/12/2026 (runs 47890789129 and 47891832842 of the branch
`issuers-probe`, commit `a451355`, whose library printed what Schannel
answered and could give Schannel's credentials an `hRootStore` with the
trusted certificates: all of them, only those that are authorities
(basicConstraints cA), or none).

## What Schannel's server sends

| `SendTrustedIssuerList` | `hRootStore` | `openssl s_client` sees |
|---|---|---|
| 0 (the default since Windows 8) | any | no names, TLS 1.2 and 1.3 |
| 1 | none | the machine's roots: 149 names (TLS 1.2), 148 (TLS 1.3) |
| 1 | the trusted certificates | their names first, **then the machine's roots** (149 to 150 names) |

So the list is never the server's own short list: where Windows sends one,
it has the machine's roots.

## An `hRootStore` breaks TLS 1.3 for some trusted certificates

With `SendTrustedIssuerList` 1 and the trusted certificates in `hRootStore`:

| Trusted | TLS 1.2 | TLS 1.3 |
|---|---|---|
| `clientca.pem` (an authority: cA, keyCertSign) | works | works |
| `clientca.pem` and `otherclient.pem`, or and `client.pem` | works | works |
| `client.pem` alone (a client's own certificate, cA false) | works | **every handshake fails**: the server's `AcceptSecurityContext` returns SEC_E_INVALID_PARAMETER |
| `otherclient.pem` alone (self-signed, cA true, no keyCertSign) | works | **every handshake fails**: Schannel's client says SEC_E_INTERNAL_ERROR ("the Local Security Authority cannot be contacted"), `openssl s_client`'s server side "the message received was unexpected or badly formatted" |

Leaving out the certificates that are not authorities does not help with
the last row. Without an `hRootStore` all of these work, with the value 0
and with 1.

Hence ooSockets gives Schannel no `hRootStore`: a server that trusts its
clients' own certificates (what a server does instead of pinning) must not
stop working because of a machine-wide setting.

## What Schannel's client reads

`QueryContextAttributes(SECPKG_ATTR_ISSUER_LIST_EX)`, asked after every
`InitializeSecurityContext` (SEC_I_CONTINUE_NEEDED, SEC_I_INCOMPLETE_CREDENTIALS,
SEC_E_OK), against `openssl s_server -verify 1 -CAfile clientca.pem`:

| Protocol | The client's certificate | Issuers |
|---|---|---|
| TLS 1.2 | `client.pem`, or none | 1: `CN=ooSockets test client CA` (from the second call on) |
| TLS 1.3 | `client.pem`, or none | 0, at every call |

(OpenSSL's client reads the name with both: `SSL_get_client_CA_list`.) A
Schannel client presents its certificate whatever the list says: with the
value 1 and no `hRootStore`, a server that names only the machine's roots
gets the client's certificate, issued by none of them.

## As built

- OpenSSL (Linux, macOS, the BSDs, Solaris; Windows with
  `OOSOCKETS_TLS=openssl`; DTLS everywhere): the server names what it
  trusts, the client reads the names.
- Schannel: the server names what Windows does on its own (nothing, or the
  machine's roots); `acceptedIssuers` has a TLS 1.2 server's names, and is
  empty with TLS 1.3.
