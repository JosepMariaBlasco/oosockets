/* dead.rex url: datagrams to a port where nobody listens, and to a good one, in turn: what does the proxy do with the association? */
parse arg url
e = .UDPSocket~new(0, "127.0.0.1"); .E~new~start("echo", e); u = .UDPSocket~viaProxy(url, 5); u~receiveTimeout = 0.5
do i = 1 to 6
  say "   " i try(u, "send", 9) "|" try(u, "receive") "| good:" try(u, "send", e~localPort) "|" try(u, "receive")
end
u~close; e~close; exit 0
try: procedure; use arg u, what, port; signal on syntax
  if what == "send" then do; u~send("x", "127.0.0.1", port); return "sent"; end
  d = u~receive; if d == .nil then return "nothing"; return "came"
syntax: return condition("O")~message
::requires "oosockets.cls"
::class E
::method echo unguarded
  use arg u
  signal on syntax
  do forever; d = u~receive; u~send(d~data, d~address, d~port); end
syntax:
