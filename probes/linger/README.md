# Linger probe: what `close` does with SO_LINGER

`Socket~linger` was to be SO_LINGER (P2 of the analysis of 1/12/2026): the
socket put into blocking mode just before `close`, so that `close` waits,
at most that many seconds, until what was sent has been acknowledged. Built
so, `test_close_waits_for_linger` failed on Windows, Solaris 11.4 and
OpenIndiana (CI and Platforms, run 46908300932 and 46908300903, 2/12/2026):
`close` returned at once. `probe.c` measures it with plain sockets and no
ooSockets, run by `.github/workflows/linger-probe.yml` (run 46910968960,
commit `6d0f60e`).

A client on the loopback writes until the system takes no more (its peer
does not read), so that there is data not acknowledged; SO_LINGER is set to
1 second (or 2) and the socket closed. The time `close` took, and what the
peer reads afterwards:

| System | non-blocking socket | blocking socket | after the time |
|---|---|---|---|
| Ubuntu 24.04 | waits 1.0 s (2.0 s) | waits 1.0 s (2.0 s) | the peer gets everything, then the end |
| FreeBSD 14.3, NetBSD 11.1 | does not wait | waits 1.0 s (2.0 s); `close` fails with EWOULDBLOCK (EAGAIN) | the peer gets everything, then the end |
| macOS 15 | does not wait | **SO_LINGER: 0.011 s (0.021 s)**: its time is in ticks; SO_LINGER_SEC: 1.0 s (2.0 s) | the peer gets everything, then the end |
| Solaris 11.4, OpenIndiana | does not wait | **does not wait** | the peer gets everything, then the end |
| Windows Server 2022 | **`closesocket` fails with WSAEWOULDBLOCK**, and the peer reads no end in the next 3 s | waits 1.05 s (1.69 s with 2) | **the connection is reset: the peer gets nothing of what it had not read yet** (WSAECONNRESET); with 2 seconds, once, the peer got everything |

With `shutdown` before `close`, as ooSockets closes (so that a read waiting
in another activity ends): the same everywhere, except Windows, where
`closesocket` then does not wait at all (and nothing is lost).

With 1000 bytes written, which the peer's system acknowledges at once
though the peer does not read them: Linux 0.04 s, FreeBSD, NetBSD and macOS
0.000 s; **Windows waits the whole second and then resets the connection,
and the peer loses the 1000 bytes**: it does not wait for the
acknowledgement, but for the peer to close.

## What ooSockets does

No SO_LINGER (but for `abort`: on, zero seconds, which resets the
connection on every system measured: `Options.testGroup`). With `linger`
set, `close` tells the peer that nothing more is coming (TLS's
close_notify, `shutdown` for writing) and waits itself, in slices as every
wait, until the peer closes its end too, at most `linger` seconds
(`socket_linger_wait` in `src/oosockets.cpp`). The same on every system; a
HALT interrupts it; when the time is over the socket is closed in the
normal way and the system goes on sending, so nothing is lost; and `close`
says which of the two happened ("READY:", or NOTREADY).
