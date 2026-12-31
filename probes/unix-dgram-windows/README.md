# Unix datagrams on Windows (R6): what AF_UNIX streams give

`probe.cpp`, run by GitHub on Windows Server 2022 (20348) and 2025 (26100), 64 and 32 bit (31/12/2026, branch
`unix-dgram-windows-probe`, runs 52990390956 and 52990640016; the same answers on the four, only the times differ).
The question: can a `UnixDatagramSocket` listen on a stream socket at its path, as Rony proposed (18/12/2026), and
keep what a datagram socket promises on the other systems?

| Question | Measured |
|---|---|
| Datagrams in AF_UNIX now? | No: `SOCK_DGRAM` 10047, `SOCK_SEQPACKET` 10044 |
| Sent and closed before the accept | Arrives whole, 0 bytes to 16 MiB |
| One non-blocking `send` | All or nothing: never a part, up to 16 MiB; four threads on one connection never mix their pieces |
| The sender's process ends, connection **closed** or shut down for sending | Arrives whole (100 to 4,000,000 bytes), also if the process is killed after `closesocket` |
| The sender's process ends **without** that (also with only `WSACleanup`) | All of it is **lost**, 10054, accepted before or not |
| How many wait | Five times the backlog: `SOMAXCONN` 1,000; `SOMAXCONN_HINT(1000)` 5,000 or more (where the probe stopped) |
| A full queue | `connect` is refused at once with 10055 (`WSAENOBUFS`); eight senders on a queue of 5: 8,000 whole and in order |
| Order of one sender | Kept: 20,000 of 20,000 |
| Cost of a datagram, 100 to 65,000 bytes | A connection each 32 to 79 us; a connection kept 1.6 to 8.7 us (UDP on 127.0.0.1, one thread: 2.4 to 8.0) |
| A kept connection that nobody reads | Takes 131,072 bytes (`SO_SNDBUF`), and one more send of any size |
| Who sent it (`SIO_AF_UNIX_GETPEERPID`) | Right, also when the sender has closed or its process has ended |
| The sender's path | `getpeername` tells it only if the sending socket is bound to it; a path where the sender listens cannot be bound again (10048) |
| Whose listener is at a path | Who connects to it is told its process id (28 to 38 us), but leaves an empty connection there |
| `select` and `WSAPoll` on the listener | Ready when a connection waits, whether or not its datagram has come; `FIONREAD` 0, no error |
| No file; the file of a closed listener | 10061 for both |

What follows from it:

- A connection for each datagram, closed at once by `send`, keeps the promises; a connection kept does not, since
  what was not read is lost if the sender's process ends without closing it.
- The sender's path has to travel in front of the data, and nothing in the system vouches for it.
- An empty or incomplete connection must be thrown away, and must not hold the ones after it.
- `readable`, `available` and `select` cannot ask the listener alone: the connections that wait have to be accepted and looked at.
