/* the largest datagram, by size */
parse arg max .
o = .TLSOptions~new; o~certificate("both.pem")
s = .DTLSServerSocket~new(0, o, "127.0.0.1")
do n over 16384, 16383, 16382, 16368, 16367, 16352, 16000
  m = .C~new~start("go", s~localPort, n, max)
  c = s~accept; c~receiveTimeout = 2
  do; d = c~receive; say n c~protocol "got" d~data~length
  do; c~send(copies("y", n)); catch y = syntax, user Sockets.Error; say "  send back:" y~additional[1]; end
  catch x = syntax, user Sockets.Error; say n c~protocol "server:" x~additional[1]
  end
  say "  client:" m~result; c~close
end
::requires "oosockets.cls"
::class C
::method go
  use arg port, n, max
  o = .TLSOptions~new~~trust("cert.pem"); if max \== "" then o~maxVersion = max
  do
    s = .DTLSSocket~new("127.0.0.1", port, o); s~receiveTimeout = 2; s~send(copies("x", n)); r = s~receive; s~close
    if r == .nil then return "nil"; return "got" r~data~length
  catch x = syntax, user Sockets.Error; return x~additional[1]
  end
