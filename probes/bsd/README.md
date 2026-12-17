# OpenBSD and DragonFly: what differs from the other BSDs

Plain C, no ooSockets, run on GitHub's virtual machines on 17/12/2026
(branch `more-systems-run`): OpenBSD 8.0 and DragonFly 6.4.2.

- `listening.c`: what `getsockopt(SO_ACCEPTCONN)`, `accept` and `connect`
  say of a socket that listens and of one that does not, and whether
  `IPV6_V6ONLY` can be 0.
- `again.c`: a connection given up after a quarter of a second, and made
  again from the same local port, to an address that does not answer.

| | OpenBSD 8.0 | DragonFly 6.4.2 |
|---|---|---|
| `IPV6_V6ONLY` set to 0 | EINVAL; reads 1 | no error; reads 1 |
| `SO_ACCEPTCONN` | 2 if it listens, else 0 | ENOPROTOOPT |
| `connect` on a socket that listens | EOPNOTSUPP | EOPNOTSUPP |
| the second connection from the same port | EACCES at once, most times | no answer, as the first |

So:

- No socket takes IPv6 and IPv4. Every server on every address is two
  sockets on one port (`server_listen`, `MCAST_SPLIT`).
- On DragonFly, whether a socket listens is asked with a `connect` that
  cannot be (`handleKind`).
- OpenBSD's packet filter, on as the system comes, still has the state of the
  first attempt and refuses another SYN with the same addresses and ports
  (now and then it lets one through). So `connectStep`'s second round, with a
  local port, mostly ends at once there.

Unix datagrams on DragonFly (ooSockets' tests): the sender's buffer alone
limits them, 419,430 bytes at most (eight tenths of `kern.ipc.maxsockbuf`); a
receiver whose queue is not full takes one bigger than its buffer.
