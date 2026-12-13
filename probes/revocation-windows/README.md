# Windows' own TLS server and its intermediate certificates

Branch `revocation-windows-probe` only (the library built with
`OOSOCKETS_PROBE_CHAIN`, which prints the chain Windows builds for the
server's certificate on the client's side). A TLSServerSocket with
`tests/certs/rev/good.pem` (leaf, key, intermediate); the client trusts only
`rev/root.pem`. Windows Server 2022, GitHub's runner, 13/12/2026.

Run 49087704694 (first) and 49096018283 (stores):

| | Schannel server sends | client (Schannel) |
|---|---|---|
| 1. nothing in Windows' stores | the leaf only (chain: leaf, CERT_TRUST_IS_PARTIAL_CHAIN 0x10000) | certificate is not trusted |
| 2. the intermediate in CurrentUser\CA (`certutil -user -addstore CA`) | leaf and intermediate | OK (leaf, intermediate, root) |
| 3. removed again (`-delstore`) | the leaf only, at once (no caching) | not trusted |
| 4. in LocalMachine\CA instead | leaf and intermediate | OK |

With `OOSOCKETS_TLS=openssl` the server sends its file's chain in every case.

So Schannel builds the chain it sends from Windows' stores (the user's and
the machine's intermediate stores both count) and never from the store of
the certificate context it is given, which holds the file's chain. Adding
the file's intermediates to CurrentUser\CA, which needs no administrator
and confers no trust (it is where Windows keeps intermediates it fetches),
makes Schannel send them, from the next handshake on.
