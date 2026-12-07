# Network~lookup against the real DNS

The tests (`tests/DNS.testGroup`) ask a name server of their own, written in
Rexx, so that they do not depend on the network. `probe.rex` asks the real
DNS, through the system's name servers, for each type `Network~lookup` knows
(A, AAAA, MX, NS, CNAME, SRV, TXT, PTR of IPv4 and IPv6, a name with no
records of the type, a name that does not exist). The workflow *DNS probe*
runs it on Linux, macOS and Windows.

The session's sandbox cannot be used for this: its DNS answers A questions
only (measured 7/12/2026: an MX question to 8.8.8.8 gets an empty answer).
