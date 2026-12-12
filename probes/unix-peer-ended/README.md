# Josep Maria's delivery of 11/12/2026 on three systems

Main `e3d7801` (r13975–r13977), unchanged: branch `rony/unix-peer-ended`
only adds this probe and its workflow (Ubuntu 24.04, macOS 15, Windows
Server 2022). `run.sh`:

- **A.** A peer that has ended (`server.rex`, `client.rex`): what
  `peerProcess`, `peerUser` and `peerUserId` say while it runs and after it
  has ended, on each system.
- **A2.** (from 12/12/2026, main `2059ae5`) A peer that ended before its
  connection was accepted (`late.rex`).
- **B.** Windows: the pair's new check (CVE-2024-3219). An attacker
  (`attacker.rex`) watches the temporary directory; the window widened to
  500 ms with `OOSOCKETS_TEST_PAIR_DELAY`, then 300 pairs as they are
  (`pair.rex`).
- **C.** Linux and macOS: a `UnixDatagramSocket` without a path (a name of
  the system's choice: answered; its file removed by `close`), and
  `sendTimeout` against a receiver that never reads (`dgram.rex`).

## Results

### Main `2059ae5` (12/12/2026)

Run [48977433504](https://github.com/JosepMariaBlasco/oosockets/actions/runs/48977433504),
ooRexx r13984.

**A. A peer that has ended: the same on all three systems now.** After it
has ended (our connection open), Ubuntu, macOS and Windows all answer
`peerProcess` (the peer's id), `peerUser` and `peerUserId`, as while it ran.

**A2. A peer that ended before its connection was accepted:**

| | `peerProcess` | `peerUser` | `peerUserId` |
|---|---|---|---|
| Ubuntu 24.04 | 2564 | `runner` | 1001 |
| macOS 15 (ARM) | 48.3 "the peer's process has ended" | `runner` | 501 |
| Windows Server 2022 | 2028 | `runnervm7itno\runneradmin` | its SID |

macOS tells a peer's process only while the peer is there, and here it was
never asked then: the one case the chapter names. **B** and **C** as on
11/12/2026 (the pair's check holds; datagrams without a path answered;
`sendTimeout` 1 s).

### Main `e3d7801` (11/12/2026)

Run [48883889105](https://github.com/JosepMariaBlasco/oosockets/actions/runs/48883889105),
ooRexx r13978.

**A. A peer that has ended: three systems, three answers.** While the peer
runs, all three systems answer all three methods. After it has ended (our
connection still open):

| | `peerProcess` | `peerUser` | `peerUserId` |
|---|---|---|---|
| Ubuntu 24.04 | 6628 | `runner` | 1001 |
| macOS 15 (ARM) | 48.3 "the peer's process is not known on this system" | `runner` | 501 |
| Windows Server 2022 | 2476 | 48.3 "the peer's process has ended" | 48.3 "the peer's process has ended" |

`probes/windows-unix-peer` (branch `rony/windows-unix-peer`, before this
delivery) measured that on Windows an ended peer's process stays known
while our connection is open (its id was not given again in 3,000 new
processes) and that `peerUser` then still named the right user.

**B. The Windows pair's check works.** With the window widened to 500 ms,
the attacker connected first, got nothing, and all three pairs had this
process at both ends and talked to each other. 300 pairs as they are: all
made, none with an end of another process (the attacker saw 4 listeners,
each already gone).

**C. Datagrams.** A socket without a path: Linux `@cd694` (autobind),
macOS `$TMPDIR/oosockets-1682-a7724142.sock`; answered on both; macOS's
file is removed by `close`. `sendTimeout` 1 (`SO_SNDTIMEO` 1000): Linux
sent 278 datagrams, macOS 32, then 48.3 "timed out" after 1.00 s.
