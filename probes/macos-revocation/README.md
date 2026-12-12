# Can macOS's own revocation check be switched off?

Rony's point of 11/12/2026 (revocation): macOS may refuse a revoked
certificate on its own where it decides trust (the system's certificates,
nothing trusted explicitly), so macOS can refuse what Linux and Windows
accept. Can that check be switched off without losing macOS's fetching of
missing intermediates (AIA)?

`st.c` evaluates the chain a server sends (`openssl s_client -showcerts`)
with SecTrust as ooSockets does (`SecPolicyCreateSSL(true, host)`,
`SecTrustEvaluateWithError`), in four modes:

- `asis`: as ooSockets does;
- `norevnet`: plus `SecPolicyCreateRevocation(kSecRevocationNetworkAccessDisabled)`;
- `nofetch`: `SecTrustSetNetworkFetchAllowed(false)`;
- `ask`: plus `SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod)`;

and the server's own certificate alone (`leafonly*`). The sites: the CAs'
revoked test sites (SSL.com, DigiCert), revoked.badssl.com, revoked.grc.com
(expired now), good ones, and incomplete-chain.badssl.com (no
intermediates sent). Three rounds in each job, in this order. Run
48987365201 (12/12/2026), macOS 15 ARM and Intel, the same on both
(macos-14 did not start; Let's Encrypt's test sites were not reached).

| Site | asis | norevnet | nofetch | ask |
|---|---|---|---|---|
| DigiCert's two revoked sites, revoked.badssl.com | revoked | revoked | revoked | revoked |
| revoked-rsa-dv / revoked-ecc-dv.ssl.com, round 1 | accepted | accepted | accepted | revoked |
| the same, rounds 2 and 3 | revoked | revoked | revoked | revoked |
| test-dv-rsa.ssl.com, www.apple.com | accepted | accepted | accepted | accepted |
| incomplete-chain.badssl.com | accepted (4) | **not trusted** (1) | **not trusted** (1) | accepted (4) |

-67820 "certificate is revoked"; -25318 "not trusted", the chain not built.

What it shows:

1. **macOS refuses some revoked certificates with no network at all**
   (DigiCert's, badssl's): Apple's own revocation data, which the machine
   keeps, applies in every mode. No public flag turns it off.
2. **What macOS learned once, it applies to every program afterwards**: the
   SSL.com certificates were accepted until a program asked for revocation
   (`ask`, round 1); from then on, every mode refused them, also with the
   network switched off. The order of the rounds is what showed it.
3. **The two flags that keep macOS off the network for revocation also stop
   it fetching missing intermediates**: with `norevnet` or `nofetch`, a
   server that sends no intermediates is not trusted.

So macOS's own check cannot be switched off, and limiting it costs the
intermediates. Where macOS decides trust, a certificate it knows to be
revoked is refused on macOS whatever the program asks for. Where the program
trusts certificates explicitly, OpenSSL decides and macOS is not asked.
