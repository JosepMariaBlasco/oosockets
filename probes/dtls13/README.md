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
| `SSL_stateless` for the first; the second one given twice to a fresh `SSL`, first made to look like a first one | as tried here, the handshake does not end; not pursued, since it could not serve a usual client anyway (below) |

**A usual client's ClientHello takes two datagrams** (OpenSSL 4.1.1's default
groups: 1,200 and 364 bytes, because of the post-quantum key share), so a
server that keeps nothing before the cookie cannot read it. The answer is one
datagram of 193 bytes.

`SSL_new_listener`, OpenSSL's own way for this, keeps an `SSL` for each such
client too (at most 256, for 30 seconds; new ones are ignored when it is
full). It reads the socket itself, which does not fit a server on several
sockets that answers from the address each datagram was sent to. ooSockets
does the first way, with a table of its own: at most 256, for 10 seconds, and
the oldest leaves when it is full.

`loss.c`: the HelloRetryRequest lost, either ClientHello twice, the two
datagrams of either in the other order, one of them lost, the server's flight
lost: the handshake ends in every case, with one cookie made and one checked.

A ClientHello that comes again before OpenSSL's own timer (1 s) has expired
gets no answer from the SSL that answered the first one. A client whose
HelloRetryRequest was lost sends it again after 1 s, perhaps a little before
that timer: it would wait for its next try, 3 s in all. So ooSockets begins
anew with it (`test_a_client_hello_sent_again_is_answered_again`). Measured
through a relay: with the first answer lost, 15 connections of 15 in 1.00 to
1.01 s; with every datagram sent twice, 15 of 15 at once; with 15% of the
datagrams lost each way, 15 of 15, in 0 to 10 s.

`largest.rex`: in DTLS 1.3 a datagram of 16,384 bytes, the most a record may
carry, ends the connection: OpenSSL 4.1.1's receiver counts the content type,
which goes inside the record, as data (`dtls_process_record`, `rr->length >
rl->max_frag_len`), and sends `record_overflow`. 16,383 bytes arrive. DTLS 1.2
takes 16,384.

`fuzzsrv.rex` and `fuzz.py`: 7,947 datagrams, ClientHellos of OpenSSL 4.1.1
changed at random, from 6,000 ports, to a server built with
`-fsanitize=address,undefined`: no report, none of them accepted, and a true
client was served after them.

To run them: `cert.pem` and `key.pem` (self-signed, for 127.0.0.1) and
`both.pem` (the two together) in the current directory;
`gcc -I<openssl>/include cookie.c -L<openssl>/lib -lssl -lcrypto`;
`OOSOCKETS_OPENSSL=<openssl>/lib` for the Rexx programs.
