#!/usr/bin/env rexx
/* Second probe for P.O.'s macOS 15 Intel (13/12/2026). The first one
   (probe.rex) showed that on his Mac no datagram between two sockets
   arrives over any address but loopback (a socket to itself does), and
   that on 127.252.223.141, an alias of lo0, a socket on every address gets
   a client's datagram but its answer does not come back, while a socket
   bound to that address answers fine. This one says what the firewall is
   set to, and where that answer goes: the client is not connected, so it
   takes an answer from any address, and says which.
     rexx probe2.rex > probe2.txt 2>&1                                     */

  say "probe 2 of 13/12/2026:" date("S") time() "on" .Network~localHostName
  say
  say "---- the application firewall"
  address system "/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate --getblockall --getstealthmode --getallowsigned"
  say
  say "---- pf"
  address system "pfctl -s info 2>&1 | head -3"
  say
  say "---- lo0"
  address system "ifconfig lo0"
  say
  say "---- routes to 127/8"
  address system "netstat -rn -f inet | grep -E '^(Destination|127)'"
  say
  say "---- who has 127.252.223.141 (open files on it)"
  address system "lsof -nP -i @127.252.223.141 2>/dev/null | head -10"
  say
  list = .array~of("127.0.0.1", "127.252.223.141", "::1")
  do a over .Network~localAddresses
    if a~pos("%") > 0 | a~left(4)~lower == "fe80" | list~hasItem(a) then iterate
    list~append(a)
  end
  do a over list
    say "==" a
    say "  A. every address <- an unconnected client:    " ask(.UDPSocket~new, a, .nil)
    say "  B. every address <- a client on 127.0.0.1:    " ask(.UDPSocket~new, a, "127.0.0.1")
    say "  C. every address <- a client bound to it:     " ask(.UDPSocket~new, a, a)
    say "  D. IPv4 only, every address <- unconnected:   " ask4(a)
  end
  exit

ask4: procedure
  use arg a
  if a~pos(":") > 0 then return "(IPv6)"
  do
    s = .UDPSocket~new(0, "0.0.0.0")
  catch c = syntax
    return "error:" c~message
  end
  return ask(s, a, .nil)

-- The server answers the client's datagram as the tests do; the client,
-- not connected, waits for an answer from anywhere.
ask: procedure
  use arg srv, a, from
  c = .nil
  do
    srv~receiveTimeout = 3
    if from == .nil then c = .UDPSocket~new
    else c = .UDPSocket~new(0, from)
    c~receiveTimeout = 3
    c~send("question", a, srv~localPort)
    d = srv~receive
    if d == .nil then return "nothing came"
    out = "from" d~address "to" d~localAddress
    srv~send("answer", d~address, d~port)
    r = c~receive
    if r == .nil then return out"; no answer at all"
    return out"; answer from" r~address "to" r~localAddress
  catch c2 = syntax
    return "error:" c2~message
  finally
    if c \== .nil then c~close
    srv~close
  end

::requires "oosockets.cls"
