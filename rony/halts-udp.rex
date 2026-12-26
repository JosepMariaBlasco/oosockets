parse arg rounds what
rounds = word(rounds 60, 1)
if what == "" then list = .array~of("receive", "receive, garbage coming", "viaProxy", "viaProxy (BIND)", "accept (BIND)", "accept, then used"); else list = .array~of(what)
/* hostile-udp.rex: a SOCKS5 proxy of our own that misbehaves (class Bad). What reaches the program? */
call random 1, 2, 2612
b = .Bad~new
say "7. HALTs:"
do what over list
  caught = 0; bad = 0; first = ""; nop
  do rounds
    w = .W~new; w~u = .nil; w~stop = .false
    if what~startsWith("receive") then do; w~u = .UDPSocket~viaProxy(b~url, 5); w~u~receiveTimeout = .nil; if what \== "receive" then b~flood = .true; end
    if what~startsWith("accept") then w~u = .TCPServerSocket~viaProxy(b~url, .nil, 5)
    m = w~start("run", what, b~url); call SysSleep random(1, 60) / 1000; m~halt
    do 200 while \m~completed; call SysSleep 0.01; end
    b~flood = .false
    if \m~completed then do; bad += 1; first ||= "[lost]"; w~stop = .true; call SysSleep 0.3; end
    else if m~result \== "HALT" then do; bad += 1; first ||= "["m~result"]"; end
    else caught += 1
    if what == "receive" then do; w~u~receiveTimeout = 2; w~u~send("after", "192.0.2.7", 7); d = w~u~receive; if d == .nil then do; bad += 1; first = "nothing afterwards"; end; end
    if what == "accept, then used" then do; b~arrive("hello" || "0a"x); w~u~acceptTimeout = 2; s = acc(w~u); if s~isA(.String) then do; bad += 1; first ||= s; end; else if s == .nil then do; bad += 1; first = "no connection afterwards"; end; else do; if s~lineIn \== "hello" then do; bad += 1; first = "another line"; end; s~close; end; end
    if w~u \== .nil then w~u~close
  end
  say "   " what~left(24) rounds "HALTs:" caught "in CATCH HALT, bad" bad first
end
b~close
exit 0
text: if arg(1) == .nil then return "nothing;"; return '"'arg(1)~data'" from' arg(1)~address";"
quoted: return '"'arg(1)'"'
get: procedure; use arg u; signal on syntax; d = u~receive; if d == .nil then return "nothing"; return d~data; syntax: return condition("O")~code condition("O")~message
put: procedure; use arg u; signal on syntax; u~send("x", "192.0.2.7", 7); return "sent"; syntax: return condition("O")~code condition("O")~message
make: procedure; use arg url; signal on syntax; u = .UDPSocket~viaProxy(url, 1.5); u~close; return "made"; syntax: return condition("O")~message
makeBind: procedure; use arg url; signal on syntax; u = .TCPServerSocket~viaProxy(url, .nil, 1.5); u~close; return "made"; syntax: return condition("O")~message
files: return .File~new("/proc/self/fd")~list~items
acc: procedure; use arg u; signal on syntax; return u~accept; syntax: return condition("O")~message
::requires "oosockets.cls"
::class W
::attribute u unguarded
::attribute stop unguarded
::method run unguarded
  expose u stop
  use arg what, url
  do
    select
      when what~startsWith("receive") then do forever; d = u~receive; end
      when what == "viaProxy" then do until stop; x = .UDPSocket~viaProxy(url, 5); x~close; call SysSleep 0.004; end
      when what == "viaProxy (BIND)" then do until stop; x = .TCPServerSocket~viaProxy(url, .nil, 5); x~close; call SysSleep 0.004; end
      otherwise x = u~accept
    end
  catch halt; return "HALT"
  catch c = syntax; if c~code \== 4.1 then return c~code c~message; t = ""; do x over c~traceback; t = t || x~strip; leave; end; return "4.1 out of line" t~word(1)
  end
  return "ended"
::method many
  use arg url, n
  signal on syntax
  u = .UDPSocket~viaProxy(url, 10); u~receiveTimeout = 5; ok = 0
  do i = 1 to 50; t = n"."i; u~send(t, "192.0.2.7", 7); d = u~receive; if d \== .nil, d~data == t then ok += 1; end
  u~close; return ok
syntax: say condition("O")~message; return 0
::class Bad
::attribute garbage unguarded
::attribute flood unguarded
::attribute silentAfter unguarded
::method init
  expose srv garbage silentAfter last flood
  garbage = 0; silentAfter = 99; last = .nil; flood = .false
  srv = .TCPServerSocket~new(0, "127.0.0.1"); self~start("run")
::method url unguarded
  expose srv
  return "socks5h://127.0.0.1:"srv~localPort
::method close unguarded
  expose srv
  srv~close
::method run unguarded
  expose srv
  do while self~next; end
::method next unguarded
  expose srv
  signal on syntax
  c = srv~accept; self~start("serve", c); return .true
syntax: return .false
::method serve unguarded
  expose silentAfter last
  use arg c
  signal on syntax; signal on notready
  x = c~charIn(, 2); x = c~charIn(, x~right(1)~c2d); if silentAfter < 1 then do forever; x = c~read; if x == "" then leave; end
  c~charOut("0500"x)
  x = c~charIn(, 10); if silentAfter < 2 then do forever; x = c~read; if x == "" then leave; end
  if x~substr(2, 1) == "02"x then do                       -- BIND
    last = .array~of(c, .nil); c~charOut("05000001 7F000001 1234"x); do forever; x = c~read; if x == "" then leave; end; end
  else do
    r = .UDPSocket~new(0, "127.0.0.1"); me = .array~of(c, r, .nil); last = me
    c~charOut("05000001 7F000001"x || r~localPort~d2c(2)); self~start("relay", me)
    do forever; x = c~read; if x == "" then leave; end; r~close
  end
notready: syntax:
  if var("r") then r~close
  c~close
::method relay unguarded
  expose garbage flood
  use arg me
  signal on syntax
  r = me[2]; r~receiveTimeout = 0.01; to = .nil
  do forever
    d = r~receive
    if d == .nil then do; if flood, to \== .nil then do 50; r~send(self~junk, to[1], to[2]); end; iterate; end
    to = .array~of(d~address, d~port); me[3] = to
    do garbage; r~send(self~junk, to[1], to[2]); end
    x = d~data; n = 10; if x~substr(4, 1) == "03"x then n = 7 + x~substr(5, 1)~c2d
    r~send("00000001 C0000207"x || x~substr(n - 1, 2) || x~substr(n + 1), to[1], to[2])
  end
syntax:
::method junk
  right = "00000001 C0000207 0007"x || "GARBAGE"
  select case random(1, 11)
    when 1 then return ""
    when 2 then return right~left(random(1, 9))
    when 3 then return right~overlay("01"x, 3)                -- a fragment
    when 4 then return right~overlay("81"x, 3)
    when 5 then return right~overlay("02"x, 4)                -- a kind of address that there is not
    when 6 then return "00000003 00"x || right
    when 7 then return "00000003 FF"x || right
    when 8 then return "00000004"x || right
    when 9 then return "00000003 05"x || "abc"
    otherwise x = ""; do random(1, 40); x ||= random(0, 255)~d2c; end; return x~overlay("01"x, 3)
  end
::method push unguarded
  expose last
  use arg host, port, data
  parse var host a "." b "." c "." d
  to = last[3]; if to == .nil then to = .array~of("127.0.0.1", self~clientPort)
  last[2]~send("00000001"x || a~d2c || b~d2c || c~d2c || d~d2c || port~d2c(2) || data, to[1], to[2])
::attribute clientPort unguarded
::method drop unguarded
  expose last
  last[1]~close
::method chatter unguarded
  expose last
  use arg n
  last[1]~charOut(copies("x", n))
::method arrive unguarded
  expose last
  use arg data, how = "together"
  a = "05000001 C6336409 9C40"x
  if how == "pieces" then do; do i = 1 to a~length; last[1]~charOut(a~substr(i, 1)); call SysSleep 0.02; end; last[1]~charOut(data); end
  else last[1]~charOut(a || data)
