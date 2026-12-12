# What limits a Unix-domain datagram

P16 (e), Rony's answer of 11/12/2026: (1) does the sender's `SO_SNDBUF`
(`sendBufferSize`) raise the size of a datagram of AF_UNIX, without root?
(2) what does a datagram bigger than the **receiver's** buffer do?
`UnixDatagramSocket~send` waits while the system says ENOBUFS, taking it for
a full queue, so a datagram that can never fit would wait for ever.

`probe.c` measures it with plain sockets, a socketpair and two sockets bound
to paths, non-blocking and blocking (`SO_SNDTIMEO` 2 s). The workflow
`unix-dgram-size-probe.yml` runs it on GitHub's Linux and macOS, and in VMs
of FreeBSD, NetBSD, OpenBSD, Solaris and OpenIndiana, there as root and
again as `nobody`. Runs of 12/12/2026: 48983968699 (the sizes) and
48985125890 (the largest datagram, full queues); their output is in `runs/`.
OpenIndiana's VM hung in the second run; Solaris 11.4 stands for it, and the
first run's output, identical to Solaris's, is `runs/openindiana-first-run`.

## Results

Root and `nobody` gave the same numbers on every system: no limit below
needs root, except the sysctls named.

| System | Default limit | Raised by | Largest measured | Bigger than the receiver's buffer | Full queue |
|---|---|---|---|---|---|
| Linux (Ubuntu 24.04) | 212,960 (SO_SNDBUF 212,992) | sender's SO_SNDBUF | 4,263,616 (`net.core.wmem_max`) | **delivered** | EAGAIN; a blocking send waits |
| macOS 15 (ARM, Intel) | 2,048 (`maxdgram`) | sender's SO_SNDBUF **and** receiver's SO_RCVBUF | 6,291,440 / 8,388,592 (`kern.ipc.maxsockbuf`) | **ENOBUFS at once**, also blocking | ENOBUFS at once, also blocking |
| FreeBSD 14.3 | 8,192 (`net.local.dgram.maxdgram`) | nothing a process can do: EMSGSIZE with any SO_SNDBUF/SO_RCVBUF | 8,192 | EMSGSIZE (the limit comes first) | ENOBUFS at once, also blocking |
| NetBSD 11.1 | 2,560 (SO_SNDBUF) | sender's SO_SNDBUF **and** receiver's SO_RCVBUF | 208,642 (`kern.sbmax` 262,144) | **ENOBUFS at once**, also blocking | ENOBUFS at once, also blocking |
| OpenBSD | 8,192 (SO_SNDBUF) | sender's SO_SNDBUF **and** receiver's SO_RCVBUF | 2,019,640 | **ENOBUFS at once**, also blocking | ENOBUFS at once, also blocking |
| Solaris 11.4, OpenIndiana | 65,536 | nothing: EMSGSIZE with any buffer | 65,536 | **delivered** (receiver's SO_RCVBUF 5,120) | EAGAIN; a blocking send waits |

(Bound to paths, the largest with the buffers raised is a little smaller
than for a pair: 90 bytes on macOS and OpenBSD, 104 on NetBSD, the sender's
address carried with each datagram. With the default buffers they are the
same.)

## What it means

1. **(1) `sendBufferSize` raises the limit on Linux, macOS, NetBSD and
   OpenBSD, without root.** On macOS, NetBSD and OpenBSD the receiver's
   `receiveBufferSize` must also hold the datagram. FreeBSD (8,192) and
   Solaris (65,536) have a fixed limit that no buffer changes; FreeBSD's is
   the sysctl `net.local.dgram.maxdgram` (root). So the size every system
   takes, whatever the program does, is **8,192 bytes** (FreeBSD's).
2. **(2) On macOS, NetBSD and OpenBSD, "bigger than the receiver's buffer"
   and "the receiver's queue is full" are the same ENOBUFS**, at once, also
   for a blocking send: a sender cannot tell them apart, with one call or by
   waiting. On FreeBSD a full queue is ENOBUFS too, but a datagram too big is
   always EMSGSIZE (its limit is below any buffer). Linux and Solaris deliver
   a datagram bigger than the receiver's buffer, and say EAGAIN (a blocking
   send waits) for a full queue.
3. A partly full queue (half of the receiver's buffer used, then three
   quarters of it sent): ENOBUFS on macOS, NetBSD and OpenBSD, which goes
   away once the receiver has read; Linux EAGAIN on a path, delivered on a
   pair; Solaris delivered. So a send that waits on ENOBUFS does what it
   must for a full queue, and waits for ever only for a datagram bigger than
   the receiver's whole buffer.

## The receiver at its largest (Rony, 12/12/2026)

Rony proposed that a UnixDatagramSocket on macOS, NetBSD and OpenBSD make
its receive buffer as large as the system takes, so that ENOBUFS means only
a full queue. `band()` measures what is left: the receiver's SO_RCVBUF at
its largest (as it reads back), the sender's at its largest or at the
receiver's size; the largest datagram that goes, and the largest the sender
takes at all (not EMSGSIZE). Run 48992981164.

| System | Receiver's buffer | Largest that goes (pair / path) | Largest the sender takes | Between them |
|---|---|---|---|---|
| macOS 15 ARM | 6,291,456 | 6,291,440 / 6,291,350 | 6,291,456 | ENOBUFS |
| macOS 15 Intel | 8,388,608 | 8,388,592 / 8,388,502 | 8,388,608 | ENOBUFS |
| NetBSD | 209,715 | 209,713 / 209,609 | 209,715 | ENOBUFS |
| OpenBSD | 2,097,152 | 2,097,136 / 2,097,046 | 2,097,152 | ENOBUFS |
| Linux | 8,388,608 (read back) | 4,263,616 | 8,388,576 | ENOBUFS |
| FreeBSD, Solaris | (any) | 8,192 / 65,536 | the same | none |

So on macOS, NetBSD and OpenBSD a sender takes a datagram as large as its
buffer, and a receiver at its largest takes up to 106 bytes less than its
size (the sender's address): with both at their largest, a band at the top
waits for ever. ooSockets therefore never makes the send buffer larger than
the largest less 4,096 bytes. On Linux the band is not the receiver's: above
4,263,616 bytes the system cannot take a datagram in one piece (ENOBUFS,
which is never a full queue there: that is EAGAIN), so ooSockets says
"message too long" at once.

macOS takes `SO_SNDBUF` and `SO_RCVBUF` up to 512 MiB without an error,
and keeps `kern.ipc.maxsockbuf` (6 or 8 MiB on these machines): the largest
is what reads back.
