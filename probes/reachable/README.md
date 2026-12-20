# Network~isReachable by port 7, behind a firewall

Where a program may not send an echo and there is no `ping` that can,
`isReachable` connects to port 7. A firewall or a proxy on the way may answer
there for every address (found by Rony G. Flatscher, 20/12/2026), so nobody's
address is asked too, as a control.

`networks.sh <build directory>` (Linux, root, `ip` and `iptables`; a build
with the test switches) makes a client, a router and a host in network
namespaces of its own, and asks with `port7.rex` while the router drops or
rejects the rest. Expected: `.true` only where the host itself answers; a
condition behind a router that rejects.

Measured on 20/12/2026, Linux 6.18, IPv4, a router with iptables' default
REJECT (ICMP "port unreachable"), six programs at once, 10 addresses each:

| | wrong `.true` |
|---|---|
| one control for each call | 11 of 60 |
| the control asked again every 0.4 s after the host's answer | 0 of 60 |
| and, on Linux, the sender of the ICMP error read (`IP_RECVERR`) | 0 of 60 |

The reason is Linux's limit to the ICMP errors it sends to one machine
(`net.ipv4.icmp_ratelimit`, one a second after a burst of six): the control's
was the one not sent.
