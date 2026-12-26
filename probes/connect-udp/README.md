# UDP over HTTP (RFC 9298): which proxies offer it

26/12/2026, for Rony's question of 25/12/2026. `client.py` opens a tunnel, over
HTTP/1.1 (`Upgrade: connect-udp`) or HTTP/2 (extended CONNECT), to an echo of its
own, and sends datagrams of 1, 1,200, 1,472, 9,000 and 65,000 bytes. All on 127.0.0.1,
Ubuntu 24.04. HTTP/3 was not tried.

## Tried

| Proxy | HTTP/1.1 | HTTP/2 | Datagrams that came back whole |
|---|---|---|---|
| Envoy 1.40.2 | **not as the RFC says**: answers 200, not 101, and what comes back is in chunks (`8\r\n` capsule `\r\n`) | yes | up to 65,000 (HTTP/2) |
| h2o, master `52a3476` | yes | yes, with TLS and without | up to 1,472; from the target it reads 1,500 bytes at most, and gives **the first 1,500 bytes of a larger one, without a word** |
| sing-box 1.15.0-beta.6 | yes | yes (*) | up to 9,000; of 65,000, nothing |
| sing-box 1.14.11, the stable release | no: closes | no | |
| masque-server (Zenith) `16f94dd` | no: HTTP/2 or HTTP/3 only | yes | up to 65,000 |
| Squid 6.14 | no: 400 | | |
| tinyproxy 1.11.1 | no: 400 | | |
| Privoxy 3.0.34 | no: 400 | | |
| HAProxy 2.8, nginx 1.24, Apache 2.4.58 (`ProxyRequests On`) | no: 404 | | |

(*) As built here, with `go install`, it refused HTTP/2's; with `GODEBUG=http2xconnect=1`, yes. Its own builds
have other tags: not tried.

Envoy has it only if it is enabled (`upgrade_configs`), and its documentation calls it alpha. h2o has it in no release or tag
(the newest tag looked at, v2.3.0-beta2, has not); sing-box, in no stable one.

masque-server denies private and loopback targets by default (`deny_targets`); the test took 127.0.0.0/8 out. It wants a user
and a password, or a client's certificate.

## Read only (the newest source, 26/12/2026: the text `connect-udp` or `connect_udp` is not in it)

HAProxy `322d497`, nginx `a6e4d98`, Squid `c5df71a`, Apache httpd `4268463`, Traffic Server `cb2fd21`, Caddy `5d7ae8c` (and
its forwardproxy `0aab84d`), Traefik `b66bd2d`, tinyproxy `92ce265`, 3proxy `4b9a18f`, Varnish `0038dd1`, nghttp2 (nghttpx) `ae43697`,
mitmproxy `484d8a5`, OpenResty `8520d7d`, Pingora `cdf55a0`.

Libraries that have it: quiche (Google's; Cloudflare's tokio-quiche), masque-go, proxygen. Not tried.
Not looked at: commercial proxies.
