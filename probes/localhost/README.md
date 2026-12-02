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

## Measured (2/12/2026, GitHub's runners, ooRexx r13704)

The finding is confirmed, the same on the three systems (ubuntu-24.04,
macos-15, windows-2022):

| | |
|---|---|
| `resolve("localhost")` | `::1`, `127.0.0.1` |
| `ServerSocket~new(0, "localhost")` listens on | `::1` only |
| ooSockets' client to `localhost` or `::1` | connects |
| ooSockets' client to `127.0.0.1` | connection refused |
| `socket.cls`'s client to `127.0.0.1` or `localhost` | `ECONNREFUSED` |

A server on `127.0.0.1` is reached by `socket.cls` and by ooSockets'
client to `localhost` (its second address); one on `::1` only over IPv6.
So a server meant for every local client has to listen on both, which is
Rony's proposal P15.
