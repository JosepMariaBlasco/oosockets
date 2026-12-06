# socket.cls and streamsocket.cls on ooSockets: draft specification

*A drop-in replacement of the RxSock class layer, built on `oosockets.cls`. Draft of 1 December 2026, updated 3 December 2026 for P1, P2, P3 and P14 as built in trunk. For review by Josep Maria Blasco and Rony G. Flatscher.*

---

## 1 Purpose and status

- **Purpose:** programs written for `socket.cls`, `streamsocket.cls` or `smtp.cls` should run unchanged on ooSockets, without the RxSock function library.
- **Status: draft, not run.** There is no ooRexx in the workspace where it was written. Before anything else:
  - check the syntax with `rexxc socket.cls` and `rexxc streamsocket.cls` (`rexxc` with only an input file checks the syntax);
  - then run `compatDemo.rex` and the existing test group (section 9).
- **What works with today's ooSockets:**
  - TCP clients and servers;
  - UDP;
  - options, kept and read back;
  - `InetAddress`, `HostInfo` and `StreamSocket`.
- **What needs proposals for ooSockets** (P-numbers as in *ooRexx 5.3.0beta sockets: RxSock, socket.cls and ooSockets*):
  - `select`, P1 (in trunk since 2 December);
  - options passed on to the system, P2 and P3 (in trunk since 2 and 3 December);
  - `ioctl FIONREAD`, P4 (in trunk since 3 December); host names, P10; this machine's name and addresses, P11 (both in trunk r13836);
  - connect after bind, P7, and UDP "disconnect", P8 (in trunk r13836);
  - All of them are used as they are; the `hasMethod` checks left only ask what kind of socket an object is (the options of P2 and P3 exist for stream sockets). Nothing raises a .900 subcode (bug #2203).

| File | What it is |
|---|---|
| `socket.cls` | `Socket`, `InetAddress`, `HostInfo` (and two classes that are not public: `SocketOptions`, `SocketCore`) |
| `streamsocket.cls` | `StreamSocket` |
| `compatDemo.rex` | tries both out with today's ooSockets |
| `socket-compat-spec.md` | this specification |

## 2 Design

- **Same file names, same classes, same methods.**
  - `socket.cls` requires `oosockets.cls` with `::requires "oosockets.cls" namespace oos` and refers to ooSockets' classes only as `oos:TCPSocket`, `oos:TCPServerSocket`, `oos:UDPSocket` and `oos:Network` (since the rename, trunk r13837, the namespace is no longer needed against a clash; it is kept to show which class is ooSockets').
  - `streamsocket.cls` requires `socket.cls` without a namespace, as before, because `smtp.cls` uses `.Socket` and gets it through `streamsocket.cls`.
- **Built on ooSockets' classes:**
  - **`Socket`** is a thin layer. Its state is a `SocketCore`, which holds the ooSockets object (ooSockets' `TCPSocket`, `TCPServerSocket` or `UDPSocket`) once there is one.
  - **`StreamSocket`** reads and writes through ooSockets' own stream methods (`lineIn`, `charIn`, `lineOut`, `charOut`).
- **Rules:**
  1. What `rxsock.pdf` (chapters 6 and 7) documents. Where it says nothing, what the original code did. Where the code contradicts its documentation, the documentation.
  2. IPv4 only, as before: names resolve to IPv4 addresses, `INADDR_ANY` means `0.0.0.0`. So addresses, peers and `getSockName` look exactly as old programs expect.
  3. Results as before: `0`/`-1`, a value or `.nil`. The reason is in `errno`, with RxSock's names (`ECONNREFUSED`, `EWOULDBLOCK`, `ENOTCONN`, ...): ooSockets already reports POSIX names, also on Windows.
  4. ooRexx 5.3 is required anyway (ooSockets is not for 5.2), so the code uses `CATCH` (`catch syntax 48.3`, `catch notready`) where a failure becomes a result. It uses `CALL ON NOTREADY` where the value a stream method returns at the end must be kept.
- **One addition, `Socket~ooSocket`:** returns the ooSockets object behind a socket. This lets a program move step by step, e.g. start TLS (`~ooSocket~startTLS`) on a connection made with `socket.cls`.

### Socket numbers

- `Socket~string` returns the socket's number, as before, and `.Socket~new(number)` gives another `Socket` object for it.
- The numbers are handed out by `socket.cls` (from 100001 on), not the operating system's handles: ooSockets does not expose those.
- A `SocketCore` is registered by its number until it is closed.
- A number `socket.cls` did not hand out gives a socket on which everything fails with `ENOTSOCK`.

### The life of a socket

| Kind | When | ooSockets object |
|---|---|---|
| `NEW` | after `new` | none yet |
| `BOUND` | TCP after `bind` | `TCPServerSocket` (listening already, see below) |
| `LISTENING` | after `listen` | `TCPServerSocket` |
| `CONNECTED` | TCP after `connect`, or from `accept` | `TCPSocket` |
| `DATAGRAM` | UDP after `bind` or `connect` | `UDPSocket` |
| `CLOSED` | after `close` | none |
| `INVALID` | `SOCK_RAW`, or `SOCK_STREAM` with `IPPROTO_UDP` (and the reverse) | none; everything fails with `ESOCKTNOSUPPORT` / `EPROTONOSUPPORT` |
| `UNKNOWN` | `new(number)` with a foreign number | none; `ENOTSOCK` |

- **`bind` on a TCP socket listens at once,** because ooSockets has no bound socket that does not listen. This is what makes the address check (`EADDRINUSE`, `EADDRNOTAVAIL`) happen at `bind`, as `bind()` does it, and lets `getSockName` return the port chosen for port 0.
- **`connect` after `bind`** closes that listening socket and connects from the address and port given to `bind` (P7). This is needed only when one of the two was given: `INADDR_ANY` with port 0 needs nothing.
- **`listen` after `bind`** cannot apply its `backlog` again; ooSockets uses the system's maximum. Without `bind`, `listen` listens on every IPv4 address, on a port the system chooses, as `listen()` does.

## 3 Socket: method by method

| Method | Built on | Needs | Differences from the original |
|---|---|---|---|
| `new([domain [, type [, protocol]]])`, `new(number)` | `SocketCore` | – | `SOCK_RAW` is accepted, but every operation fails (`ESOCKTNOSUPPORT`); `errno` is `"0"` after `new` |
| `bind(address)` | `TCPServerSocket~new(port, address)` / `UDPSocket~new(port, address)` | – | a TCP socket listens from here on |
| `listen(backlog)` | `TCPServerSocket` | – | backlog not applied after `bind` |
| `accept` | `TCPServerSocket~accept`, `acceptTimeout` | – | non-blocking mode and `SO_RCVTIMEO` give `.nil` with `EWOULDBLOCK`; the new socket inherits the options set on the listening one |
| `connect(address)` | `TCPSocket~new(host, port)`; `UDPSocket~connect` | P7 after `bind`; P8 for the null address | in non-blocking mode the connection is made before `connect` returns (a legal result of a non-blocking `connect()`) |
| `send(data)` | `charOut` / `UDPSocket~send` | – | always sends everything (returns the length); non-blocking mode does not apply to sending |
| `recv(length)` | `read(length)` / `receive` | – | `""` when the peer has closed; a datagram longer than *length* is cut, as with `recv()` |
| `recvFrom(length, address)` | as `recv`; sets *address* | – | – |
| `close` | `close` (or `abort` for `SO_LINGER "1 0"`, P2) | – | a second `close` returns `-1`, `ENOTSOCK`; with `SO_LINGER "1 n"` it waits as ooSockets' `linger` does (section 8) and returns 0 also when the time ran out |
| `getOption(name)`, `setOption(name, value)` | see section 4 | P2, P3 to reach the system | values set before the socket is used are kept and applied then |
| `ioctl(cmd, data)` | `FIONBIO`: non-blocking mode; `FIONREAD`: `available` | P4 for `FIONREAD` | `FIONREAD` returns the count (the original lost it, S11); without P4 it returns 0, as the original did |
| `getPeerName`, `getSockName` | `remoteAddress`/`Port`, `localAddress`/`Port` | – | `getSockName` before use: the null address, as `SockGetSockName` documents |
| `select(reads, writes, excepts, timeout)` | `Network~select(sockets, timeout)` for reads, `Network~select(sockets, 0, "W")` for writes | P1 | returns the `Socket` objects that are ready (the original returned numbers, S2); `excepts` always empty; fractions of seconds allowed |
| `errno`, `string` | – | – | – |
| class methods `getHostByAddr`, `getHostByName` | `HostInfo` | P10 for names | see section 6 |
| class methods `getHostId`, `getHostName` | `Network~localAddresses`, `Network~localHostName` | P11 | without P11: the command `hostname`, and its name's first IPv4 address |

`select` asks ooSockets for both: mode `"R"` for `reads`, mode `"W"` for `writes`. One call of ooSockets' `select` has one mode, so when both arrays have sockets and none can be written, `select` waits for the reads and looks at the writes again every 0.1 seconds. With only `writes`, it waits for them directly.

## 4 Options

- **Before the socket is used:** `setOption` keeps every value in the `SocketCore`. After `bind`, `listen`, `connect` or `accept`, `applyOptions` passes them on.
- **Reading back:** `getOption` returns what ooSockets can tell, else the value kept, else the system's usual default. That is what `socketClass.testGroup` checks on sockets that are not used yet.

| Option | How it reaches the system | getOption |
|---|---|---|
| `SO_RCVTIMEO` (ms) | as the limit of each wait: `readTimeout`, `acceptTimeout`, `receiveTimeout` (seconds); 0 means none | value kept |
| `SO_SNDTIMEO` (ms) | `writeTimeout` | from `writeTimeout` |
| `SO_BROADCAST` | `UDPSocket~broadcast` | from `broadcast` |
| `SO_REUSEADDR` | nothing needed: ooSockets' servers always allow it | value kept |
| `SO_KEEPALIVE` | `keepAlive = .true` / `.false` (P2; any number but 0 is on) | from `keepAlive` (P2), else kept |
| `SO_LINGER` ("onoff seconds") | `linger` (P2); "1 0" means `abort` at `close` | from `linger` (P2), else kept; default "0 0" |
| `SO_RCVBUF`, `SO_SNDBUF` | `receiveBufferSize`, `sendBufferSize` (P2) | from them (P2), else kept; `.nil` if never set |
| `SO_DEBUG`, `SO_DONTROUTE`, `SO_OOBINLINE`, `SO_RCVLOWAT`, `SO_SNDLOWAT` | `option(name, value)` (P3); the on/off ones as 1 or 0, which is all P3 takes (RxSock took any number) | `option(name)` (P3), else kept |
| `SO_ERROR` | cannot be set (`.nil`) | 0: ooSockets reports failures at once |
| `SO_TYPE` | cannot be set (`.nil`) | `STREAM`, `DGRAM` or `RAW` |
| `SO_USELOOPBACK` | `.nil`, `ENOPROTOOPT` (as on Linux and Windows) | `.nil`, `ENOPROTOOPT` |

- **Until P2 and P3 exist** (older ooSockets): a value for those options is kept and returned, but not passed on.
- **A name this system lacks** (e.g. `SO_SNDLOWAT` on Windows): since review item R1 (in trunk, 3 December) ooSockets answers it with 48.3 `ENOPROTOOPT` (48.900 until main r13807, bug #2203), which `setOption` and `getOption` turn into `errno`, as RxSock did.
- **`SO_RCVBUF` set before `connect`:** it is applied only after the connection is made, so it does not affect the window offered during the handshake.
- **Argument checks** are the original's, so the error numbers the test group expects stay the same: 93.901, 93.902, 93.903, 93.907, 93.914.

## 5 Errors

| ooSockets reports | `socket.cls` returns |
|---|---|
| SYNTAX 48.3 (connect, bind, listen, accept, UDP) | `-1` or `.nil`; `errno` = the condition's name (`condition("A")[2]`), else its number, else `EIO` |
| NOTREADY, description `NOTREADY:EOF`, when reading | `recv` returns `""`, `errno` `"0"` |
| NOTREADY, `NOTREADY:TIMEOUT` (or a 0 timeout, see F6) | `.nil`, `EWOULDBLOCK` |
| NOTREADY, `ERROR:ECONNRESET ...` | `.nil` / `-1`, `errno` = `ECONNRESET` |
| NOTREADY, `NOTREADY:closed` / `UNKNOWN:` | `ENOTSOCK` |
| `accept` / `receive` returning `.nil` (timeout) | `.nil`, `EWOULDBLOCK` |

Other conditions (wrong arguments) are not turned into results: they are program errors.

## 6 InetAddress and HostInfo

- **`InetAddress`** behaves as before. A host name is resolved to its first IPv4 address with `oos:Network~resolve`, an IPv4 literal is taken as it is, and anything else (an IPv6 literal, an unknown host) raises 93.953 as before.
- **`HostInfo`** follows the documentation:
  - **`name`** is the host's canonical name (P10 `canonicalName`). For an address it is the name a reverse lookup finds (P10 `hostName`). If the lookup fails, it is the string given, as the original code did (which contradicted its documentation, S12).
  - **`address`** is the first IPv4 address, `''` for an unknown host. The original gave the stem tail `HOSTINFO.!ADDR` then (S1).
  - **`addr`** is all IPv4 addresses (for an address: that address).
  - **`alias`** is always empty: `getaddrinfo` gives no aliases (and .NET's `Dns.GetHostEntry` documents its `Aliases` as always empty too).

## 7 StreamSocket

It follows `rxsock.pdf` chapter 7:

- **Writing:** `lineOut` and `say` return 0 or 1, and `charOut` the characters not written. The original returned the bytes written (S4) and 0 when the connection could not be opened.
- **Reading lines:** `lineIn` takes lines ending in CRLF or LF; the original only CRLF (S5).
- **Reading characters:** `charIn` returns what arrived, and raises NOTREADY, when the connection ends before *length* characters; the original looped for ever (S13).
- **`chars`, `lines`:** 1 while open, 0 after `close`. This is documented, so it is unchanged: also 1 after the end of the connection (S6).
- **`close`:**
  - returns `READY:`, or `""` for a stream that was never opened (as documented);
  - the state is then `UNKNOWN` ("closed", 7.2.15).
- **State after a failure:**
  - the NOTREADY state stays, as before: after a failed read or write every further one raises NOTREADY at once;
  - `description` is e.g. `NOTREADY: ECONNRESET`, or `NOTREADY: 0` at the end of the connection (the original's errno after `recv` returned 0).
- **`bufsize`** is accepted and not needed. `arrayIn`, `arrayOut` and `position` raise 93.963 as before.

## 8 What will not be the same

- **No raw sockets** (proposal P12 leaves them out).
- **Numbers are not handles.** A program that passes `Socket~string` to the RxSock functions (`SockSend(s~string, ...)`) does not work. The functions themselves keep working with their own sockets, as long as `rxsock` stays.
- **Timing:**
  - a non-blocking `connect` waits for the connection;
  - `send` always completes;
  - `listen` after `bind` keeps the system's backlog.
- **Fixed against the documentation:** results that contradicted it now follow it (S1, S2, S4, S5, S11, S12, S13). A program that relied on the old, wrong results sees different ones; `smtp.cls` is the main beneficiary (S10).
- **Never reported:** aliases, and `excepts` in `select`.
- **`SO_LINGER "1 n"`:** ooSockets' `linger` (P2) is not the system's `SO_LINGER`, which behaves differently on every system (Windows resets the connection when the time is over, Solaris does not wait at all). `close` tells the peer that nothing more is coming and waits, at most *n* seconds, until the peer has closed its end too; then the socket is closed normally and nothing is lost. So a peer that reads everything but keeps its end open makes `close` wait the whole *n* seconds. `close` returns 0 either way, as RxSock's did on Linux.

## 9 How to try it

**The demo** (with today's ooSockets): put `socket.cls`, `streamsocket.cls` and `compatDemo.rex` into one directory and run it there:

```
rexx compatDemo.rex
```

`::requires` finds the draft files first, because they are in the program's own directory. The first line the demo prints says whether the draft was loaded.

**The existing test group** `test/trunk/ooRexx/extensions/rxsock/socketClass.testGroup`: copy it next to the two draft files, so that its `::requires 'socket.cls'` finds the draft, and run it with the test environment set up.

Windows:

```
cd /d F:\work\svn\oorexx\test\trunk
call setTestEnv.bat
mkdir %TEMP%\compat
copy ooRexx\extensions\rxsock\socketClass.testGroup %TEMP%\compat
copy <draft folder>\socket.cls %TEMP%\compat
copy <draft folder>\streamsocket.cls %TEMP%\compat
rexx %TEMP%\compat\socketClass.testGroup
```

Linux, macOS:

```
cd ~/work/svn/oorexx/test/trunk
. ./setTestEnv.sh
mkdir -p /tmp/compat
cp ooRexx/extensions/rxsock/socketClass.testGroup <draft folder>/socket.cls <draft folder>/streamsocket.cls /tmp/compat
rexx /tmp/compat/socketClass.testGroup
```

The test group checks:

- the argument errors (93.901, 93.902, 93.903, 93.907, 93.914);
- option values on sockets not used yet (`SO_BROADCAST`, `SO_KEEPALIVE`, `SO_OOBINLINE`, `SO_REUSEADDR`, `SO_LINGER` "0 0" and "1 10", `SO_ERROR`, `SO_RCVTIMEO` 300, `SO_SNDTIMEO` 9876, `SO_RCVBUF` 1300, `SO_SNDBUF` 3000, `SO_TYPE`, `SO_USELOOPBACK`);
- three client/server runs on port 8083.

The draft is written to pass all of them with today's ooSockets.

## 10 To verify first

1. ~~**Namespaces.** Is the clash of the two `Socket` classes avoided?~~ Since the rename (r13837) ooSockets has no `Socket` any more; the draft's `Socket` is the only one.
   - The oosockets chapter warns that the first package loaded can supply `.Socket` in a process. The test runner loads rxsock's group and ooSockets' groups into one process, so it is the place to check.
2. **A clause must not start with `oos:`**, because it would be read as a label. The draft uses `oos:` only inside expressions; keep it so.
3. **Windows, test_005 to test_007:** they bind port 8083 again every second, after accepted connections were closed. ooSockets uses `SO_EXCLUSIVEADDRUSE` on Windows, while the old test set `SO_REUSEADDR`. Check that the new bind is not refused while those connections are in TIME_WAIT.
4. **`CALL ON NOTREADY` in `StreamSocket`** relies on ooSockets raising NOTREADY in its caller with `RAISE ... RETURN`. Check that `charIn` keeps the partial data.
5. ~~`address path "hostname" with output stem out.`~~ No longer needed: `getHostName` is P11's `localHostName`.

## 11 What ooSockets would need, in order of use here

| Proposal | Used by | Without it |
|---|---|---|
| P1 `Network~select(sockets, timeout [, mode])` (`"R"`, `"W"`); in trunk | `select` | (required) |
| P2 `keepAlive`, `linger`, `receiveBufferSize`, `sendBufferSize`, `abort`; in trunk | `setOption`/`getOption`, `close` | values kept, not applied |
| P3 `option(name [, value])`; in trunk | the rare options | values kept, not applied |
| P4 `available`; in trunk | `ioctl FIONREAD` | returns 0 |
| P7 `TCPSocket~new(host, port, timeout, localAddress, localPort)`; in trunk r13836 | `connect` after `bind` | (required) |
| P8 `UDPSocket~disconnect`; in trunk r13836 | `connect` to the null address (FreeBSD: -1 with `EOPNOTSUPP`, as ooSockets cannot disconnect there) | (required) |
| P10 `hostName`, `canonicalName`; in trunk r13836 | `HostInfo~name` | (required) |
| P11 `Network~localHostName`, `Network~localAddresses`; in trunk r13836 | `getHostName`, `getHostId` | (required) |

The RxSock function interface (`SockSocket` and the others, used by `rxftp.cls` and classic programs) is not covered by this draft. A `.cls` file cannot provide it: it would have to be a native library named `rxsock`, because the functions assign variables in their caller. Keeping `rxsock` as it is remains the simplest answer.

## 12 The rename (decision D1 in `HANDOFF.md`): done in trunk r13837

ooSockets' `Socket` is `TCPSocket` and its `ServerSocket` is `TCPServerSocket` since main r13837
(test r13838, docs r13839), with no aliases; the class methods that are not about TCP are on the
class `Network`: `resolve`, `hostName`, `canonicalName`, `localHostName`, `localAddresses`,
`interfaces`, `select`. Only `socket.cls` changed: `oos:Socket` → `oos:TCPSocket` or
`oos:Network`, `oos:ServerSocket` → `oos:TCPServerSocket`. `streamsocket.cls` and `compatDemo.rex`
did not change. The two packages now have no class name in common, so `oosockets.cls` could be
required without a namespace; the draft keeps `namespace oos`, because `oos:TCPSocket` shows at
once which class is ooSockets' and which is the draft's `Socket`.

## 13 Test results (4 December 2026)

Run with a build of ooRexx trunk of 4 December 2026 on Ubuntu 24.04 x86_64. That trunk has P1–P4, P14 and the review items, but not P7, P8, P10 or P11.

**How the draft was put in front of the installed classes:** its folder first on `REXX_PATH`.

| Test | Result |
|---|---|
| `rexxc` of `socket.cls`, `streamsocket.cls`, `compatDemo.rex` | no errors (after fix 1 below) |
| `compatDemo.rex` | all checks passed |
| `streamSocketClass.testGroup` (test trunk) | 8 tests, 0 failures (after fix 2) |
| `socketClass.testGroup` (test trunk) | 30 tests, 1 failure: `test_hostinfo_name` expects the host's name for `127.0.0.1` (`localhost`); the draft gives the address back until ooSockets has P10 (`Socket~hostName`) |
| the same two test groups with the installed `socket.cls`/`streamsocket.cls` | 30 and 8 tests, 0 failures |

**6 December (P7, P8):** with trunk r13809 plus ooSockets of the branch `p7-local-address` (`82f5f8b`) on Ubuntu 24.04 x86_64, the draft requires P1, P7 and P8 (no checks, no .900): `rexxc` no errors; `compatDemo.rex` all checks passed; `streamSocketClass` 8/8; `socketClass` 29/30 (`test_hostinfo_name`, P10); `connect` after `bind` leaves from the bound port; a UDP `connect` to the null address returns -1 with `EADDRNOTAVAIL` and the socket takes datagrams from any sender again. ooSockets' own 307 tests pass.

**6 December (P10, P11; trunk r13836):** with trunk r13836's ooSockets (P7, P8, P10, P11) and the RAISE fix on Ubuntu 24.04 x86_64, the draft uses P10 and P11 directly too (no checks; `getHostName` without the `hostname` command): `rexxc` no errors; `compatDemo.rex` all checks passed; `streamSocketClass` 8/8; **`socketClass` 30/30**; `getHostId` gives the machine's address (here `192.0.2.2`), `HostInfo~new("127.0.0.1")~name` `localhost`. ooSockets' own 320 tests pass.

**6 December (the rename; main r13837, the repository's `main` at `ecac2d5`):** with ooSockets after the rename (and the RAISE fix) on Ubuntu 24.04 x86_64: ooSockets' 322 tests pass; the draft with `oos:TCPSocket`, `oos:TCPServerSocket`, `oos:Network`: `rexxc` no errors, `compatDemo.rex` all checks passed, `streamSocketClass` 8/8, `socketClass` 30/30.

**Fixes made by the tests:**
1. **`RAISE NOTREADY ... RETURN` with a variable** must be written `RETURN (text)`: after RETURN only a literal, a constant symbol or an expression in parentheses is allowed (Error 35 otherwise). Four places in `streamsocket.cls`.
2. **NOTREADY raised in the private `write` method reached only `lineOut`/`charOut`, and was lost there.** `write` now only reports the failure, and `lineOut`, `say` and `charOut` raise NOTREADY themselves, so that the caller's `CALL ON NOTREADY` sees it.
3. **The RxSock functions are loaded,** when they are there (`.context~package~loadLibrary("rxsock")`), as the original's `::requires "rxsock" LIBRARY` did. Programs, and `socketClass.testGroup`, call them directly after requiring `socket.cls`.
