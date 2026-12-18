# Raw sockets on desktop Windows (P12 (f), (g))

Rony's answer of 18 December 2026 to the P12 proposal. The probe of 17
December (`probes/raw/`) ran on Windows Server 2022 and 2025 only; Microsoft
documents limits of raw sockets for Windows' client editions:

- no TCP data over a raw socket;
- no UDP datagram with a false source address;
- no bind of a raw socket of TCP.

The workflow *Raw sockets probe, desktop Windows* runs on `windows-11-arm`
(a client edition) and, to compare, `windows-2025`:

- `desktop.c`, as administrator: each documented limit, on the loopback
  address. UDP through a raw socket without and with `IP_HDRINCL` (sources
  127.0.0.1, 192.0.2.7, 10.11.12.13) to a UDP socket, which says what came;
  a raw socket of TCP bound to 127.0.0.1, then a SYN and a segment with
  data sent to a listening port;
- `probes/raw/probe.c`, as administrator, then with its own restricted token
  (as on 17/12);
- `probe.exe` again as the standard user `oosraw` that `desktop.ps1` makes
  (a token that never had the administrators' group), with `whoami /groups`.

## Results (run 50306947567, 18/12/2026; `runs/`)

Windows 11 Enterprise 10.0.26200 (ARM64, product type 1: a client edition)
and Windows Server 2025 Datacenter 10.0.26100 (product type 3).

**As administrator (`desktop.c`, and `probe.c`'s part as administrator):**

| | Windows 11 (client) | Windows Server 2025 |
|---|---|---|
| raw socket of UDP, the system's IP header | sent and received | sent and received |
| raw socket of UDP, `IP_HDRINCL`, the machine's source 127.0.0.1 | sent and received | sent and received |
| `IP_HDRINCL` with a source not the machine's (192.0.2.7, 10.11.12.13, 0.0.0.0), UDP or protocol 253 | `sendto` says taken; **dropped**, nothing arrives | sent and received as given (0.0.0.0 left so) |
| raw socket of TCP: `bind` to 127.0.0.1 | **WSAEINVAL** (10022) | done |
| raw socket of TCP: a SYN, a segment with data | **WSAEINVAL** (10022) | taken; the SYN is answered |
| raw socket of TCP: the machine's segments | **none** (unbound) | every one |
| raw socket of UDP: the machine's datagrams | yes | yes |
| received IPv4 header's checksum | filled in | 0 (left to the hardware) |
| `IPV6_HDRINCL` | taken | taken |
| `IPV6_CHECKSUM` | WSAENOPROTOOPT (10042) | WSAENOPROTOOPT |

So on the client editions a raw socket of TCP neither sends nor receives,
and a packet with a source that is not the machine's is dropped without an
error, as Microsoft documents (for TCP and UDP; here for protocol 253 too).

**Without rights:** the standard user `oosraw` (Users, medium integrity, no
Administrators) gets the same as `probe.c`'s restricted token on both:
`SOCK_RAW` ICMP and ICMPv6 open and their echoes come back; protocol 253 is
refused (WSAEACCES, 10013); `SOCK_DGRAM` ICMP does not exist (10043);
`IcmpSendEcho2` and `Icmp6SendEcho2` work.
