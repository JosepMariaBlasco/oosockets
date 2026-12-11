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

Windows Server 2022 (10.0.20348), the runner `runneradmin` at High
integrity, `oosprobe` a standard user (Medium). Run 1:
[48784344798](https://github.com/JosepMariaBlasco/oosockets/actions/runs/48784344798)
(parts 1 and 2; part 3 had no user yet), run 2:
[48791153690](https://github.com/JosepMariaBlasco/oosockets/actions/runs/48791153690).

**1. The pair can be taken by another process.** The window from `listen`
to the pair's own `connect` is 86 to 229 microseconds (median 88 and 94 in
the two runs, once 2.9 ms). An attacker that only polls the temporary
directory every 5 ms (`SysFileTree`):

- widened to 500 ms: it connected first in both runs. `accept` gave its
  connection, the pair's `connect` still succeeded (into the backlog), so
  `UnixSocket~pair` returned without an error: `b`'s peer was the
  attacker's process, which received "secret from b" and answered; `a`
  received nothing.
- **as it is**, 300 pairs: in run 1 it won once (the fourth listener it
  saw) and received "secret from b"; in run 2 it saw 7 listeners, each
  already gone. So it happens without any help, just rarely with so slow
  an attacker.

`SIO_AF_UNIX_GETPEERPID` on the accepted socket names the attacker's
process every time (the `probe:` line "ANOTHER PROCESS"): a check of it
after `accept` (or a token sent through the pair) finds it.

**2. A peer that has ended keeps its process id while our connection is
open.**

| | the id given again |
|---|---|
| (a) control: an ended process nobody connected to | after 908 new processes (10 s) |
| (c) the peer ended, our connection open, the same user hunts | not in 3,000 (39 s) |
| (e) the same, `oosprobe` hunts | not in 3,000 (38 s) |
| (d) the peer ended, our connection closed first | after 2,227 (27 s) |

And `peerProcess`, `peerUser` and `peerUserId` answer after the peer has
ended exactly as before ((b), (c), (e)), though `tasklist` no longer shows
the process: Windows keeps the ended process (and so its id) while the
connection refers to it, and `OpenProcess` still opens it. Once our
connection is closed, the id is free again, but then the credentials can
no longer be asked. So the reuse feared in the mail does not happen here.

**3. An elevated peer: Windows gives a standard user no way to its user.**
`oosprobe`'s server, `runneradmin`'s (elevated) client: `peerProcess`
answers; `peerUser` and `peerUserId` are 48.3 "the peer's user is not
known: Access is denied". What `oosprobe` can learn of that process
otherwise (`wts.ps1`):

| | `oosprobe` (Medium) | `runneradmin` (High) |
|---|---|---|
| `OpenProcess` + `OpenProcessToken` | `OpenProcess` ok, `OpenProcessToken` error 5 | ok |
| `WTSEnumerateProcessesEx` (level 1) | the process, but **no SID** | user and SID |
| WMI `Win32_Process.GetOwner` | ReturnValue 2 (access denied) | user |

The other way round (an elevated server, `oosprobe`'s client): `peerUser`
`runnervm…\oosprobe`, `peerUserId` its SID.
