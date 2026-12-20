# The machine's own multicast and broadcast in the capture (v82)

Measured on 20/12/2026 on GitHub, branch `own-multicast-probe`: `own.c` (run
50647720127, `runs/own-*`) and `own2.c` (run 50648853402, `runs/own2-*`).
`src/capture.h` drops both; a raw socket of Linux gets its own broadcasts, and
its own multicast if the machine is in the group on the interface it leaves by
and the sender has not turned IP_MULTICAST_LOOP off.

What the capture shows of ONE packet sent by the Ethernet interface:

| | to a group, not a member | a member | a member, loop off | 255.255.255.255 | the network's broadcast |
|---|---|---|---|---|---|
| Linux (a raw socket gets) | 0 | 1 | 0 | 1 | 1 |
| macOS: on `lo0` | 0 | 1 | 0 | 1 | 1 |
| DragonFly: coming in on the interface | 0 | 1 | 0 | **0** | 1 |
| Solaris, OpenIndiana: on the interface | 1 | 2 | 1 | 2 | 2 |
| FreeBSD: on the interface | 1 | 1 | 1 | 1 | 2 (one of them coming in) |
| NetBSD, OpenBSD: on the interface | 1 | 1 | 1 | 1 | 1 |
| Windows: on the interface | 1, or 2 if the firewall lets the program in | 2 | 2 | 2, and 2 on every other interface | the same |

- `own.c`'s "udp" counts may have one more: the gateway's ICMP error, which quotes
  the packet. Its "253" counts do not.
- **macOS**: what `lo0` shows is what the system gives to its own sockets, in every
  case (a raw socket of protocol 253 got the same). So v81 already gives it. Not a
  member but in fragments, or with a TTL of 0: `lo0` shows it (and the raw socket
  gets it) though nobody joined.
- **DragonFly**: with `BIOCSSEESENT` 0 the copy that comes back is seen, whole.
  255.255.255.255 does not come back, not even to a UDP socket.
- **FreeBSD**: what comes back to a group is never shown, only what goes out, the
  same with loop on and off. 255.255.255.255 does not come back to a UDP socket.
  Its raw sockets of protocol 253 get the machine's own multicast without being
  members.
- **NetBSD, OpenBSD**: only what goes out is shown.
- **Solaris, OpenIndiana**: the copy that comes back is a second one, byte for
  byte the same (fragments too), only if the machine is a member and loop is on.
  With a TTL of 0, only the one that comes back. `DLIOCIPNETINFO`, which would tell
  the direction, is refused (EINVAL). OpenIndiana shows nothing of what is sent
  to a group by `lo0`, nor do its own sockets get it.
- **Windows**: the two copies are the same byte for byte, ancillary data too; IPv4's
  identification differs between two packets, IPv6 has none here. In fragments:
  one copy whole and one of the first fragment; not a member and the firewall as it
  comes, only the fragment. Turning loop off counts in the receiver, not the sender.

The groups the machine is in:

- `getifmaddrs`: macOS, FreeBSD (by interface). Link-local groups have the
  interface's number inside.
- Windows: `GetAdaptersAddresses` lists them, by interface.
- NetBSD, OpenBSD: no function, but a packet of a raw socket to the group with a TTL
  of 0 comes back only to a member (20 of 20, in 5 microseconds at most) and does
  not go out. Not on FreeBSD, where it always comes back.

Sometimes a third copy comes on Windows Server 2022 (to a group, with the rule in
the firewall; the UDP socket that had joined got the datagram twice too) and on
Windows 11 (`runs/own2-windows-11-arm.txt`), where one broadcast also came once.
