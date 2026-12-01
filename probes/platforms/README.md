# Platforms probe: NetBSD, Solaris, OpenIndiana

What these systems do where ooSockets' tests failed on them
(`platforms.yml`, 1/12/2026), measured with plain sockets and no ooSockets:
`probe.c`, run by `.github/workflows/platforms-probe.yml` (run 46655405301,
commit `a8da1bd`). FreeBSD 14.3, Ubuntu 24.04 and macOS 15 to compare.

## A. The largest datagram a socket sends

To the loopback address; SO_SNDBUF as the system gives it, and set to 64 KiB,
128 KiB, 256 KiB and 1 MiB.

| System | IPv4 socket | IPv6 socket, to `::1` | IPv6 socket, to `::ffff:127.0.0.1` |
|---|---|---|---|
| Ubuntu 24.04 | 65,507 | (no IPv6 on the runner) | (no IPv6 on the runner) |
| macOS 15, FreeBSD 14.3 | 65,507, once SO_SNDBUF is 64 KiB (9,216 by default) | 65,527, the same | 65,507, the same |
| NetBSD 11 | 65,507, once SO_SNDBUF is 64 KiB (9,216 by default) | 65,527 | **65,527: 65,508 bytes are sent, no error** |
| Solaris 11.4, OpenIndiana | 65,507 | **65,487** | **65,487** |

- NetBSD checks a datagram for an IPv4 address against IPv6's limit when the
  socket is IPv6's: 65,508 to 65,527 bytes are "sent" and never arrive.
  SO_SNDBUF above `kern.sbmax` (262,144) is refused (ENOBUFS) and leaves
  the default.
- Solaris and OpenIndiana take 40 bytes less from a socket of IPv6, to
  either kind of address (65,535 less IPv6's header of 40 and UDP's of 8),
  whatever SO_SNDBUF is: the system's limit, not the buffer's. One more
  byte is EMSGSIZE.

## B. A group's datagrams on a shared port; a datagram's destination

Two sockets `a` and `b` bound to every address on one port (SO_REUSEADDR,
SO_REUSEPORT); only `b` joins 239.255.42.200 on the loopback interface; a
datagram is sent to the group, and one to 127.0.0.1.

| System | Does `a` get the group's datagram? |
|---|---|
| FreeBSD 14.3, macOS 15, Solaris 11.4 | no |
| Ubuntu 24.04 | IPv4 sockets: yes (IP_MULTICAST_ALL, which ooSockets switches off); IPv6 sockets: no |
| **NetBSD 11** | **yes**, both kinds of socket |
| OpenIndiana | neither gets it (see C) |

On NetBSD, the destination of a datagram, which would tell them apart:

- a socket of IPv4: IP_RECVDSTADDR and IP_PKTINFO both give it
  (239.255.42.200, or 127.0.0.1);
- a socket of IPv6 that takes IPv4: IP_RECVDSTADDR and IP_PKTINFO are
  refused (ENOPROTOOPT), IPV6_RECVPKTINFO is accepted and **says nothing
  for a datagram that came over IPv4** (no control message at all). On
  Solaris and Linux it says `::ffff:239.255.42.200`.

So on NetBSD a socket of IPv6 cannot tell which group an IPv4 datagram was
for; only a socket of IPv4 can.

How `b` joined: MCAST_JOIN_GROUP on an IPv4 socket everywhere but NetBSD
(none there: IP_ADD_MEMBERSHIP); on the socket of IPv6, IPV6_JOIN_GROUP with
`::ffff:239.255.42.200` on NetBSD, Solaris, OpenIndiana and macOS; FreeBSD
refuses every way there (EINVAL), hence ooSockets' IPv4 helper socket.

## C. Multicast on each interface

A member joins on the interface, a sender sends through it
(IP_MULTICAST_IF / IPV6_MULTICAST_IF, loopback on).

| System | The system's choice | The loopback interface | The network card |
|---|---|---|---|
| NetBSD 11 | IPv4 arrives; IPv6: the join is refused (EADDRNOTAVAIL) | arrives | arrives |
| Solaris 11.4 | arrives | arrives | arrives |
| **OpenIndiana** | arrives | **nothing arrives**, IPv4 and IPv6 (`lo0` has the MULTICAST flag, the join and the send are accepted) | arrives |

OpenIndiana (illumos) brings no multicast back on `lo0`: not the virtual
machine's routing, since the same machine delivers on `e1000g0` and on the
system's choice. The tests name 127.0.0.1 as the interface everywhere.
