#!/usr/bin/env rexx
/* For P.O.'s macOS 15 Intel (Jenkins, 13/12/2026): a datagram sent to one
   of its global IPv6 addresses (2a02:...:26fc) never reached a UDPSocket on
   every address (UDPSocket.testGroup and DTLSSocket.testGroup), though a
   socket bound to that address gets the datagrams it sends to itself. This
   tells which way of sending and receiving fails there, for every address
   of the machine. Needs ooRexx with ooSockets (oosockets.cls on REXX_PATH).
     rexx probe.rex > probe.txt 2>&1                                       */

  say "probe of 13/12/2026:" date("S") time() "on" .Network~localHostName
  say
  say "---- ifconfig -L (address flags: temporary, deprecated, detached, secured; lifetimes)"
  address system "ifconfig -L"
  say
  say "---- ndp -p (prefixes)"
  address system "ndp -p"
  say
  list = .array~new
  do a over .Network~localAddresses
    if a~pos("%") > 0 | a~left(4)~lower == "fe80" | a~left(8) == "169.254." then iterate
    list~append(a)
  end
  say "---- the addresses:" list~makeString("L", ", ")
  do a over list
    say
    say "==" a
    say "  1. a socket bound to it, to itself:          " try1(a)
    say "  2. every address <- an unbound client:       " try2(a)
    say "  3. every address <- a client bound to it:    " try3(a)
    say "  4. a socket bound to it <- an unbound client:" try4(a)
  end
  exit

-- 1: as the tests' usableHere
try1: procedure
  use arg a
  u = .nil
  do
    u = .UDPSocket~new(0, a)
    u~receiveTimeout = 2
    u~send("x", a, u~localPort)
    d = u~receive
    if d == .nil then return "nothing came"
    return "ok, from" d~address
  catch c = syntax
    return "error:" c~message
  finally
    if u \== .nil then u~close
  end

-- 2: as the failing tests: a UDPSocket on every address, a client connected
try2: procedure
  use arg a
  return pair(.UDPSocket~new, a, .nil)

-- 3: the client bound to the address
try3: procedure
  use arg a
  return pair(.UDPSocket~new, a, a)

-- 4: the server bound to the address
try4: procedure
  use arg a
  s = .nil
  do
    s = .UDPSocket~new(0, a)
  catch c = syntax
    return "error:" c~message
  end
  return pair(s, a, .nil)

pair: procedure
  use arg srv, a, from
  c = .nil
  do
    srv~receiveTimeout = 3
    if from == .nil then c = .UDPSocket~new
    else c = .UDPSocket~new(0, from)
    c~receiveTimeout = 3
    c~connect(a, srv~localPort)
    source = c~localAddress
    c~send("question")
    d = srv~receive
    if d == .nil then return "nothing came (the client's own address:" source")"
    out = "ok, from" d~address "to" d~localAddress
    srv~send("answer", d~address, d~port)
    r = c~receive
    if r == .nil then return out"; no answer back"
    return out"; answer from" r~address
  catch c2 = syntax
    return "error:" c2~message
  finally
    if c \== .nil then c~close
    srv~close
  end

::requires "oosockets.cls"
