/* TLS: much from a client at once to a SocketLoop, which sends it back. Where
   does it stop? tlsbig.rex (next to peer.cls and the certificates: tests/) */
say .RexxInfo~name .RexxInfo~architecture
do size over .array~of(20000, 65536, 100000, 262144, 300000, 1000000, 3000000)
  do round = 1 to 2
  e = .Echo~new
  server = .TLSServerSocket~new(0, serverOptions("server.p12"), "127.0.0.1")
  loop = .SocketLoop~new; loop~add(server, e, "came"); loop~start("run")
  s = .TLSSocket~new("localhost", server~localPort, .TLSOptions~new~~trust(certFile("ca.pem")))
  s~readTimeout = 6
  call time "R"
  do at = 1 to size by 262144; s~charOut("x"~copies(min(262144, size - at + 1))); end
  sent = time("E"); got = 0
  do while got < size
    n = 0
    do; n = s~read(65536)~length; catch notready; end
    if n == 0 then leave
    got += n
  end
  say size "sent in" sent": the server got" e~got "kept" e~kept "; back" got "in" time("E") s~description "read" e~reads
  if got < size then do
    s~charOut("y"); call sysSleep 1; say "  one more byte: the server got" e~got "reads" e~reads
  end
  s~abort; loop~stop; server~close
  end
end
do size over .array~of(20000, 65536, 100000, 300000, 1000000)
  server = .HTTPServer~new(0, serverOptions("server.p12")); server~log = .nil
  w = .WS~new; server~webSocket("/", w); server~start("run")
  http = .HTTP~new; http~tls = .TLSOptions~new~~trust(certFile("ca.pem"))
  ws = .WebSocket~new("wss://localhost:"server~port"/", .nil, http)
  call time "R"; ws~send("x"~copies(size)); r = "-"
  do; r = ws~receive(6)~length; catch c = user WebSocketError; r = c~description; end
  say "ws" size":" r "in" time("E") "server" w~got
  if r \== size then do; do; ws~send("y"); r = ws~receive(3)~length; catch c = user WebSocketError; r = c~description; end; say "  after one more:" r w~got; end
  ws~socket~abort; server~close
end
exit
::class WS
::method init; expose got; got = ""
::attribute got get unguarded
::method received unguarded; expose got; use arg ws, t; got = got t~length; ws~send(t)
::class Echo
::method init
  expose got kept reads
  got = 0; kept = 0; reads = 0
::attribute got get unguarded
::attribute kept get unguarded
::attribute reads get unguarded
::method came unguarded
  use arg server, loop
  loop~add(server~accept, self, "arrived")
::method arrived unguarded
  expose got kept reads
  use arg s, loop
  reads += 1
  x = s~read(65536)
  got += x~length
  kept = loop~send(s, x)
::requires "oosockets.cls"
::requires "http.cls"
::requires "httpserver.cls"
::requires "websocket.cls"
::requires "peer.cls"
