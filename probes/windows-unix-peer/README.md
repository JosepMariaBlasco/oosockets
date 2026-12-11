# Windows: UnixSocket~pair and the peer's credentials

Rony's mail of 11/12/2026 (P16's rest) asked three things about Windows,
which this probe measures on Windows Server 2022. Branch
`rony/windows-unix-peer` only: the library is built with
`OOSOCKETS_PAIR_PROBE`, which makes `UnixSocket~pair` print `probe:` lines
(the listener's path, the time from `listen` to its own `connect`, whose
connection `accept` got) and, with `OOSOCKETS_PROBE_PAIR_DELAY`, wait that
many milliseconds between them. Never in `main`.

1. **The pair.** Winsock has no `socketpair`, so the pair is made from a
   listener on a path in the temporary directory, a `connect` and an
   `accept`. Can another process of the same user connect first, so that
   one end of the pair talks to it (as CPython's CVE-2024-3219)? How long
   is the window? `pair.rex`, `attacker.rex`: (a) ten pairs, the window as
   it is; (b) the window widened to 500 ms, an attacker watching the
   temporary directory; (c) 300 pairs as they are, an attacker watching.
2. **A peer that has ended.** `peerProcess`, `peerUser` and `peerUserId`
   ask Windows for the peer's process id (`SIO_AF_UNIX_GETPEERPID`) and
   open that process when asked. What do they say once the peer has ended,
   and can its id go to another process meanwhile? (a) control: how soon
   Windows gives the id of an ended process to a new one, nobody connected
   to it (`hunt.ps1 -Control`); (b) the peer ended, our connection open,
   not hunted; (c) the same, processes of the same user started until one
   gets its id (`hunt.ps1`); (d) our connection closed first, then hunted;
   (e) as (c), with processes of another user, `oosprobe`.
3. **An elevated peer.** A server of the standard user `oosprobe`, an
   elevated client: `peerUser` (ooSockets says "Access is denied"), and
   what `oosprobe` can learn of the client's user otherwise
   (`wts.ps1`: `OpenProcessToken`, `WTSEnumerateProcessesEx`, WMI's
   `GetOwner`). And the other way round.

`run.sh` makes the user `oosprobe` (a standard user, on the runner only),
starts the Secondary Logon service, and runs its programs through
`asuser.ps1` (`Start-Process -Credential`), in `C:\oosprobe`, which both
users may use.

## Results

(to come)
