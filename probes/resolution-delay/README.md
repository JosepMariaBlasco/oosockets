# RFC 8305's resolution delay, timed

`probe.sh` (workflow *Resolution delay probe*): a connect to "localhost"
with IPv6's lookup made 3 s slow (`OOSOCKETS_TEST_LOOKUP_DELAY_IPV6`), so
that IPv4's addresses wait the resolution delay for IPv6's; ten fresh
processes and ten connects in one process, with the RFC's 50 ms and with
1 ms (`OOSOCKETS_TEST_RESOLUTION_DELAY`); a connect with nothing slow; and
how long `SysSleep` of 50 and 10 ms takes.

Before the fix (branch `main` at `46c39a0`, this sandbox, Linux): 0.152 s
with 50 ms and 0.112 s with 10 ms, every time: a slice (100 ms) of waiting
for IPv6's lookup before IPv4's answer was seen, and the delay counted from
then (Rony, 11/12/2026: 0.151 s and 0.111 s).

After it (run 48752049944, 11/12/2026, ooRexx main/trunk r13952), seconds:

| | ubuntu-24.04 | macos-15 | windows-2022 |
|---|---|---|---|
| fresh, 50 ms | 0.051 (all ten) | 0.057–0.200 | 0.062–0.079 |
| fresh, 1 ms | 0.002 | 0.004–0.013 | 0.015–0.029 |
| one process, 50 ms | 0.052–0.061 | 0.104–0.237 | 0.079–0.094 |
| nothing slow | 0.001 | 0.002 | 0.265–0.281 |
| `SysSleep(0.05)` | 0.050 | 0.051–0.158 | 0.062–0.078 |
| `SysSleep(0.01)` | 0.010 | 0.012–0.090 | 0.015–0.016 |

The connect costs the delay and what the system's timers add: on the CI's
macOS machines a wait of 50 ms takes up to three times as long, and
Windows counts in steps of 15.6 ms. Hence the bounds of
`test_the_resolution_delay_is_counted_from_ipv4s_answer` (Lookup.testGroup):
the best of five connects under 0.09 s, 0.14 s on macOS and Windows (0.13 s until 11/12/2026: 0.131 s once on macOS ARM); a
slice on top, the fault fixed, would be over 0.15 s.
