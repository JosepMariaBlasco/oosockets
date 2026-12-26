/* hostile-udp.rex: a SOCKS5 proxy of our own that misbehaves (class Bad). What reaches the program? */
call random 1, 2, 2612
say "1. garbage before each right answer:"
b = .Bad~new; u = .UDPSocket~viaProxy(b~url, 5); u~receiveTimeout = 3; wrong = 0; right = 0; other = 0
b~garbage = 12
do i = 1 to 400
  t = "right" i; u~send(t, "192.0.2.7", 7); d = u~receive
  if d == .nil then other += 1; else if d~data == t, d~address == "192.0.2.7", d~port == 7 then right += 1; else do; wrong += 1; if wrong < 4 then say "   " d~address d~port c2x(d~data~left(20)); end
end
say "   400 sent, 4800 pieces of garbage:" right "right," wrong "wrong," other "nothing"
b~garbage = 0
say "2. somebody else sends to the program's own port:"
x = .UDPSocket~new(0, "127.0.0.1"); do 20; x~send("00000001 7F000001 0007"x || "forged", "127.0.0.1", u~localPort); end; u~receiveTimeout = 0.5; d = u~receive; say "   received:" word("something nothing", (d == .nil) + 1); x~close; u~close
say "3. connected to a name (socks5h):"
u = .UDPSocket~viaProxy(b~url, 5); u~receiveTimeout = 0.4; u~connect("host.example", 7); b~clientPort = u~localPort
b~push("198.51.100.9", 7, "too early"); d = u~receive; say "   before anything is sent, from the right port:" text(d) "remoteAddress" quoted(u~remoteAddress)
u~send("x"); d = u~receive; say "   the answer:" text(d) "remoteAddress" u~remoteAddress
b~push("198.51.100.9", 7, "another address"); b~push("192.0.2.7", 8, "another port"); d = u~receive; say "   from another address or port:" text(d)
b~push("192.0.2.7", 7, "again"); d = u~receive; say "   from the settled one:" text(d); u~close
say "4. the proxy ends while two datagrams wait:"
u = .UDPSocket~viaProxy(b~url, 5); u~receiveTimeout = 2; b~clientPort = u~localPort; b~push("192.0.2.7", 7, "one"); b~push("192.0.2.7", 7, "two"); call SysSleep 0.1; b~drop; call SysSleep 0.1
do 3; say "   receive:" get(u); end
say "   send:   " put(u); u~close
say "5. junk on the TCP connection meanwhile:"
u = .UDPSocket~viaProxy(b~url, 5); u~receiveTimeout = 2; b~chatter(300000); ok = 0; do i = 1 to 50; u~send(i, "192.0.2.7", 7); d = u~receive; if d \== .nil, d~data == i then ok += 1; end; say "   " ok "of 50 right"; u~close
say "6. a proxy that says nothing after ... answers, 1.5 seconds allowed:"
do step = 0 to 1
  b~silentAfter = step; call time "R"; r = make(b~url); say "   UDP " step":" format(time("E"), , 1) "s," r
  call time "R"; r = makeBind(b~url); say "   BIND" step":" format(time("E"), , 1) "s," r
end
b~silentAfter = 99
say "8. BIND's second answer in pieces, and with the first data in the same piece:"
do how over .array~of("pieces", "together")
  srv = .TCPServerSocket~viaProxy(b~url, .nil, 5); b~arrive("first data" || "0a"x, how); srv~acceptTimeout = 3; s = srv~accept; say "   " how":" s~lineIn "from" s~remoteAddress s~remotePort; s~close; srv~close
end
say "9. 300 associations one after the other, then 40 at once:"
f0 = files(); do i = 1 to 300; u = .UDPSocket~viaProxy(b~url, 5); u~receiveTimeout = 2; u~send(i, "192.0.2.7", 7); d = u~receive; if d == .nil then say "   nothing" i; u~close; end; say "   open files" f0 "before," files() "after"
ms = .array~new; do i = 1 to 40; ms~append(.W~new~start("many", b~url, i)); end; ok = 0; do m over ms; ok += m~result; end; say "   " ok "of" 40 * 50 "right"
b~close
exit 0
text: if arg(1) == .nil then return "nothing;"; return '"'arg(1)~data'" from' arg(1)~address";"
quoted: return '"'arg(1)'"'
get: procedure; use arg u; signal on syntax; d = u~receive; if d == .nil then return "nothing"; return d~data; syntax: return condition("O")~code condition("O")~message
put: procedure; use arg u; signal on syntax; u~send("x", "192.0.2.7", 7); return "sent"; syntax: return condition("O")~code condition("O")~message
make: procedure; use arg url; signal on syntax; u = .UDPSocket~viaProxy(url, 1.5); u~close; return "made"; syntax: return condition("O")~message
makeBind: procedure; use arg url; signal on syntax; u = .TCPServerSocket~viaProxy(url, .nil, 1.5); u~close; return "made"; syntax: return condition("O")~message
files: if \SysFileExists("/proc/self/fd") then return "?"; return .File~new("/proc/self/fd")~list~items
acc: procedure; use arg u; signal on syntax; return u~accept; syntax: return condition("O")~message
::requires "oosockets.cls"
::class W
::attribute u unguarded
::method run unguarded
  expose u
  use arg what, url
  do
    select
      when what~startsWith("receive") then do forever; d = u~receive; end
      when what == "viaProxy" then do forever; x = .UDPSocket~viaProxy(url, 5); x~close; end
      otherwise x = u~accept
    end
  catch halt; return "HALT"
  catch c = syntax; if c~code \== 4.1 then return c~code c~message; t = ""; do x over c~traceback; t ||= x~strip "/ "; end; return c~code t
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
