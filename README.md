# ooSockets

Object oriented TCP/IP sockets for [ooRexx](https://www.oorexx.org/):
IPv4 and IPv6, sockets that are Rexx streams, TLS with the operating
system deciding which certificates to trust, and UDP, with multicast and
DTLS (TLS over UDP).

> **ooSockets is part of ooRexx** since 1 December 2026 (it comes with
> ooRexx 5.4.0, not 5.3.0; RFE [#889](https://sourceforge.net/p/oorexx/feature-requests/889/)):
> `oosockets.cls` comes with ooRexx, built from main/trunk r13722 on. **The
> original is in ooRexx's Subversion repository**, not here:
> [`main/trunk/extensions/sockets`](https://sourceforge.net/p/oorexx/code-0/HEAD/tree/main/trunk/extensions/sockets/)
> (the classes and the native library),
> `test/trunk/ooRexx/extensions/sockets` (the tests) and
> `docs/trunk/rexxextensions` (the chapter of the *Rexx Extensions Library
> Reference*). Bugs and requests go to
> [ooRexx's trackers](https://sourceforge.net/p/oorexx/_list/tickets).
>
> This repository is where changes are prepared and tested before they are
> committed there: `src/`, `tests/` and `doc/` are a working copy of
> ooRexx's files (`scripts/check-svn-drift.sh` and the *SVN drift* workflow
> say whether the two are the same), and the workflows build and test them
> on the platforms ooRexx is built for, alone and inside ooRexx's tree. It
> makes no releases of its own.
>
> Status: beta. Names and behaviour may still change until ooRexx 5.4.0.
> Not for ooRexx 5.2.0.

```rexx
s = .TCPSocket~new("localhost", 8888)     -- IPv6 or IPv4, whichever answers
s~lineOut("Hello, this is from your ooRexx-client!")
say "CLIENT: data received from server:" s~lineIn
s~close
::requires "oosockets.cls"
```

```rexx
srv = .TCPServerSocket~new(8888)          -- every address, IPv6 and IPv4
client = srv~accept                       -- waits; returns a .TCPSocket
say "SERVER: data received from client:" client~lineIn
client~lineOut("Hello from the ooRexx-server!")
client~close; srv~close
::requires "oosockets.cls"
```

- A `TCPSocket` is an `InputOutputStream`: `lineIn`, `lineOut`, `charIn`,
  `charOut`, `lines`, `chars`, `say`, `state`, `description`, and it can be
  the destination of `.output`. `lineIn` takes lines ending in LF or CRLF;
  `lineOut` writes CRLF (the network protocols' line end), or what
  `lineEnd` says.
- A server on a name listens on every address of it, on one port:
  `.TCPServerSocket~new(8888, "localhost")` takes the clients of `::1` and
  of `127.0.0.1`. An address of the name that this machine does not have
  is left out; one that cannot be used (its port taken) fails the server.
  `srv~localAddresses` is an Array of the addresses it listens on
  (`localAddress` is the first).
- Strings are bytes, and so is the network: nothing is converted.
- Failing to connect or to listen is a SYNTAX condition, **48.3**:
  `Socket error: connection refused (localhost, port 8888).` The TLS
  classes raise **48.4**, `TLS error:`, also when what failed was the
  socket underneath (`TLS error: connection refused (localhost, port
  4433).`), and add the system's own reason when it says more than ours
  (`TLS error: certificate is not trusted: self-signed certificate
  (localhost, port 4433).`). `condition("A")` holds what follows `TCPSocket
  error:` or `TLS error:`, the system's name for the error
  (`ECONNREFUSED`), its number, its own text (`Connection refused`), and
  where it failed: `SOCKET`, `TLS`, or `DNS` (a name server's answer). A mistake of the program (a port
  out of range, a value of the wrong kind) is one of ooRexx's 88.9xx
  conditions (`Argument port must be in the range 0 to 65535; found
  "70000".`). Once connected, the
  end of the connection, a timeout or an error is **NOTREADY**, as for
  any stream.
- The system's other socket options are reached by name:
  `s~option("SO_DONTROUTE", 1)`, `say s~option("SO_RCVLOWAT")`, on a
  `TCPSocket`, a `TCPServerSocket` and a `UDPSocket`. The names are the same on
  every system: the indexes of the StringTable `.TCPSocket~options`, whose
  items are the values of a new TCPSocket here (`.nil`: this system has no
  such option); every socket class has its own (`.UDPSocket~options`: a
  new UDP socket's), and `s~options` is the same table for that socket.
  `IP_TOS` and `IPV6_TCLASS` are one option, by the socket's
  family, and so are `IP_TTL` and `IPV6_UNICAST_HOPS`; `SO_ERROR` is 0 or
  the error's name. The names that are attributes go through them
  (`SO_LINGER` is `linger`, `"1 5"`; `SO_RCVTIMEO` the `readTimeout` in
  milliseconds). What the system refuses, or does not have, is SYNTAX
  48.3 (48.4 for a TLS class) with the option's name and the system's error.
- A host with several addresses, IPv6 and IPv4, is tried as RFC 8305
  ("Happy Eyeballs") says: a name's IPv6 and IPv4 addresses are looked up
  at the same time, and IPv4's, if they come first, wait 50 ms for IPv6's
  (the resolution delay; IPv6's that come later join the attempts); the
  families alternate, IPv6 first, an address that fails
  makes the next one start at once, and one that does not answer within
  250 ms does not stop the next from being tried as well; the first
  connection made wins. So a network whose IPv6 does not work costs a
  quarter of a second, with or without a `connectTimeout`, which is for
  all the addresses together (measured, Linux, addresses that drop every
  packet: 0.25 s after one, 0.50 s after two, 0.75 s after three).
- Timeouts, in seconds, none by default: `.TCPSocket~new(host, port,
  connectTimeout)`, `readTimeout`, `writeTimeout`, and the
  `TCPServerSocket`'s `acceptTimeout` (an expired `accept` returns `.nil`).
- Writes go out when written. A program that writes many small pieces
  can ask for them to be kept and sent together, `s~bufferOutput = .true`
  (64 KiB, or a number of bytes): what is kept goes out when the buffer
  fills, on `flush`, `close` and `shutdownOutput`, and before any read
  that has to wait, so a request is never left in the buffer while its
  reply is awaited. (A read already waiting in *another* activity does
  not send it: there, call `flush`.) 100,000 `lineOut`s of 50 bytes over
  loopback: about 3 s unbuffered, 0.3 s buffered (Linux). `noDelay =
  .true` turns off the system's joining of small segments (TCP_NODELAY).
- TCP's everyday options are attributes: `s~keepAlive = .true` makes the
  system probe a connection without traffic, so that a peer that has gone
  without closing ends a waiting read with NOTREADY, `ERROR:ETIMEDOUT timed
  out`; `keepAliveIdle`, `keepAliveInterval` and `keepAliveCount` say after
  how many seconds of silence, how far apart and how often (2, 1 and 3
  ended the read after 5.07 s, Linux; the system's own are hours),
  `s~linger = 5` (`close` waits, at most that long, until the peer
  has read everything and closed its end, and says whether it did: a wait
  of ooSockets' own, the same on every system, not SO_LINGER's:
  `probes/linger/README.md`), `receiveBufferSize` and `sendBufferSize`
  (also on a `TCPServerSocket`, for the connections it accepts from then on,
  and on a `UDPSocket`). `s~abort` drops a connection with a reset: the
  peer reads `ERROR:ECONNRESET`, not the end of the stream.
- Each blocking call waits in its own activity without stopping the
  others: a server can serve every client in an activity of its own, and
  one activity can read while another writes on the same socket.
- Or one activity waits on several sockets: `.Network~select(sockets
  [, timeout [, mode]])` returns those that are ready (data to read, or
  with mode `"Line"` a whole line; a client to accept; a datagram), of any
  of the classes, and `socket~readable([timeout [, mode]])` asks one.
- `.SocketLoop` does that waiting for a whole server: `loop~add(socket,
  handler, message [, mode])`, and `loop~run` sends the message to the handler
  whenever the socket is ready. `loop~send` never waits for a client that does
  not read, `loop~close` closes when all has gone, `loop~after(seconds, handler,
  message)` is a timer; a handler may have `connectionEnded` and `errorRaised`.
- The system's socket of any object is `handle` (a whole number: a file
  descriptor, a Windows `SOCKET`; `handles`, an Array, for one on several
  sockets), for another library or program. `adopt(handle)`, a class
  method of every class, makes an object of a socket the program got from
  elsewhere: inetd's connection (`.TCPSocket~adopt(0)`), systemd's socket
  activation (`.TCPServerSocket~adopt(3)`), another library's;
  `TLSSocket~adopt` and `DTLSSocket~adopt` make the handshake too. It
  checks the socket's kind (88.917 with what it is; 48.3 if it is no
  socket). `detach` gives the socket up without closing it (not with TLS
  on, nor with bytes read and not taken yet).
- TCP's urgent data (RFC 9293 says new applications should not use it;
  Telnet and FTP do): `sendUrgent(byte)`, `readUrgent` (the byte, or "";
  no wait), `atUrgentMark` (SIOCATMARK; on Windows, whether urgent data
  waits), `urgentInline` (SO_OOBINLINE), and `Network~select`'s mode
  `"U"`. Not over TLS (48.4, EOPNOTSUPP).
- **Ctrl-C (HALT) stops a wait**: a `lineIn`, `accept`, `receive`, a
  write to a peer that does not read, a connection or a TLS handshake
  that hangs. The HALT is raised at the program's own line, where `signal
  on halt` catches it (measured: about 5 ms on Linux after SIGINT or
  SIGTERM; 0.05 s on Windows after a console Ctrl-C). A
  socket whose read was halted goes on working, and nothing that arrives
  later is lost; a write may have sent part of its data; after a halted
  TLS handshake, close the socket. An idle wait costs nothing measurable
  (it wakes 10 times a second: 0.2 % of a CPU on Linux). Looking up a
  host name is such a wait too: it can be halted, `connectTimeout` covers
  it, and `.Network~resolve(host, timeout)`, `canonicalName` and
  `hostName` limit it (the lookup is made in a thread of its own, which
  the system's resolver ends when it will). `.Network~lookupTimeout = 5`
  limits every lookup that has no timeout of its own (a server's or a UDP
  socket's address, `send` to a name, a group, a connection made without
  a `connectTimeout`): 48.3 `timed out`. At most 64 lookups are under way
  at a time; one more is 48.3 `too many lookups under way (64)`
  (`EAI_AGAIN`).
- URLs: `u = .URL~new("https://ana:p%40ss@example.com:8443/a?q=1#end")` has
  `scheme`, `user`, `password` (decoded), `host` and `port` (what a socket's
  `new` takes; without a port, the scheme's own), `path`, `query` and
  `fragment`, each of which can be set; `u~resolve("../b")` follows a relative
  one, and `.URL~encode` and `.URL~decode` do `%XX`. A URL that programs read
  each in its own way (a backslash, two `@`, `127.1`) is refused, 88.917
  (`probes/url/` compares it with Node and Python).
- Proxies: `.TLSSocket~viaProxy(proxy, host, port [, options [,
  connectTimeout]])`, and `TCPSocket`'s without the options, connect through
  an HTTP proxy (`CONNECT`) or a SOCKS5 one (`http://ana:pw@proxy:3128`,
  `socks5://`, `socks5h://`), or directly with `.nil`. `.Network~proxyFor(host)`
  is the proxy that the environment gives (`https_proxy`, `http_proxy`,
  `all_proxy`, `no_proxy`), or else Windows' or macOS' own settings, scripts
  (PAC) and discovery (WPAD; `.Network~proxyDiscovery = .false` turns it off)
  too; or `.nil`. `probes/proxies/` tries real proxies,
  `probes/system-proxy/` real settings.
  Behind a SOCKS proxy, `srv = .TCPServerSocket~viaProxy(proxy [, peer [,
  connectTimeout]])` (`TLSServerSocket`'s with its options second) listens at
  the proxy, for one connection (`BIND`); `.UDPSocket~viaProxy(proxy [,
  connectTimeout])` and `.DTLSSocket~viaProxy(proxy, host, port [, options [,
  connectTimeout]])` send and receive datagrams through a SOCKS5 one
  (`UDP ASSOCIATE`).
- The DNS's other records: `.Network~lookup(name, type [, timeout])`, for
  `A`, `AAAA`, `CNAME`, `MX`, `NS`, `PTR` (also of an address), `SRV` and
  `TXT`, returns `DNSRecord` objects (`r~preference r~host` for an MX
  record; `r~text` for a TXT record's strings joined). Any other type
  by its number (`lookup(name, 257)` for CAA): the record's type is
  `TYPE257`, its data RFC 3597's `\# 4 C0000201`, its bytes `r~rdata`
  (every record has them; a name in them is written in full, however the
  server compressed it).
  The name servers are the system's (`/etc/resolv.conf`; Windows'
  interfaces'), asked by ooSockets itself over UDP, and TCP when the
  answer does not fit; `.Network~nameServers` returns them, and set to an
  Array of addresses (`"1.1.1.1"`, `"127.0.0.1 5353"`) makes `lookup` ask
  those instead (`.nil`: the system's again). `.Network~nameServerTimeout`
  (the seconds each server is waited for) and `nameServerAttempts` (the
  rounds) are resolv.conf's `timeout` and `attempts` unless set (`.nil`:
  those again). A name that does not exist: 48.3 `name not found`.
- `rxsock`, `socket.cls` and `streamsocket.cls` are untouched, and have no
  class name in common with `oosockets.cls` (theirs are `Socket`,
  `InetAddress`, `HostInfo` and `StreamSocket`): a program can require both.

### A protocol in a class of its own: THROW

The NOTREADY of a socket, as that of any stream, is raised one level: in
whatever called `lineIn` or `lineOut`. When that is a method of a class
that speaks the protocol, the program's `catch notready` does not see it,
and if the method does not trap it, it is lost there: `lineIn` returns
`""` and the method goes on. A CATCH clause that throws it on (`throw
propagate`, ooRexx r13541 and later) sends it past every level, up to the
program's CATCH; THROW also says what went wrong in the protocol itself,
and FINALLY closes the socket however it ended.

```rexx
s = .TCPSocket~new("mail.example.com", 25)
s~readTimeout = 30
do
  .MailServer~new(s)~check
  say "the server answers"
catch notready                              -- the connection failed, at any depth
  say "lost the connection:" s~description
catch c = user protocol                     -- the server said something else
  say "unexpected reply:" c~description
finally
  s~close                                   -- however it ended
end
::class MailServer
::method init
  expose s; use strict arg s
::method check
  self~ask("", "220")                       -- the greeting
  self~ask("QUIT", "221")
::method ask private                        -- sends a line (if any), reads the reply
  expose s; use strict arg line, code
  do
    if line \== "" then s~lineOut(line)
    reply = s~lineIn
  catch notready
    throw propagate                         -- on past check, to the program's CATCH
  end
  if \reply~startsWith(code) then
    throw user protocol description ("expected" code"; got" reply)
  return reply
::requires "oosockets.cls"
```

- Without the CATCH clause in `ask`, a server that closes the connection
  after its greeting would leave `reply` empty, and the program would
  hear only that the reply was not 221.
- What an internal routine raises is different: the CATCH clauses of the
  block that called it catch it already.
- A thrown condition that nothing catches ends the program with error
  4.901, its description in the message (`Program interrupted with USER
  PROTOCOL condition: expected 221; got 500 what?`).

## TLS

```rexx
s = .TLSSocket~new("www.example.com", 443)  -- the certificate is verified
s~lineOut("HEAD / HTTP/1.1")
s~lineOut("Host: www.example.com")
s~lineOut("Connection: close")
s~lineOut("")
say s~lineIn                                -- HTTP/1.1 200 OK
s~close
::requires "oosockets.cls"
```

- A `TLSSocket` is a `TCPSocket`: the same methods, the same NOTREADY.
  `.TLSSocket~new(host, port [, options [, connectTimeout]])`;
  `connectTimeout` covers the connection and the TLS handshake together.
- **The certificate is always verified**, and there is no way to turn
  that off. The operating system decides whether it is good: its trusted
  roots, its rules (macOS: `SecTrustEvaluateWithError`; Windows:
  `CertVerifyCertificateChainPolicy`; Linux: OpenSSL with the system's
  certificate store). A certificate that does not verify is a SYNTAX
  condition, 48.4: `TLS error: certificate has expired
  (expired.badssl.com, port 443)`. The common reasons read the same on
  the three systems (*certificate has expired*, *certificate does not
  match the host name*, *certificate is not trusted*); the system's own
  name and number follow in `condition("A")`.
- **A server with its own certificate** (a test server, a classroom
  one): trust that certificate explicitly. Then only the certificates
  trusted so count, the system's roots do not; OpenSSL checks them (with
  the host name), or on Windows Windows itself, with those as its only
  anchors:

  ```rexx
  opts = .TLSOptions~new~~trust("mySrvKeystore.p12", "123456")
  s = .TLSSocket~new("localhost", 9999, opts)
  ```

  `trust` takes PEM, DER, or a PKCS#12 keystore with its password, as
  Java's `keytool` makes them (see below). `minVersion`: `"1.2"` (the
  default) or `"1.3"`.
- **STARTTLS**: `s~startTLS([host [, options]])` turns a plain `TCPSocket`
  into a TLS one in place, for the protocols that start in clear (SMTP,
  IMAP, FTP). Bytes that arrived in clear before the handshake are
  refused (they would be taken as if they had come over TLS).
- `secure` (`.true` once TLS has started), `protocol` (`"TLSv1.3"`),
  `cipher` (both `""` until the handshake has been made). Cipher names
  are the TLS library's: for TLS 1.2, OpenSSL's `ECDHE-RSA-AES256-GCM-SHA384`
  is Windows' `TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384`; TLS 1.3's are the
  same on both (`TLS_AES_256_GCM_SHA384`).
- A peer that closes the connection without TLS's own closing message
  (`close_notify`), as many HTTP servers do, is taken as the end of the
  stream.
- **Revocation is not checked** (as in Java and .NET, by default). macOS
  checks it on its own, as best it can, and may refuse a revoked
  certificate; Linux and Windows do not.
- Underneath, OpenSSL does the TLS, kept up to date by the system: on
  Linux, the system's; on macOS, the OpenSSL of **Homebrew** (`brew
  install openssl`, or `openssl@3`) or **MacPorts** (`sudo port install
  openssl`), since macOS has none that fits and ooSockets ships none; on
  OpenBSD, whose own is LibreSSL, the package's (`pkg_add openssl`). Any
  OpenSSL from 3.0 on is taken if it has every function ooSockets calls
  (OpenSSL 4 too, and a later one without a new ooSockets); with several,
  the newest. `.TLSOptions~openSSLVersion` says which one it took. The
  library loads OpenSSL the first time TLS is used: without it the plain
  sockets work, and TLS raises `TLS error: OpenSSL 3 or later not found;
  install it with ...`. To use another OpenSSL, name its directory (the
  one with `libssl`) in the environment variable **`OOSOCKETS_OPENSSL`**;
  ooSockets then uses that one and no other.
- **On Windows**, TLS is Windows' own, **Schannel**, kept up to date by
  Windows Update: `TLSSocket`, `TLSServerSocket`, `startTLS` and
  `startTLSServer`. DTLS is OpenSSL's: the server (`DTLSServerSocket`),
  since Schannel's cannot be made to work, and the client (`DTLSSocket`),
  since Schannel's cannot send DTLS's closing message (`close_notify`)
  (`probes/schannel/`). The Windows zip has OpenSSL 3's DLLs
  (`libssl-3-x64.dll`, `libcrypto-3-x64.dll`; a later OpenSSL's, with its
  number, are taken too), loaded only when DTLS (or
  `OOSOCKETS_TLS`, below) needs them: keep them next to `oosockets.dll`.
  Without them everything else works, certificate files included (Windows
  reads them itself), the DTLS server raises `TLS error: OpenSSL 3 or
  later not found; ...`, and the DTLS client is Schannel's: it works, but a server is
  not told when it closes, and it cannot present a certificate of the
  client's own (a `DTLSSocket` made with one raises the same error). `OOSOCKETS_OPENSSL` names another OpenSSL's
  directory, as elsewhere (a newer one, say, with a fix not yet in the
  zip). The environment variable **`OOSOCKETS_TLS`** set to `openssl`
  makes Windows use OpenSSL for everything, and set to `schannel`, Schannel
  for everything it can (the DTLS client too); Windows still decides trust.
  One difference: over TLS
  1.2, Schannel shows the server's certificate only once the handshake is
  over, so a server whose certificate is refused sees its handshake made
  and then the refusal (an alert); nothing is ever sent to it. A Schannel
  server needs its private key in the user's key store while its
  credentials are made: it is put there under a name `oosockets-<process
  id>-<random>` and deleted right after; one left by a process killed in
  between is deleted by the next ooSockets server. A Schannel
  client that has a certificate of its own has its key there in the
  same way, until its handshake is over.

### A TLS server

```rexx
opts = .TLSOptions~new~~certificate("mySrvKeystore.p12", "123456")
srv = .TLSServerSocket~new(9999, opts)
do forever
  .Session~new(srv~accept)~start("serve")   -- each client in its own activity
end
::class Session
::method init
  expose s; use strict arg s
::method serve
  expose s
  s~readTimeout = 30
  signal on notready                        -- the client went away, or failed TLS
  do forever
    line = s~lineIn
    if line = "bye" then leave
    s~lineOut("You said:" line)
  end
notready:
  s~close
::requires "oosockets.cls"
```

- `.TLSServerSocket~new(port, options [, address [, backlog]])`, as
  `TCPServerSocket`; `options` must have the server's certificate and key:
  `certificate(file [, password])`, a PKCS#12 keystore (as keytool makes
  them) or PEM with both. A file that cannot be used (no key, the wrong
  password, a key that is not the certificate's) is a SYNTAX condition,
  48.4, at `certificate`.
- `accept` returns a `TLSSocket` at once. **Its TLS handshake happens on
  its first read or write**, in the activity that serves it (as Java's
  `SSLServerSocket` does). So a client that fails the handshake — a
  browser that does not trust a self-signed certificate, a port scanner,
  `telnet` — does not stop the server: that socket gets NOTREADY, its
  `description` says why (`ERROR:TLS handshake failed: tlsv1 alert
  unknown ca`), and the usual `signal on notready` closes it. A client
  that connects and says nothing waits only in its own activity, for
  `readTimeout` at most.
- **STARTTLS, the server's side**: `s~startTLSServer(options)` on an
  accepted plain `TCPSocket`, after the protocol's own command (SMTP's
  `STARTTLS`): the handshake is made then, and failing it is a SYNTAX
  condition, 48.4, as for `startTLS`.

### Client certificates (mutual TLS), and whom a connection is with

```rexx
-- the server asks its clients for a certificate, and reads it
opts = .TLSOptions~new~~certificate("server.p12", "secret")~~trust("clients-ca.pem")
opts~clientCertificate = "require"          -- or "request": a client may have none
srv = .TLSServerSocket~new(9999, opts)
c = srv~accept
who = c~peerCertificate                     -- the handshake is made here
say who~subject                             -- CN=Ada,O=Example,C=AT

-- a client presents its own
opts = .TLSOptions~new~~trust("server-ca.pem")~~certificate("ada.p12", "secret")
s = .TLSSocket~new("server.example.org", 9999, opts)
say s~peerCertificate~notAfter              -- 2027-03-01T12:00:00.000000
::requires "oosockets.cls"
```

- One `TLSOptions` says the same for whichever end uses it: `trust`, whose
  certificates this end takes (the server's, for a client; its clients',
  for a server that asks for them); `certificate`, this end's own (a
  server's always; a client's, for a server that asks).
- `clientCertificate` is `"none"` (the default), `"request"` or
  `"require"`. A server that asks must `trust` its clients' certificates
  or their authority: without, it is not made (SYNTAX 88.938); the
  system's trusted certificates, the public authorities' and another set
  on every system, are not used for clients. A certificate a client
  presents is always verified; one that is not good
  fails the handshake, and so does none with `"require"`. The server's
  side reads the same on every system: `ERROR:TLS handshake failed: the
  client sent no certificate`, `... certificate is not trusted`, `...
  certificate is not for a TLS client`. With TLS 1.3 the client learns of
  it only after its own handshake: its `TLSSocket` is made, and its first
  read raises NOTREADY.
- `peerCertificate` returns a `Certificate`, or `.nil` (no TLS; the other
  end presented none): `subject` and `issuer` (as RFC 4514 writes them:
  `CN=www.example.org,O=Example,C=AT`), `notBefore` and `notAfter`
  (`.DateTime`, UTC), `names` (the DNS names and addresses it is for),
  `serial`, `fingerprint` (SHA-256, 64 hexadecimal digits), `pem`, `der`.
  `peerCertificates` returns it and the others the peer sent. On an
  accepted socket whose handshake has not been made, `peerCertificate`
  makes it, and so do `protocol` and `cipher`. The fields are read by `oosockets.cls` itself, so they read
  the same whichever TLS made the connection. `.Certificate~new(data)`
  reads one from a file's contents (PEM or DER).
- A server that asks names the certificates it trusts, and its client
  reads the names with `acceptedIssuers` (an array, in the form of
  `subject`): which of its certificates will do. Windows' own TLS decides
  the list itself (none, or the machine's roots where its
  `SendTrustedIssuerList` is 1), and gives a client only a TLS 1.2
  server's names (`probes/issuers/`); with `OOSOCKETS_TLS=openssl` Windows
  is as the others.
- `TLSOptions~pin(fingerprint)`: a client takes a server only if its
  certificate has that fingerprint, besides verifying it as ever; any of
  several pinned will do. A server does not pin: it trusts its clients'
  certificates themselves.
- The same for DTLS (`DTLSSocket`, `DTLSServerSocket`).

### Several names on one port (SNI), and the application protocol (ALPN)

```rexx
-- a server with a certificate for each of its names, speaking HTTP/2 and 1.1
opts = .TLSOptions~new~~certificate("www.example.org.p12", "secret")
opts~certificate("mail.example.org.p12", "secret")
opts~protocols = .array~of("h2", "http/1.1")
srv = .TLSServerSocket~new(443, opts)
c = srv~accept
say c~serverName c~applicationProtocol      -- mail.example.org h2

-- a client says which protocols it speaks
opts = .TLSOptions~new
opts~protocols = .array~of("h2", "http/1.1")
s = .TLSSocket~new("www.example.org", 443, opts)
say s~applicationProtocol                    -- h2
::requires "oosockets.cls"
```

- `certificate(file [, password [, names]])` may be called several times
  for a server: each client gets the certificate for the name it asked for
  (SNI), by default the DNS names among the certificate's own alternative
  names (`*.example.org` is any one label before `example.org`); the first
  one when none is for that name, or the client asked for none (it
  connected to an address). `serverName` says which name; a client reads
  the name it sent. A client may have several too: it presents the first
  whose chain has an authority the server names (acceptedIssuers), the
  first given otherwise (and with Windows' own TLS and TLS 1.3, which
  shows a client no names).
- `protocols` (ALPN, RFC 7301): the server chooses the first of its own the
  client offers; `applicationProtocol` reads it on both ends, `""` when
  either end offered none. None in common fails the handshake on both ends:
  `TLS error: handshake failed: no application protocol in common`. DTLS
  takes them as TLS does (DTLSSocket, DTLSServerSocket: `webrtc`, ...).
- Windows' own TLS chooses as OpenSSL does: ooSockets reads the client's
  hello itself, picks the certificate and the protocol, and gives Schannel
  only those.

### A certificate for a test server

`Certificate~selfSigned` makes one, for `localhost`, `127.0.0.1` and
`::1` unless told other names, and writes it with its private key to a
file. The certificate alone is what the clients trust:

```rexx
.file~writeChars("server-cert.pem", .Certificate~selfSigned("server.pem")~pem)

::requires "oosockets.cls"
```

It is for trying things out. For anything more, the chapter in ooRexx's
*Extensions Library Reference* has a section, *Making Certificates and
Keystores with openssl and keytool* (its source:
`doc/rexxextensions/en-US/socketscls.xml`): certificates, keystores, the
conversions between them, and an authority of one's own.

### The same, with Java's keytool

Rules for certificates keep tightening, so this says what worked and
when. **On 26/10/2026** this line, with keytool from OpenJDK 21.0.12,

```sh
keytool -genkeypair -alias mysrv -keyalg RSA -dname "CN=localhost" \
        -ext "SAN=dns:localhost,ip:127.0.0.1,ip:::1" -ext EKU=serverAuth \
        -validity 825 -keystore mySrvKeystore.p12 -storepass 123456
```

made a keystore (PKCS#12, RSA 3072, SHA-384) that ooSockets accepted as
the server's certificate and, trusted explicitly (`.TLSOptions~new~~trust(
"mySrvKeystore.p12", "123456")`), on the client, for `localhost` and
`127.0.0.1` (Ubuntu 24.04, OpenSSL 3.0.13). The tests do the same on
Linux, macOS 15 and Windows Server 2022 with a keystore made the same way
(`tests/certs/keytool.p12`, longer-lived). Java's own `SSLSocket`
samples worked with such a keystore as `keyStore` and as `trustStore`
(25/10/2026, without `EKU` and `-validity`). What each part is for:

- `SAN=...`: the names the certificate is good for. Clients check the
  host name only against these (not against `CN`), so without them no
  verifying client accepts it.
- `EKU=serverAuth` and at most 825 days: ooSockets does not need them
  (a certificate trusted explicitly is checked by OpenSSL, which does not
  ask for them), but macOS's own clients refuse a certificate without
  them even when told to trust it (measured, `probes/macos-tls/`).
- `.p12`: keytool has made PKCS#12 by default since Java 9. An old JKS
  keystore can be converted: `keytool -importkeystore -srckeystore
  old.jks -destkeystore new.p12 -deststoretype pkcs12`. Its certificate
  may still be refused (expired, RSA 1024, SHA-1, no SAN).

## UDP

A `UDPSocket` is not a stream: each `send` is one datagram, which
arrives whole or not at all, and `receive` returns the next one with who
sent it.

```rexx
s = .UDPSocket~new(5000)                  -- every address, IPv6 and IPv4
loop
  d = s~receive                           -- waits; returns a .Datagram
  say "From" d~address":"d~port":" d~data
  s~send(d~data~upper, d~address, d~port) -- the answer, to its sender
end
::requires "oosockets.cls"
```

```rexx
c = .UDPSocket~new                        -- a port the system chooses
c~receiveTimeout = 2
c~send("hello", "localhost", 5000)
d = c~receive
if d == .nil then say "No answer in 2 seconds"
             else say d                   -- HELLO (a Datagram's string is its data)
::requires "oosockets.cls"
```

- `.UDPSocket~new([port [, address]])`: without a port (or with 0),
  one the system chooses (`localPort`); without an address, every
  address, IPv6 and IPv4 (IPv4 senders read as `127.0.0.1`, not
  `::ffff:127.0.0.1`).
- With a name, the socket is on every address of the name, on one port,
  as a `TCPServerSocket` (`.UDPSocket~new(5000, "localhost")`: `::1` and
  `127.0.0.1`; a socket on `::1` alone would lose what is sent over IPv4
  without a word). It behaves as one socket: `receive`, `peek`,
  `available`, `readable` and `select` look at all its addresses
  (`localAddresses`), a `Datagram` says which one it came to
  (`d~localAddress`), and an answer to it leaves from that address, so
  that the sender gets it from where it sent to. `connect` uses the
  address of the peer's family, and the others receive nothing until
  `disconnect`. A `MulticastSocket` and a `DTLSServerSocket` made with a
  name are on every address of it too.
- `send(data, host, port)`: one datagram. The host, a name or an
  address, is resolved on every send (a name's answer is used again for
  a second); a name with IPv4 and IPv6 addresses
  (`localhost`) is sent to over IPv4 when the socket can (as Java does by
  default: UDP cannot try the next address, as TCP does, when nobody
  answers). Up to 65,507 bytes over IPv4 (65,527 over IPv6); more is an
  error, `message too long` (Solaris and illumos take 40 bytes less,
  65,487, from every socket but one created for an IPv4 address). Nothing
  says whether a datagram arrived.
- `receive` returns a `Datagram` (`data`, `address`, `port`,
  `localAddress`); a datagram
  is never truncated. With a `receiveTimeout` (seconds, `.nil` by
  default) that expires, `receive` returns `.nil`.
- `connect(host, port)`: from then on `send(data)` goes there and only
  its datagrams are received (`remoteAddress`, `remotePort`). A datagram
  sent to a port where nobody listens can then make the next `receive`
  fail with `connection refused`; without `connect`, nothing is said, on
  the three systems (Windows would say it, and ooSockets asks it not to).
- `broadcast = .true` allows sending to broadcast addresses.
- Every error is a SYNTAX condition, **48.3**: `Socket error: unknown
  host (no-such-host.invalid, port 5000)`. There is no NOTREADY: there
  is no stream, and no connection to lose.
- `close` from another activity ends a `receive` waiting there (48.3,
  `the UDP socket is closed`).

### Raw sockets

A `RawSocket` is a `UDPSocket` without ports, for the packets of one
protocol of IP: ICMP, IGMP or any other by its number. Most systems give it
to an administrator only.

```rexx
s = .RawSocket~new("ICMP")
s~receiveTimeout = 3
s~send("0800 0000 1234 0001"x || "hello", "example.com")   -- as ping does
d = s~receive                             -- any ICMP packet that arrives
if d \== .nil then say d~address d~hopLimit d~data~c2x
::requires "oosockets.cls"
```

- `.RawSocket~new(protocol [, family])`: `"ICMP"`, `"ICMPV6"`, `"IGMP"`,
  `"TCP"`, `"UDP"` or a number; `"IPv4"` or `"IPv6"`.
- `headerIncluded = .true`: the program writes the IP header. What a system
  cannot send as it is written is an error that names it.
- `d~header` is the IPv4 header (`""` over IPv6), `d~hopLimit` the hop limit.
- `"TCP"` and `"UDP"`: it receives the packets that arrive, those of other
  programs too, each once and whole, on every system. Where the system gives
  a raw socket none of them, they are captured (`src/capture.h`).

### Multicast

A `MulticastSocket` is a `UDPSocket` that joins groups: what anyone sends
to a group reaches every member. Its port may be shared: several programs
on one machine can be members on the same port.

```rexx
m = .MulticastSocket~new(5000)
m~joinGroup("239.1.2.3")                  -- IPv4; "ff15::1234" for IPv6
loop
  d = m~receive                           -- what anyone sent to the group
  say d~address":" d~data
end
::requires "oosockets.cls"
```

```rexx
s = .MulticastSocket~new
s~send("hello, everybody", "239.1.2.3", 5000)
::requires "oosockets.cls"
```

- `joinGroup(group [, interface])`, `leaveGroup(group [, interface])`:
  group is an IPv4 address from 224.0.0.0 to 239.255.255.255 (239.x.x.x
  for a group of one's own) or an IPv6 one starting with `ff`; interface
  is the network interface to receive on, by name (`eth0`, `en0`), index
  or one of its addresses (`192.168.1.10`; `127.0.0.1` is the loopback);
  without it, the system chooses.
- `timeToLive` (1, the default, keeps the datagrams in the local network),
  `loopback` (`.true`, the default: members on the sender's machine get
  them too; on Windows it is the receiving socket's setting that counts),
  `networkInterface` (the interface the datagrams to a group leave from;
  `""`, the system's choice).
- A member gets the datagrams of the groups it joined, and those sent to
  its port alone; a datagram sent to a shared port alone (not to a group)
  reaches only one of the sockets on it.
- One socket, without an address, takes IPv4 and IPv6 groups, on the three
  systems (macOS cannot send to an IPv4 group from such a socket: there,
  ooSockets sends through a second socket, IPv4, on the same port; on
  NetBSD, which would also give a member the groups the other sockets on
  its port joined, it is two sockets from the start, IPv6 and IPv4, and
  ooSockets drops what was sent to a group the member did not join).

### DTLS

A `DTLSSocket` is TLS over UDP: datagrams, encrypted, between two ends that
have made a handshake, as a `TLSSocket` does over TCP. A `DTLSServerSocket`
serves any number of clients on one UDP port.

```rexx
opts = .TLSOptions~new~~certificate("server.p12", "secret")
srv = .DTLSServerSocket~new(4433, opts)
loop
  c = srv~accept                          -- a client; the handshake ends on first use
  d = c~receive
  c~send(d~data~upper)
  c~close                                 -- tells the client (close_notify)
end
::requires "oosockets.cls"
```

```rexx
s = .DTLSSocket~new("localhost", 4433, .TLSOptions~new~~trust("server.p12", "secret"), 10)
s~send("hello")
say s~receive                             -- HELLO
s~close
::requires "oosockets.cls"
```

- `.DTLSSocket~new(host, port [, options [, connectTimeout]])`: the
  handshake, with the server's certificate checked as for `TLSSocket` (the
  system decides, unless `options` trust certificates explicitly).
  `connectTimeout`, in seconds, bounds it: DTLS sends its messages again
  when they are lost, so without one a server that never answers makes
  `new` wait about a minute.
- `send(data)`: one datagram, up to 16,384 bytes (16,383 with DTLS 1.3:
  OpenSSL 4.1 refuses a full one). `receive` returns a
  `Datagram` (`.nil` when `receiveTimeout` expires). Datagrams may be lost
  or arrive in another order, as with UDP; DTLS protects them, it does not
  deliver them.
- `.DTLSServerSocket~new(port, options [, address])`: `options` with the
  server's certificate. Each new client is first sent a cookie to send
  back, so that a forged address costs the server no memory; `accept`
  returns it then (`.nil` after `acceptTimeout`), and **its handshake ends
  on its first `receive` or `send`**, in the activity that serves it, as
  with `TLSServerSocket`. A client that fails the handshake makes that
  `receive` or `send` raise a SYNTAX condition, 48.4 (`TLS error:
  handshake failed: tlsv1 alert unknown ca (127.0.0.1, port 50123)`), and
  the server goes on. The server answers handshakes while something waits
  on it: `accept`, or a `receive` or `send` on one of its clients.
- `peek`, as `receive`, but the datagram stays for the next `receive`.
- `protocol` (`DTLSv1.2`, or `DTLSv1.3` where OpenSSL has it on both ends:
  4.1 and later), `cipher`. `minVersion "1.3"` where the OpenSSL taken has no
  DTLS 1.3 is 48.4 (`DTLS 1.3 is not supported (OpenSSL 3.0.13)`), for a
  client and a server. A server speaks either version, as each client can.
- Every error is a SYNTAX condition, 48.4: `TLS error: certificate has
  expired (localhost, port 4433)`; once the peer has closed, `receive`
  raises `TLS error: the peer closed the connection (localhost, port
  4433)`.

## Building

ooRexx builds and installs `oosockets` and `oosockets.cls` itself (main/trunk
r13722 and later). What follows builds this working copy apart, against an
installed ooRexx, to try a change.

Needs CMake, a C++11 compiler, an installed ooRexx 5.x (main/trunk r14501
or later, the newest it has been verified on: `scripts/oorexx-version.sh`;
`scripts/get-oorexx.sh trunk <name> <dir>` builds main/trunk's newest
revision from SourceForge's SVN, or `OOREXX_REV`'s, as the CI does: each
run names the revisions it used), and nothing else: not OpenSSL,
which the library neither links nor needs to build (it has its own
declarations of what it calls, `src/ossl_decl.h`, and loads OpenSSL when
it is first needed, `src/ossl.h`). 64 and 32 bit.

```sh
cmake -S . -B build -DOOREXX_HOME=/usr/local     # where include/oorexxapi.h is
cmake --build build --config Release
```

`build/` (on Windows, `build/Release/`) then holds the native library
(`liboosockets.so`, `liboosockets.dylib` or `oosockets.dll`) and
`oosockets.cls`. A program needs that directory on `REXX_PATH` and on the
library path (`LD_LIBRARY_PATH`, `DYLD_LIBRARY_PATH`, `PATH`).

## Tests

```sh
scripts/test.sh            # fetches ooRexxUnit the first time
```

The tests use ooRexxUnit, ooRexx's own test framework, from ooRexx's test
suite: test/trunk's newest revision, or `OOREXX_TEST_REV`'s
(`scripts/oorexx-version.sh`). The TLS tests use
the certificates in `tests/certs/` (made by `scripts/make-test-certs.sh`);
those that need real servers (badssl.com) run only with
`OOSOCKETS_ONLINE=1`, as the CI does.

## Reference

`doc/` holds the reference of every class, method and attribute: a
chapter for ooRexx's *Rexx Extensions Library Reference*, in the style of
that book, with its syntax diagrams (`doc/README.md` says how to build
it).

## Licence

[Common Public License 1.0](LICENSE), the licence of ooRexx, so that the
classes can become part of ooRexx.
