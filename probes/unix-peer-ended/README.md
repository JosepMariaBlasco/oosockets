# Josep Maria's delivery of 11/12/2026 on three systems

Main `e3d7801` (r13975–r13977), unchanged: branch `rony/unix-peer-ended`
only adds this probe and its workflow (Ubuntu 24.04, macOS 15, Windows
Server 2022). `run.sh`:

- **A.** A peer that has ended (`server.rex`, `client.rex`): what
  `peerProcess`, `peerUser` and `peerUserId` say while it runs and after it
  has ended, on each system.
- **B.** Windows: the pair's new check (CVE-2024-3219). An attacker
  (`attacker.rex`) watches the temporary directory; the window widened to
  500 ms with `OOSOCKETS_TEST_PAIR_DELAY`, then 300 pairs as they are
  (`pair.rex`).
- **C.** Linux and macOS: a `UnixDatagramSocket` without a path (a name of
  the system's choice: answered; its file removed by `close`), and
  `sendTimeout` against a receiver that never reads (`dgram.rex`).

## Results

(to come)
