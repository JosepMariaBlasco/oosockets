/* SocketLoop~send of much at once to a TLS client: does all of it arrive?
   From the loop's own activity (way 1), or another (way 2). In tests/. */
say .RexxInfo~name
do size over .array~of(200000, 262143, 262144, 300000, 600000, 1000000, 3000000)
  do way = 1 to 2
  do round = 1 to 3
  e = .Big~new(way, size)
  server = .TLSServerSocket~new(0, serverOptions("server.p12"), "127.0.0.1")
  loop = .SocketLoop~new; loop~add(server, e, "came"); loop~start("run")
  s = .TLSSocket~new("localhost", server~localPort, .TLSOptions~new~~trust(certFile("ca.pem")))
  s~readTimeout = 4; s~charOut("go"); got = 0
  do while got < size
    n = 0
    do; n = s~read(65536)~length; catch notready; end
    if n == 0 then leave
    got += n
  end
  text = size "way" way": kept" e~kept "got" got
  if got < size then do
    text ||= "; kept now" loop~send(e~s, "")
    do; n = s~read(65536)~length; catch notready; n = 0; end
    text ||= "; then came" n
    s~charOut("y"); n = 0
    do; n = s~read(65536)~length; catch notready; end
    text ||= "; after a byte of the client's" n
  end
  say text
  s~abort; loop~stop; call sysSleep 0.1; server~close
  end
  end
end
exit
::class Big
::method init; expose way size kept s; use arg way, size; kept = -1
::attribute kept get unguarded
::attribute s get unguarded
::method came unguarded
  use arg server, loop
  loop~add(server~accept, self, "arrived")
::method arrived unguarded
  expose way s
  use arg s, loop
  x = s~read(65536)
  if x \== "go" then return
  if way == 1 then self~sends(s, loop)
  else self~start("sends", s, loop)
::method sends unguarded
  expose size kept
  use arg s, loop
  kept = loop~send(s, "x"~copies(size))
::requires "oosockets.cls"
::requires "peer.cls"
