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

The results: below, once the runs are in.
