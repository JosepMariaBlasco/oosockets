/* private-bind.rex named [at]: a SOCKS5 proxy reached at a public address ("at", 203.0.113.5) that names its private one ("named") when it
   listens for a program (BIND): which address does the program get, to tell its peer? And the same for the datagrams (UDP ASSOCIATE). */
parse arg named at .; if at == "" then at = "203.0.113.5"
srv = .TCPServerSocket~new(0, at); r = .UDPSocket~new(0, at); url = "socks5h://"at":"srv~localPort; if at~pos(":") > 0 then url = "socks5h://["at"]:"srv~localPort
.P~new~start("run", srv, r, named)
do; b = .TCPServerSocket~viaProxy(url, , 5); say "reached at" at", named" named": BIND gives the program" b~localAddress b~localPort; b~close; catch c = syntax; say "BIND:" c~message; end
.P~new~start("run", srv, r, named)
do; u = .UDPSocket~viaProxy(url, 5); u~receiveTimeout = 1; u~send("hello", "192.0.2.7", 7); d = u~receive; if d == .nil then say "   UDP: nothing comes"; else say "   UDP:" d~data; u~close; catch c = syntax; say "   UDP:" c~message; end
srv~close; r~close; exit 0
::requires "oosockets.cls"
::class P
::method run unguarded
  use arg srv, r, named
  signal on syntax
  c = srv~accept; x = c~charIn(, 3); c~charOut("0500"x); x = c~charIn(, 4); if x~subchar(4) == "04"x then x = c~charIn(, 18); else x = c~charIn(, 6)
  if named~startsWith("::ffff:") then a = "04"x || copies("00"x, 10) || "FFFF"x || four(named~substr(8)); else if named == "fd00::5" then a = "04"x || "FD"x || copies("00"x, 14) || "05"x; else a = "01"x || four(named)
  c~charOut("050000"x || a || r~localPort~d2c(2)); self~start("relay", r)
  x = c~read
syntax:
::method relay unguarded
  use arg r
  signal on syntax
  do forever; d = r~receive; r~send(d~data, d~address, d~port); end
syntax:
::routine four
  parse arg a "." b "." c "." d
  return a~d2c || b~d2c || c~d2c || d~d2c
