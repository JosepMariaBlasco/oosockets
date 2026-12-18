# Raw sockets and an ICMP echo: what each system allows (P12)

`probe.c`, plain C, no ooSockets, as administrator and, in a second process,
without rights; `run.sh` compiles and runs it (the workflow *Raw sockets
probe*). Run on 17/12/2026 on GitHub: Ubuntu 24.04, macOS 15 (ARM, Intel),
Windows Server 2022 and 2025, FreeBSD 14.3, NetBSD 11.1, OpenBSD 8.0,
DragonFly 6.4.2, OpenIndiana, Solaris 11.4. The outputs: `runs/`.

## Without administrator's rights

On Windows: the same user with a token without the administrators' group.
Repeated on 18/12/2026 with a new local user, in Users only and not elevated
(`raw-probe-user.yml`, run 50309522044): the same; ICMP and ICMPv6 open, send
and receive the answer, and 253 is refused.

| | raw socket | ICMP through `SOCK_DGRAM` | another way to an echo |
|---|---|---|---|
| Linux | EPERM | if the group is in `net.ipv4.ping_group_range` (Ubuntu's runner: closed, EACCES, until opened) | `/bin/ping` |
| macOS | EPERM | yes | `/sbin/ping` |
| Windows | ICMP, ICMPv6: yes; another protocol (253): WSAEACCES | no | `IcmpSendEcho2`, `Icmp6SendEcho2`: yes |
| FreeBSD, NetBSD, DragonFly | EPERM | no (EPROTONOSUPPORT) | `/sbin/ping`, set-user-ID root |
| OpenBSD, Solaris, OpenIndiana | EACCES | no (EPROTONOSUPPORT) | `/sbin/ping`, `/usr/sbin/ping`, set-user-ID root |

- The system's ping, run by the user without rights, says by its exit code
  whether there was an answer (0: yes), in 2 to 25 ms, IPv4 and IPv6, and can
  be killed while it waits.
- An unprivileged socket of Linux gets its own answers only, without the IP
  header, and the system changes the id it sends. One of macOS gets every
  answer of the machine, with the IP header (IPv4).
- `IcmpCloseHandle` waits for an echo under way: closed after 100 ms of one of
  5,000 ms, it came back at 5,015 ms.

**TCP to port 7 in place of an echo** (Java's way):

| host, seen from | echo | TCP to port 7 |
|---|---|---|
| 1.1.1.1, from Ubuntu's and macOS's runners | answers | no answer in 3 s |
| the gateway, from Ubuntu's runner (first run) | answers | no answer in 3 s |
| the virtual machines' gateway, from the BSDs and Solaris | answers | refused, under 1 ms |

A UDP datagram to a port nobody has (33434) is no better: 1.1.1.1 refuses it
for some of the systems and not for others, and the gateways say nothing.

## As administrator

| | Linux | Windows | FreeBSD | OpenBSD | macOS, NetBSD, DragonFly | Solaris, OpenIndiana |
|---|---|---|---|---|---|---|
| IPv4: the header comes before the data | yes | yes | yes | yes | yes | yes |
| its length field, as received | as sent | as sent | as sent | as sent | the machine's order, less the header | less the header |
| IPv6: the header comes | no | no | no | no | no | no |
| `IP_HDRINCL`: the length wanted | either | either | network order | network order | the machine's order (else EINVAL) | either |
| `IP_HDRINCL`, source 0.0.0.0 | filled in | left as 0.0.0.0 | filled in | filled in | not measured | filled in |
| a raw socket of UDP or TCP gets the machine's packets | yes | yes | no | no | no | no |
| largest data, IPv4 / IPv6 | 65,515 / 65,535 | 65,515 / 65,535 | 9,216, with a larger SO_SNDBUF 65,515 / 65,535 | 8,192, then the same | 8,192, then the same | 65,515 / 65,495 |
| protocol 0 (IPv4) | EPROTONOSUPPORT | yes | yes | yes | yes | yes |

- ICMPv6's checksum is made by the system everywhere; ICMP's is the program's.
- A raw socket gets every packet of its protocol: its own echo request too, to
  a loopback address (Linux; IPv6 on macOS and the BSDs).
- A receiving socket of Windows was bound to an address first; without it,
  one that has sent receives too.
- A SYN made by hand and sent to a loopback port was answered on Windows
  Server; desktop Windows was not measured.
