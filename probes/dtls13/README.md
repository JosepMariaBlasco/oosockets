# DTLS 1.3 server probe: the cookie

A DTLS server must not answer a forged address with more than it got, nor
spend much on it: it first sends a cookie, and goes on when it comes back.
In DTLS 1.2 `DTLSv1_listen` does that without keeping anything. It cannot do
DTLS 1.3 (OpenSSL 4.1.1's manual). What can, measured with OpenSSL 4.1.1
built from source, Linux x86_64, 16/12/2026.

`cookie.c` joins a client and a server by queues of datagrams:

| Way | Result |
|---|---|
| One `SSL` for each client, `SSL_OP_COOKIE_EXCHANGE`, `SSL_do_handshake` | right with every client tried (DTLS 1.2 alone; 1.2 to 1.3 with the default groups; X25519; X25519MLKEM768; a group the server has not). It keeps 96 to 104 KB for a client whose cookie has not come back. |
| `SSL_stateless`, a fresh `SSL` for each ClientHello | the first is answered (HelloRetryRequest); the second one fails (-1): its message number is 1, and a fresh `SSL` waits for 0 |
| One `SSL` for the first, which answers it and is freed; for the second, a fresh `SSL` that is given first the same ClientHello without its cookie, as message 0 (its answer is not sent), then the second itself (`replay.c`) | right with every client tried, also when the first ClientHello itself is given instead, and two seconds later: **nothing is kept** |

The last one is what ooSockets does (Rony proposed to keep nothing: the first
ClientHello inside the cookie, 16/12/2026; it need not be there). It works
because all that OpenSSL needs of the first ClientHello is in the cookie it
signs: its hash, the group and the cipher chosen. The transcript is taken from
the cookie (`tls_parse_ctos_cookie`), not from what that `SSL` saw.

**A usual client's ClientHello takes two datagrams** (OpenSSL 4.1.1's default
groups: 1,200 and 364 bytes, because of the post-quantum key share), so the
bytes of the first are kept until the second comes, right after it: at most
1,024 of them, for 5 seconds, the oldest leaving for a new one. The answer is
one datagram of 193 bytes.

`SSL_new_listener`, OpenSSL's own way for this, keeps an `SSL` for each client
whose cookie is not back (at most 256, for 30 seconds; new ones are ignored
when it is full), and reads the socket itself.

## Under a flood

Rony's probes (16/12/2026): ClientHellos that never send their cookie back,
from 1,000 ports, while a client 200 ms away tries to connect four times, 5 s
each. Before: ooSockets with a table of 256 `SSL`s (main r14115). Two
processors, which the flood and the server share:

| ClientHellos a second | with the table | keeping nothing |
|---|---|---|
| 2,000 | 1 of 4 (the one after the flood) | 4 of 4, 0.81 s each |
| 5,000 | 1 of 4 (the one after the flood) | 4 of 4, 0.81 s each |
| 120,000 | 2 of 4 (the second after the flood) | 3 of 4 |

The largest resident size: 53 MB with the table, 30 MB without. A server
answers about 24,000 first ClientHellos a second (39 microseconds each in
OpenSSL, of which `SSL_new` is 2), with `maxVersion` "1.2" about 112,000.

## Losses

`loss.c` (one `SSL` for both ClientHellos): the HelloRetryRequest lost, either ClientHello twice, the two
datagrams of either in the other order, one of them lost, the server's flight
lost: the handshake ends in every case, with one cookie made and one checked.

`relay.py` and `rel.rex`, ooSockets' client and server through a relay: with
every datagram sent twice, 15 connections of 15 at once; with the first answer
lost, 15 of 15 in 1.00 to 1.01 s; with 15% of the datagrams lost each way, 15
of 15, in 0 to 6 s.

`largest.rex`: in DTLS 1.3 a datagram of 16,384 bytes, the most a record may
carry, ends the connection: OpenSSL 4.1.1's receiver counts the content type,
which goes inside the record, as data (`dtls_process_record`, `rr->length >
rl->max_frag_len`), and sends `record_overflow`. 16,383 bytes arrive. DTLS 1.2
takes 16,384.

`fuzzsrv.rex` and `fuzz.py`: 7,947 datagrams, ClientHellos of OpenSSL 4.1.1
changed at random, from 6,000 ports, to a server built with
`-fsanitize=address,undefined`: no report, none of them accepted, and a true
client was served after them.

`mutrelay.py` and `mut.rex`: 2,352 changed copies of both ClientHellos and of
the rest of the handshake, sent before the true ones, to the same build: no
report, and a client is served afterwards.

To run them: `cert.pem` and `key.pem` (self-signed, for 127.0.0.1) and
`both.pem` (the two together) in the current directory;
`gcc -I<openssl>/include cookie.c -L<openssl>/lib -lssl -lcrypto`;
`OOSOCKETS_OPENSSL=<openssl>/lib` for the Rexx programs.

## OpenSSL, 17/12/2026

- The full record (`full-record.c`): OpenSSL has a fix under review, pull
  request 34268 (7/12/2026), still open; `master` and 4.1 have the fault.
  Raise `DTLS13_MAX_DATA` once a version has it.
- `SSL_stateless` over DTLS 1.3 (`stateless.c`): OpenSSL removed it on purpose
  before 4.1 (pull request 31364, approved 22/7/2026); its manual says TLS 1.3
  only, and `SSL_new_listener` for DTLS 1.3. ooSockets does not use either.
