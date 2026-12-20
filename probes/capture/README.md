# Packet capture, for raw sockets of TCP and UDP (P12 (e))

macOS, the BSDs, Solaris and illumos give a raw socket none of the machine's
TCP and UDP packets (`probes/raw/`). Rony, 18/12/2026: packet capture is built
as part of P12. What it gives, measured on 19/12/2026 on GitHub (`runs/`;
runs 50504571924 and the next of *Packet capture probe*, and 50506693757 of
*SIO_RCVALL probe*). `probe.c` as root, `rcvall.c` as administrator.

## What gives the packets

| | the device | loopback's link header | another interface's |
|---|---|---|---|
| macOS | `/dev/bpf0`... (no `/dev/bpf`) | 4 bytes, the machine's order (DLT 0) | Ethernet, 14 |
| FreeBSD, NetBSD, DragonFly | `/dev/bpf` | 4 bytes, the machine's order (DLT 0) | Ethernet, 14 |
| OpenBSD | `/dev/bpf` | 4 bytes, network order (DLT 12, its `DLT_LOOP`) | Ethernet, 14 |
| Solaris 11.4, OpenIndiana | `ipnet`, through `libdlpi` (`DLPI_DEVIPNET \| DLPI_RAW`) | none: the IP packet | none: the IP packet |
| Windows 11 and Server | `SIO_RCVALL` on a raw socket bound to an address (IPv6: of protocol 0) | none: the IP packet (IPv6: without its header) | the same |

- One descriptor sees **one interface**, in both directions: a program's own
  packets to other machines too. `select` and `poll` work on it.
- On loopback each packet comes **once** (Linux's `PF_PACKET`: twice).
- A packet to the machine's own address (not 127.0.0.1): on `lo0` on macOS and
  the BSDs; on the address's own interface on Solaris and OpenIndiana.
- **IP fragments come as fragments** (a raw socket gets the whole datagram):
  on every network interface, and on the loopback of FreeBSD and DragonFly
  over 16,384 bytes.
- The checksums of loopback packets, and of those sent, may not be filled in.
- Without rights: refused everywhere (EACCES).
- BPF on Solaris 11.4 saw nothing on `net0`, promiscuous or not, and
  `PF_PACKET` there and on OpenIndiana cannot be bound to the interface:
  `ipnet` is the way on both. (The text of `ipnet` in `runs/` says "not IP":
  the probe skipped 24 bytes of a header that does not come.)
- **Windows 11**: a raw socket of TCP gets nothing
  (`rony/p12-desktop-windows`), but `SIO_RCVALL` gives TCP's packets over
  IPv4, sent and received, with the firewall on or off.
- **Windows and IPv6** (20/12/2026, a unique local address put on the
  adapter): `SIO_RCVALL` gives nothing on a socket of protocol 41
  (`IPPROTO_IPV6`), which is what `rcvall.c` used at first: **it filters**. On
  a socket of **protocol 0** it gives TCP, UDP and ICMPv6, on the interface's
  address and on `::1`, on Windows 11 and on Windows Server 2025, the
  program's own packets too. Without the IPv6 header: the sender comes from
  `recvfrom`, and nothing says which protocol it was (TCP's and UDP's
  checksums came filled in, with which to tell). Protocol 6: works on the
  Server, `bind` fails on Windows 11 (10022). Protocol 17: works on both.
  Some packets come twice (a SYN to an address that nobody has).
  Not measured: packets that arrive from another machine.

## `IP_HDRINCL`: `ip_len` and `ip_off`

| | wanted | a raw socket receives |
|---|---|---|
| Linux | `ip_len` either, `ip_off` network order | as on the wire |
| FreeBSD, OpenBSD | both in network order | as on the wire |
| macOS, NetBSD, DragonFly | both in the machine's order | both in the machine's order, `ip_len` without the header |
| Solaris, OpenIndiana | `ip_len` either, `ip_off` network order | `ip_len` without the header, `ip_off` as on the wire |

With `ip_off` in the wrong order the send succeeds and the packet goes out as
a fragment, without DF. Solaris and OpenIndiana keep DF but **clear MF**: a
fragment made by hand goes out as a whole packet, without an error.

## The IPv6 header by RFC 3542

There is no `IPV6_HDRINCL` on these systems (Linux and Windows have it).

| | hop limit | traffic class | source, ours | source, not ours | flow label (`sin6_flowinfo`) |
|---|---|---|---|---|---|
| macOS | yes | yes | yes | yes | ignored |
| FreeBSD, NetBSD, OpenBSD | yes | yes | yes | EADDRNOTAVAIL | ignored |
| DragonFly | yes | **ignored** | yes | yes | ignored |
| Solaris, OpenIndiana | yes | yes | yes | yes | yes |

"Ignored": the send succeeds and the field goes out as 0 (the flow label of
macOS, as one that the system chooses).

## The system's ping, one echo, 3 seconds

| | an answer | silence | an ICMP "unreachable" or "time exceeded" |
|---|---|---|---|
| Linux | 0 | 1 | 1 (at once) |
| macOS, FreeBSD, NetBSD, DragonFly | 0 | 2 | 2 |
| OpenBSD | 0 | 1 | 1 |
| Solaris, OpenIndiana | 0 | 1 | not measured (the probe did not see the echo it had to answer) |

So 0 means an answer, wherever it was measured.

## Windows, with a receiver on the port (`receiver.c`, 20/12/2026)

Windows Server 2022 and 2025 and Windows 11 (arm64), on GitHub: run 50635540423
(`runs/receiver-*`) and the next of *SIO_RCVALL with a receiver probe*
(`runs/firewall-*`: the other machine is a Windows container on Docker's nat
network, on the two Servers only). `SIO_RCVALL` mode `RCVALL_ON`.

- **UDP and TCP come with a receiver on the port**, IPv4 and IPv6, on the
  loopback addresses and on an interface's. An ordinary raw socket gets none.
- **What arrives comes whole**: a datagram of 4000 bytes sent by the other
  machine (the network's packets hold 1500) came as one, IPv4 and IPv6, and so did
  fragments made by hand, in either order. Only what the machine *sends* to
  others shows as fragments. So Windows needs no reassembly of ours.
- **Once** each, in `RCVALL_ON`; in mode 3 (`RCVALL_IPLEVEL`) a few more came.
- Several captures of one address, in one process or two, get each packet
  each; closing one leaves the others. An address's capture does not see
  another's; 127.0.0.1's sees 127.0.0.2. The wildcard address is refused
  (10022): one capture for each address or interface.
- A socket of protocol 17 gives UDP only, on the three. Protocol 6 gives TCP
  only on Server; on Windows 11 `bind` refuses it (10022), IPv4 and IPv6: for
  TCP, protocol 0 and a filter of ours.
- IPv6 comes without its header: `WSARecvMsg` gives the destination, the
  interface (`IPV6_PKTINFO`) and the hop limit.
- A sent packet has the machine's own source address; its IPv4 checksum is 0 on
  Server.
- **The firewall counts.** On both Servers as they come, nothing from the other
  machine reached the capture, not even the answer to a DNS query of the same
  program (its UDP socket got it). With a rule that lets the program in, or
  one that lets the port in, or the firewall off: everything. On
  Windows 11, firewall on, the DNS answer came. Not measured there: what
  nobody asked for.
