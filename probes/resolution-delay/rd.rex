/* One connect to "localhost" (IPv6's lookup made slow by the caller):
   the seconds it took. */
srv = .TCPServerSocket~new(0, "127.0.0.1")
call time "R"; c = .TCPSocket~new("localhost", srv~localPort, 30); t = time("E")
say format(t,,3) c~remoteAddress
c~close; srv~close
::requires "oosockets.cls"
