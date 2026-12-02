# A server on "localhost": what it listens on

Rony's finding F5 (1/12/2026, by reading): with a host name as its address,
`ServerSocket~new(port, name)` listens on the first address of the name that
binds; `"localhost"` is often `::1` first, and then a client that only
speaks IPv4 (RxSock, `socket.cls`, `rxftp.cls`, `curl -4`) is refused.

`probe.rex` asks each system: what `localhost` resolves to, what the server
listens on for `localhost`, `127.0.0.1` and `::1`, and which clients reach
it (ooSockets' to `127.0.0.1`, `::1` and `localhost`; `socket.cls`'s to
`127.0.0.1` and `localhost`). The workflow *Localhost probe* runs it on
Linux, macOS and Windows.

Results: see the end of this file once measured.
