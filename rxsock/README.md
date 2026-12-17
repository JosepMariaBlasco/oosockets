# ooRexx's RxSock classes: fixes

A working copy of files that are ooRexx's, not ooSockets': `socket.cls`,
`streamsocket.cls` and `smtp.cls` (`main/trunk/extensions/rxsock`), their
test groups (`test/trunk/ooRexx/extensions/rxsock`) and files of the
RxSock book (`docs/trunk/rxsock/en-US`). The first commit of this
directory has them as in SVN r13733; the later ones fix the bugs Rony G.
Flatscher's analysis of 1 December 2026 lists as S1 to S13, each confirmed
by running it first.

| | Bug | Fix |
|---|---|---|
| S1 | `HostInfo` of an unknown host: `address` was `HOSTINFO.!ADDR` | `''` |
| S2 | `Socket~select` gave back socket numbers, and on a timeout every socket | the socket instances; empty arrays on a timeout |
| S3 | a `recv` waiting in one activity held up `send`, `close` and the getters in the others | they are unguarded |
| S4 | `StreamSocket`'s `charOut`/`lineOut` returned the bytes written, failed with SYNTAX 97.1 on a failed write, sent only what one `send` took | 0/1 and the characters left, as documented; NOTREADY; all is sent |
| S5 | `lineIn` took only CRLF as a line end | LF too |
| S6 | `chars`/`lines` are 1 after the end of the connection | left: documented so |
| S7 | `SockGetHostName` was not documented | its section |
| S8 | `SockSelect`'s timeout was documented wrongly (0 "blocking", no fractions) | corrected |
| S9 | `SockSelect` on Windows: 64 sockets per set | documented |
| S10 | `smtp.cls`: `'127.0.0.l'`, `open`'s result tested against `.true` | `'127.0.0.1'`, `'READY:'` |
| S11 | `Socket~ioctl('FIONREAD', ...)` lost the count | returns it |
| S12 | `HostInfo~name` was the string given | the host's name |
| S13 | `charIn` looped for ever when the connection ended early | returns what came, NOTREADY |

Since 17 December 2026 the book's chapters on RxSock, its functions and its
classes begin by pointing to `oosockets.cls` (`whatis.xml` joined the working
copy then).

`scripts/check-svn-drift.sh` (and the workflow *SVN drift*) says whether
these files are still the same as SVN's. `rexx rxsock/run.rex` runs the test groups against these classes (with
`tests/framework` on `REXX_PATH`); the workflow *RxSock classes* does it on
Linux, macOS and Windows.
