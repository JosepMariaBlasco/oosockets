/* through.rex none|ticket: see run.sh. Ends with how many were wrong. */
parse arg what
.local~bad = 0; .local~echoes = .Echo~new; port = .echoes~port
net = oo:Network
u = "ana:secret-test@"
if what == "none" then do
  call one "a user and a password",          "socks5h://"u"proxy.example.test:19001", port, "OK"
  call one "the same, preauthentication",    "socks5h://eva:secret-test@proxy.example.test:19001", port, "OK"
  call one "a realm",                        "socks5h://ana%40example.test:secret-test@proxy.example.test:19001", port, "OK"
  call one "the service socks",              "socks5h://"u"socks2.example.test:19002", port, "OK"
  call one "only signed",                    "socks5h://"u"proxy.example.test:19003", port, "OK"
  call one "only unprotected: refused",      "socks5h://"u"proxy.example.test:19004", port, "the proxy does not protect the connection as asked (Kerberos)"
  call one "a wrong password",               "socks5h://ana:other@proxy.example.test:19001", port, "Kerberos did not accept the user and the password:"
  call one "a user it does not know",        "socks5h://nobody:other@proxy.example.test:19001", port, "the proxy asks for a kind of authentication that cannot be used here; Kerberos:"
  call one "no user and no ticket",          "socks5h://proxy.example.test:19001", port, "the proxy asks for a user and a password; Kerberos:"
  call one "the same, a proxy that takes none", "socks5h://proxy.example.test:19006", port, "OK"
  net~proxyProtection = "SIGNED"
  call one "SIGNED, no user and no ticket",  "socks5h://proxy.example.test:19006", port, "(Network~proxyProtection SIGNED): Kerberos cannot be used here:"
  call one "SIGNED, a user and a password",  "socks5h://"u"proxy.example.test:19001", port, "OK"
  net~proxyProtection = "NONE"
  call one "a proxy Kerberos does not know", "socks5h://"u"other.example.test:19001", port, "no connection"
end
else do
  call one "a ticket",                       "socks5h://proxy.example.test:19001", port, "OK"
  call one "the service socks",              "socks5h://socks2.example.test:19002", port, "OK"
  call one "only signed",                    "socks5h://proxy.example.test:19003", port, "OK"
  call one "another's service: refused",     "socks5h://proxy.example.test:19005", port, "the proxy did not accept the user who is logged on (Kerberos)"
  net~proxyService = "own"
  call one "the service, given",             "socks5h://proxy.example.test:19005", port, "OK"
  net~proxyService = "nothere"
  call one "one Kerberos does not know",     "socks5h://proxy.example.test:19005", port, "the proxy asks for a user and a password; Kerberos:"
  net~proxyService = .nil
  net~proxyLogon = "NONE"
  call one "proxyLogon NONE",                "socks5h://proxy.example.test:19001", port, "the proxy asks for a user and a password ("
  net~proxyLogon = "KERBEROS"
  -- Network~proxyProtection (Rony, 26/12/2026)
  not = "the way to the proxy is not protected as asked (Network~proxyProtection ENCIPHERED): the proxy "
  net~proxyProtection = "SIGNED"
  call one "SIGNED, a proxy that enciphers", "socks5h://proxy.example.test:19001", port, "OK"
  call one "SIGNED, one that signs",         "socks5h://proxy.example.test:19003", port, "OK"
  call one "SIGNED, one that asks for nothing", "socks5h://proxy.example.test:19006", port, "OK"
  net~proxyProtection = "ENCIPHERED"
  call one "ENCIPHERED, a proxy that enciphers", "socks5h://proxy.example.test:19001", port, "OK"
  call one "ENCIPHERED, one that signs",     "socks5h://proxy.example.test:19003", port, not
  call one "ENCIPHERED, an Array of both",   .array~of("http://127.0.0.1:1", "socks5h://proxy.example.test:19003", "socks5h://proxy.example.test:19001"), port, "OK"
  call udp 19001, "ENCIPHERED"
  net~proxyProtection = "NONE"
  call one "a port where nothing is",        "socks5h://proxy.example.test:19001", 1, "the proxy could not connect: connection refused"
  call much 19001, "enciphered"
  call much 19003, "signed"
  call tls 19001, "TLS inside, enciphered"
  call tls 19003, "TLS inside, signed"
  call others
  call udp 19001, "enciphered"
  call udp 19003, "signed"
  call between "",       "OK"
  call between "FLIP",   "ERROR"
  call between "TWICE",  "ERROR"
  call between "SKIP",   "ERROR"
  call between "CUT",    "ERROR"
  call between "TYPE",   "ERROR"
  call between "EMPTY",  "ERROR"
  call between "LEVEL",  "the proxy does not protect the connection as asked (Kerberos)"
  call between "TOKEN",  "the proxy did not prove who it is (Kerberos:"
  call between "FF",     "the proxy did not accept the user who is logged on (Kerberos)"
end
.echoes~close
say .bad "wrong"
exit .bad

::requires "oosockets.cls" namespace oo
::requires "peer.cls"

::routine told
  use arg good, name, text = ""
  if good then say "ok " name
  else do
    say "BAD" name":" text
    .local~bad += 1
  end

::routine one
  use arg name, proxy, port, want
  text = "OK"
  do
    s = oo:TCPSocket~viaProxy(proxy, "127.0.0.1", port, 20)
    s~lineOut("Hello")
    if s~lineIn \== "Hello" then text = "not what was sent"
    s~close
  catch c = syntax, user Sockets.Error
    text = c~additional[1]
  end
  call told text == want | (want \== "OK" & text~pos(want) > 0), name, text

-- 24 MiB there and back, written by one activity and read by another; reads of
-- every size; select sees what is held; and the end.
::routine much
  use arg proxy, name
  s = oo:TCPSocket~viaProxy("socks5h://proxy.example.test:"proxy, "127.0.0.1", .echoes~port, 20)
  block = xrange()~copies(1024)                     -- 256 KiB
  call time "R"
  w = .Writer~new~start("send", s, block, 96)
  got = 0; good = .true; k = 0
  want = block~copies(2)
  do while got < 96 * block~length
    n = word("1 7 1000 65536 262144 100000", k // 6 + 1); k += 1
    n = min(n, 96 * block~length - got)
    x = s~charIn(, n)
    if x \== want~substr(got // 256 + 1, n) then do
      good = .false; leave
    end
    got += n
  end
  took = time("E")
  call told good & w~result == "OK", name": 24 MiB there and back," format(24 / took, , 0) "MiB/s", got w~result
  s~lineOut("one" || "0d0a"x || "two")
  a = s~lineIn
  ready = s~readable(0)
  call told a == "one" & ready & s~lineIn == "two", name": lines", a
  s~shutdownOutput
  rest = s~charIn(, 10)
  call told rest == "" & s~state \== "READY", name": the end", c2x(rest) s~state
  s~close

-- socks5: the name is looked up here; Dante would try localhost's ::1.
::routine tls
  use arg proxy, name
  srv = oo:TLSServerSocket~new(0, serverOptions("server.pem"), "127.0.0.1")
  m = .Writer~new~start("tls", srv)
  text = "OK"
  do
    s = oo:TLSSocket~viaProxy("socks5://proxy.example.test:"proxy, "localhost", srv~localPort, oo:TLSOptions~new~~trust(certFile("ca.pem")), 20)
    big = "0123456789"~copies(200000)
    m2 = .Writer~new~start("send", s, big, 1)
    got = s~charIn(, big~length)
    if got \== big then text = "not what was sent"
    s~close
  catch c = syntax, user Sockets.Error
    text = c~additional[1]
  end
  call told text == "OK", name, text
  srv~close

-- Datagrams, and DTLS in them (UDP ASSOCIATE): each a message of Kerberos'.
::routine udp
  use arg proxy, name
  srv = oo:UDPSocket~new(0, "127.0.0.1"); ds = .nil
  m = .Writer~new~start("udp", srv)
  text = "OK"
  do
    u = oo:UDPSocket~viaProxy("socks5h://proxy.example.test:"proxy, 20)
    u~receiveTimeout = 10
    u~connect("127.0.0.1", srv~localPort)
    do n over .array~of(0, 1, 1200, 16000, 65000)
      data = "x"~copies(n)
      u~send(data)
      d = u~peek
      if d == .nil then text = "nothing of" n
      else if d~data \== data | u~receive~data \== data then text = "not what was sent:" n
    end
    u~send("a"); u~send("b"); u~send("c")
    if u~receive~data || u~receive~data || u~receive~data \== "abc" then text = "not the three"
    u~close
  catch c = syntax, user Sockets.Error
    text = c~additional[1]
  end
  call told text == "OK", name": datagrams", text
  srv~close
  text = "OK"
  do
    ds = oo:DTLSServerSocket~new(0, serverOptions("server.pem"), "127.0.0.1")
    m = .Writer~new~start("dtls", ds)
    s = oo:DTLSSocket~viaProxy("socks5://proxy.example.test:"proxy, "localhost", ds~localPort, oo:TLSOptions~new~~trust(certFile("ca.pem")), 20)
    s~receiveTimeout = 10
    s~send("Hello"); d = s~receive
    if d == .nil then text = "nothing"
    else if d~data \== "Hello" then text = d~data
    s~close
  catch c = syntax, user Sockets.Error
    text = c~additional[1]
  end
  call told text == "OK", name": DTLS", text
  if ds \== .nil then ds~close

-- HALT while it reads, a read with a time limit, urgent data, abort.
::routine others
  s = oo:TCPSocket~viaProxy("socks5h://proxy.example.test:19001", "127.0.0.1", .echoes~port, 20)
  s~readTimeout = 0.5
  call time "R"
  got = ""
  do
    got = s~charIn(, 1)
    text = s~failure[6]
  catch notready
    text = s~failure[6]
  end
  call told text == "TIMEOUT" & time("E") < 3, "a read with a time limit", text time("E")
  s~readTimeout = .nil
  m = .Writer~new~start("read", s)
  call SysSleep 0.5
  m~halt
  call told m~result == "HALT", "HALT while it reads", m~result
  text = "nothing"
  do
    s~sendUrgent("x")
  catch c = syntax, user Sockets.Error
    text = c~additional[1]
  end
  call told text~pos("urgent data would go past the proxy's Kerberos") > 0, "urgent data", text
  s~abort
  call told .true, "abort"

-- Somebody on the way to the proxy, who does what it says to what the proxy
-- sends: to the second line of the program's data, or to the logon.
::routine between
  use arg what, want
  relay = .Relay~new(what)
  text = "OK"
  do
    s = oo:TCPSocket~viaProxy("socks5h://proxy.example.test:"relay~port, "127.0.0.1", .echoes~port, 20)
    s~readTimeout = 5
    got = ""
    do line over .array~of("one", "two", "three")
      s~lineOut(line); got ||= s~lineIn || " "
    end
    if got \== "one two three " then text = "ERROR"
    if got~pos("three") > 0, what \== "" then text = "went on:" got
    more = got~strip s~state
    if s~failure \== .nil then do
      more ||= " " || s~failure[2]
      if s~failure[6] == "TIMEOUT" then text = "timed out:" got
    end
    s~abort
  catch c = syntax, user Sockets.Error
    text = c~additional[1]; more = ""
  end
  relay~close
  if what == "" then what = "as it is"
  call told text == want | (want~length > 5 & text~pos(want) > 0), "between," what "("more")", text

::class Relay
::attribute port get
::method init
  expose srv port what
  use arg what
  srv = oo:TCPServerSocket~new(0, "127.0.0.1"); port = srv~localPort
  self~start("run")
::method run unguarded
  expose srv
  signal on syntax
  signal on user Sockets.Error name syntax
  do forever
    a = srv~accept
    b = oo:TCPSocket~new("127.0.0.1", 19001, 10)
    self~start("out", a, b); self~start("back", b, a)
  end
syntax:
  return
::method out unguarded
  use arg a, b
  signal on notready
  do forever
    b~charOut(a~charIn(, 1))
  end
notready:
  b~close
::method back unguarded
  expose what
  use arg b, a
  signal on notready
  a~charOut(b~charIn(, 2))                          -- the method
  n = 0; k. = 0
  do forever
    head = b~charIn(, 4); type = head~substr(2, 1)~c2d; k.type += 1
    body = b~charIn(, head~right(2)~c2d)
    m = head || body; hit = (type == 3 & k.3 == 3)  -- the CONNECT, a line, this one
    flipped = body~overlay(body~right(1)~bitXor("01"x), body~length)
    select
      when what == "FLIP", hit then m = head || flipped
      when what == "TWICE", hit then m = last
      when what == "SKIP", hit then m = ""
      when what == "TYPE", hit then m = "0102"x || head~right(2) || body
      when what == "EMPTY", hit then m = "01030000"x || m
      when what == "CUT", hit then do
        a~charOut(m~left(20)); a~close; leave
      end
      when what == "LEVEL", type == 2 then m = head || flipped
      when what == "TOKEN", type == 1 then m = head || flipped
      when what == "FF", type == 1 then m = "01FF"x
      otherwise nop
    end
    last = head || body
    a~charOut(m)
  end
notready:
  a~close
::method close unguarded
  expose srv
  srv~close

::class Writer
::method send
  use arg s, block, times
  do times
    s~charOut(block)
  end
  return "OK"
::method read
  use arg s
  signal on halt
  x = s~charIn(, 1)
  return "read"
halt:
  return "HALT"
::method tls
  use arg srv
  s = srv~accept
  do forever
    x = s~charIn(, 1)
    if x == "" then leave
    s~charOut(x || s~charIn(, 1999))
  end
  s~close

::method udp
  use arg srv
  do forever
    d = srv~receive
    srv~send(d~data, d~address, d~port)
  catch syntax, user Sockets.Error
  end
::method dtls
  use arg srv
  do
    c = srv~accept
    do forever
      c~send(c~receive~data)
    end
  catch syntax, user Sockets.Error
  end

-- Sends back whatever comes, as many connections as there are.
::class Echo
::attribute port get
::method init
  expose srv port
  srv = oo:TCPServerSocket~new(0, "127.0.0.1"); port = srv~localPort
  self~start("run")
::method run unguarded
  expose srv
  signal on syntax
  signal on user Sockets.Error name syntax
  do forever
    s = srv~accept
    self~start("echo", s)
  end
syntax:
  return
::method echo unguarded
  use arg s
  signal on notready
  do forever
    x = s~charIn(, 1)
    if x == "" then leave
    n = s~chars
    if n > 0 then x ||= s~charIn(, n)
    s~charOut(x)
  end
notready:
  s~close
::method close unguarded
  expose srv
  srv~close
