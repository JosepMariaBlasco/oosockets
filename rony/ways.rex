/* ways.rex: UDP, DTLS and BIND through a proxy reached over IPv4 and over IPv6, to hosts of both kinds */
signal on syntax name failed
parse arg certs urls
if urls == "" then urls = "socks5h://127.0.0.1:19101 socks5h://127.0.0.1:19201"
echo4 = .UDPSocket~new(0, "127.0.0.1"); .E~new~start("echo", echo4); echo6 = .nil
do; echo6 = .UDPSocket~new(0, "::1"); .E~new~start("echo", echo6); catch syntax; say "no IPv6 here"; end
list = urls~makeArray(" ")
o = .TLSOptions~new~~certificate(certs"/server.pem", "test"); d4 = .DTLSServerSocket~new(0, o, "127.0.0.1"); .E~new~start("dtls", d4)
do url over list
  say url
  tos = .array~of(.array~of("127.0.0.1", echo4~localPort), .array~of("localhost", echo4~localPort))
  if echo6 \== .nil then tos~append(.array~of("::1", echo6~localPort))
  do to over tos
    say "   UDP to" left(to[1], 10) udp(url, to[1], to[2])
  end
  say "   DTLS to localhost " dtls(url, "localhost", d4~localPort, certs)
  say "   BIND              " bind(url)
end
echo4~close; if echo6 \== .nil then echo6~close; d4~close
exit 0
failed: say "line" sigl":" condition("O")~message; address system "exit 1"; call SysSleep 0.1; exit 1
udp: procedure
  use arg url, host, port
  signal on syntax; text = ""
  u = .UDPSocket~viaProxy(url, 5); u~receiveTimeout = 2
  text = ""
  do n over .array~of(1, 1200, 9000, 65000, 0)
    data = copies("abcdefgh", n % 8 + 1)~left(n)
    u~send(data, host, port); r = u~receive
    if r == .nil then text ||= n": nothing "; else if r~data == data~upper then text ||= n": ok "; else text ||= n": WRONG ("r~data~length") "
    if r == .nil, n > 0 then leave
  end
  if r \== .nil then text ||= "from" r~address
  u~close; return text
syntax: return text n":" condition("O")~message
dtls: procedure
  use arg url, host, port, certs
  signal on syntax
  s = .DTLSSocket~viaProxy(url, host, port, .TLSOptions~new~~trust(certs"/ca.pem"), 5); s~receiveTimeout = 2
  s~send("hello"); r = s~receive; s~close
  if r~isA(.String) then return r; if r == .nil then return "nothing"; return r~data "from" s~class~id
syntax: return condition("O")~message
bind: procedure
  use arg url
  signal on syntax
  srv = .TCPServerSocket~viaProxy(url, .nil, 5); srv~acceptTimeout = 3
  c = .TCPSocket~new(srv~localAddress, srv~localPort, 3)
  s = srv~accept; s~lineOut("hi"); x = c~lineIn; c~lineOut("yo"); y = s~lineIn
  t = x y "listened at" srv~localAddress", came from" s~remoteAddress":"s~remotePort "really" c~localAddress":"c~localPort
  c~close; s~close; srv~close; return t
syntax: t = condition("O")~message; if var("srv") then t = "listens at" srv~localAddress":" t; return t
::requires "oosockets.cls"
::class E
::method echo unguarded
  use arg u
  signal on syntax
  do forever; d = u~receive; u~send(d~data~upper, d~address, d~port); end
syntax:
::method dtls unguarded
  use arg srv
  signal on syntax
  do forever; s = srv~accept; self~start("one", s); end
syntax:
::method one unguarded
  use arg s
  signal on syntax; signal on notready
  s~receiveTimeout = 5
  do forever; d = s~receive; if d == .nil then leave; if \d~isA(.String) then d = d~data; s~send(d~upper); end
notready:
syntax:
