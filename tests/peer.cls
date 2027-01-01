/* The other end, for the tests: a TCPServerSocket on 127.0.0.1 (or ::1) and
   a free port, whose behaviours run in another activity:
     peer = .Peer~new
     msg = peer~start("echo")      -- the peer accepts and echoes lines
     s = oo:TCPSocket~new("127.0.0.1", peer~port)
     ...
     msg~result                    -- waits for the peer; its result      */

::requires "oosockets.cls" namespace oo

::class Peer public

::method init unguarded
  expose srv
  use strict arg address = "127.0.0.1"
  srv = .TCPServerSocket~new(0, address)

::method port unguarded
  expose srv
  return srv~localPort

::method server unguarded
  expose srv
  return srv

::method close unguarded
  expose srv closing
  closing = .true
  srv~close

-- The connection a client made; .nil, quietly, when the test closed the
-- server before one came (what the test meant: no traceback from this
-- activity in the log).
::method accepted unguarded private
  expose srv closing
  do
    return srv~accept
  catch syntax, user Sockets.Error
    if var("closing") then return .nil
    raise propagate
  end

-- Echoes lines until "bye" or the end; returns the lines it got.
::method echo unguarded
  expose srv
  c = self~accepted
  if c == .nil then return .nil
  got = .array~new
  loop
    line = c~lineIn
    got~append(line)
    if line == "bye" then leave
    c~lineOut(line)
  catch notready
  finally
    c~close
  end
  return got

-- Sends the bytes as they are, then closes.
::method send unguarded
  expose srv
  use strict arg bytes
  c = self~accepted
  if c == .nil then return .nil
  do
    c~charOut(bytes)
  finally
    c~close
  end
  return 0

-- Reads everything until the client closes or shuts down its output;
-- then sends back, if asked, and closes. Returns what it read.
::method collect unguarded
  expose srv
  use strict arg reply = .nil
  c = self~accepted
  if c == .nil then return .nil
  data = .mutableBuffer~new
  do
    loop
      data~append(c~read)
    catch notready
    end
    if reply \== .nil then c~charOut(reply)
  finally
    c~close
  end
  return data~string

-- Accepts, waits for the given seconds without sending, then sends a
-- line and waits for the client to close.
::method silentThenLine unguarded
  expose srv
  use strict arg seconds, line
  c = self~accepted
  if c == .nil then return .nil
  do
    call sysSleep seconds
    c~lineOut(line)
    do
      c~lineIn
    catch notready
    end
  finally
    c~close
  end
  return 0

-- Reads lines until none arrives for the given seconds (or the client
-- closes); returns them, as an array, and closes.
::method linesWithin unguarded
  expose srv
  use strict arg seconds
  c = self~accepted
  if c == .nil then return .nil
  got = .array~new
  do
    c~readTimeout = seconds
    loop
      got~append(c~lineIn)
    catch notready
    end
  finally
    c~close
  end
  return got

-- Sends its first argument as a line, then answers each line it reads
-- with the next argument, until there are none left; then waits for the
-- client to close.
::method dialogue unguarded
  expose srv
  lines = arg(1, "A")
  c = self~accepted
  if c == .nil then return .nil
  do
    c~readTimeout = 10
    c~lineOut(lines[1])
    loop i = 2 to lines~items
      c~lineIn
      c~lineOut(lines[i])
    end
    c~read
  catch notready
  finally
    c~close
  end
  return 0

-- Accepts and closes at once.
::method acceptAndClose unguarded
  expose srv
  c = self~accepted
  if c == .nil then return .nil
  c~close
  return 0

/* ---- TLS: the server's side (TCPSocket~startTLSServer) ---------------------- */

-- Accepts, makes the TLS handshake with the certificate in file (in
-- tests/certs/), and echoes lines until "bye" or the end. Returns the lines
-- it got; or, if the handshake fails, the message.
::method tlsEcho unguarded
  expose srv
  use strict arg file = "server.pem", password = "test"
  c = self~accepted
  if c == .nil then return .nil
  do
    c~readTimeout = 10
    do
      c~startTLSServer(serverOptions(file, password))
    catch e = syntax, user Sockets.Error
      return textOf(e)
    end
    got = .array~new
    loop
      line = c~lineIn
      got~append(line)
      if line == "bye" then leave
      c~lineOut(line)
    catch notready
    end
    return got
  finally
    c~close
  end

-- Accepts, makes the TLS handshake, sends the bytes and closes.
::method tlsSend unguarded
  expose srv
  use strict arg bytes, file = "server.pem", password = "test"
  c = self~accepted
  if c == .nil then return .nil
  do
    c~readTimeout = 10
    c~startTLSServer(serverOptions(file, password))
    c~charOut(bytes)
  finally
    c~close
  end
  return 0

-- Accepts, makes the TLS handshake, reads everything until the client
-- shuts down its output, then sends back how many bytes it read, and
-- closes. Returns what it read.
::method tlsCollect unguarded
  expose srv
  c = self~accepted
  if c == .nil then return .nil
  data = .mutableBuffer~new
  do
    c~readTimeout = 20
    c~startTLSServer(serverOptions("server.pem"))
    loop
      data~append(c~read)
    catch notready
    end
    c~lineOut(data~length)
  finally
    c~close
  end
  return data~string

-- A server that speaks in clear and then starts TLS when asked, as SMTP:
-- "220 ready"; waits for "STARTTLS"; "220 go ahead"; the handshake; then
-- echoes one line, and closes.
::method startTLSEcho unguarded
  expose srv
  c = self~accepted
  if c == .nil then return .nil
  do
    c~readTimeout = 10
    c~lineOut("220 ready")
    if c~lineIn \== "STARTTLS" then return "no STARTTLS"
    c~lineOut("220 go ahead")
    c~startTLSServer(serverOptions("server.pem"))
    c~lineOut(c~lineIn)
  finally
    c~close
  end
  return 0

-- Sends two lines in one write (as an attacker injecting a command after
-- the server's reply would), then waits for the client to go away.
::method twoLinesAtOnce unguarded
  expose srv
  c = self~accepted
  if c == .nil then return .nil
  do
    c~readTimeout = 10
    c~charOut("220 ready" || "0d0a"x || "INJECTED" || "0d0a"x)
    do
      c~read
    catch notready
    end
  finally
    c~close
  end
  return 0


-- Whether TLS can be used here, and DTLS: the TLS and DTLS classes need
-- OpenSSL 3 or later (on Windows only DTLS's server does: TLS is Schannel's), which
-- ooRexx neither ships nor requires. Where it is missing, the groups and
-- tests that need it add or check nothing, so that ooRexx's test suite does
-- not fail on a machine without OpenSSL (that oosockets.cls says what is
-- missing is scripts/no-openssl.rex's to check). ooSockets' own run.rex
-- sets .local~oosockets.tests.strict: nothing is left out then.
-- A name with several addresses, for the tests of sockets made with a
-- name: "localhost" (::1 and 127.0.0.1 where there is IPv6), or what
-- OOSOCKETS_TEST_NAME says: on a machine without IPv6, a name that
-- /etc/hosts gives 127.0.0.1 and 127.0.0.2 ("127.0.0.1 multi", "127.0.0.2
-- multi"). With one address the tests still pass, and check less.
::routine severalName public
  name = value("OOSOCKETS_TEST_NAME", , "ENVIRONMENT")
  if name == "" then name = "localhost"
  return name

-- The addresses a socket on every address is tested with (P26): 127.0.0.1;
-- ::1 and 127.0.0.2 where this machine has them (127.0.0.2: Linux, and
-- where the workflows add it); and the machine's own addresses, but not
-- those of a link alone. Windows receives on 127.0.0.2 but will not send
-- from it (WSAEINVAL: measured, P26), so not there. Only those where two
-- sockets of this machine reach each other (usableHere), and where a socket
-- on every address answers a client from them (everyAddressAnswers): on
-- P.O.'s Mac a loopback alias that some software adds gets the datagram,
-- but the answer is lost (Rony's A, 15/12/2026, until his probe C says
-- more). 127.0.0.1 is always tested. Those left out, and why, are kept for
-- the tests' output (everyAddressLeftOut). Found once, then kept.
::routine everyAddressHere public
  if .local~hasEntry("OOSOCKETS.TESTS.EVERYADDRESS") then
    return .local["OOSOCKETS.TESTS.EVERYADDRESS"]~copy
  list = .array~of("127.0.0.1")
  out = .array~new
  parse source system .
  candidates = .array~of("::1")
  if system~upper~left(7) \== "WINDOWS" then candidates~append("127.0.0.2")
  do a over oo:Network~localAddresses
    if candidates~hasItem(a) | a == "127.0.0.1" then iterate
    if a~pos("%") > 0 | a~left(4)~lower == "fe80" | a~left(8) == "169.254." then iterate
    candidates~append(a)
  end
  do a over candidates
    why = usableHere(a)
    if why == "absent" then do
      if a == "::1" | a == "127.0.0.2" then iterate   -- where this machine has not them
      why = "no socket can be bound to it"
    end
    if why == "" then why = everyAddressAnswers(a)
    if why == "" then list~append(a)
    else out~append(a":" why)
  end
  .local["OOSOCKETS.TESTS.EVERYADDRESS"] = list
  .local["OOSOCKETS.TESTS.LEFTOUT"] = out
  return list~copy

-- Whether address, one of everyAddressHere's, is still usable, asked when
-- nothing came to it: an IPv6 temporary address may end while the tests run
-- (Jenkins, Ubuntu 26, 27/12/2026). If not, that is said, and it is taken out.
::routine stillHere public
  use strict arg address
  why = usableHere(address)
  if why == "" then return .true
  if why == "absent" then why = "no socket can be bound to it"
  say "  (left out:" address "was usable when the tests began, and is no longer:" why")"
  .local["OOSOCKETS.TESTS.EVERYADDRESS"]~removeItem(address)
  .local~remove("OOSOCKETS.TESTS.EVERYPAIR")
  return .false

-- Pairs to test that a socket on every address answers from the address a
-- datagram reached, not from the one routing would choose (Rony's B,
-- 15/12/2026): each address of everyAddressHere but the loopback ones, with
-- the loopback address of its family (127.0.0.1, ::1) to send from. macOS
-- ignores a source given with a mapped IPV6_PKTINFO when routing would
-- choose another (probe 3, 15/12/2026: from 127.0.0.1 to 127.0.0.2, the
-- answer came from 127.0.0.1). Windows, as it comes, sends nothing from a
-- loopback address to another, nor from an address of one network to one of
-- another (WSAENETUNREACH: measured, 15/12/2026; its strong host model), so
-- there only the pairs where a datagram does arrive, from any of its
-- addresses: none, unless its interfaces have weakhostsend and
-- weakhostreceive enabled (netsh; Rony, 16/12/2026: the CI does it).
-- Elsewhere too a system may refuse to send from the loopback address to
-- one of its own (Jenkins, 26/12/2026; measured with plain sockets,
-- probes/client-elsewhere on branch client-elsewhere-probe): NetBSD, from
-- ::1 to any global address, EHOSTUNREACH; macOS, to the address of a
-- second interface on the same network, EADDRNOTAVAIL. The client is then
-- on the first other address of the machine that can send there; where
-- there is none, the pair is left out, with why (everyPairLeftOut). An
-- Array of Arrays (to, from). Found once, then kept.
::routine everyAddressPairs public
  if .local~hasEntry("OOSOCKETS.TESTS.EVERYPAIR") then
    return .local["OOSOCKETS.TESTS.EVERYPAIR"]
  all = everyAddressHere()
  pairs = .array~new
  out = .array~new
  parse source system .
  windows = system~upper~left(7) == "WINDOWS"
  do a over all
    if a == "127.0.0.1" | a == "::1" then iterate
    if windows then do
      do b over all
        if b == a | (b~pos(":") > 0) \== (a~pos(":") > 0) then iterate
        if whyNotReached(a, b) == "" then pairs~append(.array~of(a, b))
      end
    end
    else do
      loopback = "127.0.0.1"
      if a~pos(":") > 0 then loopback = "::1"
      if \all~hasItem(loopback) then iterate
      from = .array~of(loopback)
      do b over all
        if b \== a, b \== loopback, (b~pos(":") > 0) == (a~pos(":") > 0) then from~append(b)
      end
      first = ""
      do b over from
        why = whyNotReached(a, b)
        if why == "" then do
          pairs~append(.array~of(a, b))
          leave
        end
        if first == "" then first = b "to" a":" why
      end
      if why \== "" then out~append(first)
    end
  end
  .local["OOSOCKETS.TESTS.EVERYPAIR"] = pairs
  .local["OOSOCKETS.TESTS.PAIRSLEFTOUT"] = out
  return pairs

-- The pairs everyAddressPairs left out, each with why ("from to to: why");
-- none on Windows, where most are.
::routine everyPairLeftOut public
  call everyAddressPairs
  return .local["OOSOCKETS.TESTS.PAIRSLEFTOUT"]~copy

-- "" if a datagram from a socket bound to from gets to one bound to to,
-- and its answer back, else why not. Neither is a socket on every address,
-- which is what the tests test.
::routine whyNotReached
  use strict arg to, from
  u = .nil; c = .nil
  do
    u = oo:UDPSocket~new(0, to)
    u~receiveTimeout = 0.5
    c = oo:UDPSocket~new(0, from)
    c~receiveTimeout = 0.5
    c~send("here?", to, u~localPort)
    if u~receive == .nil then return "sent, but nothing came"
    u~send("yes", from, c~localPort)
    if c~receive == .nil then return "it came, but the answer did not come back"
    return ""
  catch c2 = syntax, user Sockets.Error
    return textOf(c2)
  finally
    if u \== .nil then u~close
    if c \== .nil then c~close
  end

-- The addresses everyAddressHere left out, each with why ("address: why").
::routine everyAddressLeftOut public
  call everyAddressHere
  return .local["OOSOCKETS.TESTS.LEFTOUT"]~copy

-- Whether two sockets of this machine reach each other at address: one
-- bound to it, the other a client connected to it, a datagram each way:
-- "" if they do, "absent" if no socket can be bound to it, else why not. A
-- datagram a socket sends to itself is not enough: P.O.'s Mac (Jenkins,
-- macOS 15 Intel, 13/12/2026, probes/macos-every-address/ on branch
-- macos-every-address-probe) delivers those on every address, and nothing
-- between two sockets but over loopback (its firewall); a Mac also has
-- addresses it lists and binds to that receive nothing (deprecated
-- temporary IPv6 ones; Jenkins, r13888).
::routine usableHere
  use strict arg address
  u = .nil; c = .nil
  do
    do
      u = oo:UDPSocket~new(0, address)
    catch syntax, user Sockets.Error
      return "absent"
    end
    u~receiveTimeout = 1
    c = oo:UDPSocket~new
    c~receiveTimeout = 1
    c~connect(address, u~localPort)
    c~send("here?")
    d = u~receive
    if d == .nil then return "a socket bound to it gets nothing from another socket"
    u~send("yes", d~address, d~port)
    if c~receive == .nil then return "a socket bound to it answers, but the answer does not come back"
    return ""
  catch c2 = syntax, user Sockets.Error
    return textOf(c2)
  finally
    if u \== .nil then u~close
    if c \== .nil then c~close
  end

-- Whether a socket on every address answers a client of address from it:
-- "" if it does, else why not. The client is not connected, so that an
-- answer from another address is seen too.
::routine everyAddressAnswers
  use strict arg address
  u = .nil; c = .nil
  do
    u = oo:UDPSocket~new
    u~receiveTimeout = 1
    c = oo:UDPSocket~new
    c~receiveTimeout = 1
    c~send("here?", address, u~localPort)
    d = u~receive
    if d == .nil then return "a socket on every address gets nothing"
    u~send("yes", d~address, d~port)
    r = c~receive
    if r == .nil then return "a socket on every address gets the datagram, but its answer does not come back"
    if r~address \== address then return "a socket on every address answers from" r~address
    return ""
  catch c2 = syntax, user Sockets.Error
    return textOf(c2)
  finally
    if u \== .nil then u~close
    if c \== .nil then c~close
  end

-- Whether this build reads the tests' switches (OOSOCKETS_TEST_*: the
-- repository's builds; not ooRexx's, where the tests that need one are
-- left out: Rony's F1, 13/12/2026).
::routine testSwitches public external "LIBRARY oosockets oosockets_test_switches"

::routine tlsAvailable public
  return available("TLS")

::routine dtlsAvailable public
  return available("DTLS")

::routine available
  use strict arg what
  if .local~hasEntry("OOSOCKETS.TESTS.STRICT") then return .true
  key = "OOSOCKETS.TESTS."what
  if \.local~hasEntry(key) then do
    c = .nil
    do
      if what == "TLS" then srv = .TLSServerSocket~new(0, serverOptions("server.p12"), "127.0.0.1")
      else srv = .DTLSServerSocket~new(0, serverOptions("server.p12"), "127.0.0.1")
      srv~close
    catch c = syntax, user Sockets.Error
    end
    -- any other error is the tests' to show
    ok = .true
    if c \== .nil then do
      why = textOf(c)
      if c~additional~isA(.Array), c~additional~items > 0 then why = c~additional[1]
      ok = why~pos("OpenSSL 3") == 0
      if \ok then say "  (no" what "here:" why")"
    end
    .local[key] = ok
  end
  return .local[key]

-- TLSOptions with a certificate from tests/certs/.
::routine serverOptions public
  use strict arg file, password = "test"
  return .TLSOptions~new~~certificate(certFile(file), password)

-- The full path of a file in tests/certs/.
::routine certFile public
  use strict arg name
  return filespec("location", .context~package~name) || "certs" || .file~separator || name

-- A TLS 1.2 (or DTLS 1.2) client's first message as its bytes, one record,
-- which asks for a session ticket: for what a server answers in clear. dtls:
-- a datagram's, with the server's cookie ("" in the first one, whose number
-- is 0; the second's is 1).
::routine ticketHello public
  use strict arg dtls = .false, cookie = "", number = 0
  version = "0303"x
  if dtls then version = "FEFD"x
  ciphers = "C02FC030C02BC02CCCA8CCA9009C009D00FF"x
  extensions = "000A00080006001D00170018"x ||,      -- groups: X25519, P-256, P-384
               "000B00020100"x ||,                  -- uncompressed points
               "000D0012001004030503060308040805080604010501"x ||,   -- signatures
               "00170000"x ||,                      -- extended master secret
               "00230000"x                          -- a session ticket, please
  body = version || copies("5A"x, 32) || "00"x
  if dtls then body ||= cookie~length~d2c(1) || cookie
  body ||= ciphers~length~d2c(2) || ciphers || "0100"x || extensions~length~d2c(2) || extensions
  size = body~length~d2c(3)
  if \dtls then return "160301"x || (body~length + 4)~d2c(2) || "01"x || size || body
  return "16FEFD"x || number~d2c(8) || (body~length + 12)~d2c(2) || "01"x || size || number~d2c(2) || "000000"x || size || body

-- What a ServerHello says of sessions (its body, without the message's
-- header): an Array, its session's id and whether it will give a ticket.
::routine sessionOf public
  use strict arg body
  size = body~subChar(35)~c2d
  id = body~substr(36, size)
  at = 36 + size + 3                              -- after the cipher and the compression
  ticket = .false
  if at < body~length then do
    last = at + 1 + body~substr(at, 2)~c2d
    at += 2
    do while at + 3 <= last
      if body~substr(at, 2) == "0023"x then ticket = .true
      at += 4 + body~substr(at + 2, 2)~c2d
    end
  end
  return .array~of(id, ticket)

-- A condition's code, a SYNTAX one's; Sockets.Error for a failure of ooSockets'.
::routine errorOf public
  use arg c
  if c~condition == "USER SOCKETS.ERROR" then return "Sockets.Error"
  return c~code

-- And its text.
::routine textOf public
  use arg c
  if c~condition == "USER SOCKETS.ERROR" then return c~description
  return c~message
