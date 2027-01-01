/* The library: a write that is not to wait, to a half closed client that reads
   nothing. select's "Write" and charOut with a timeout, and how long they take. */
  srv = .TCPServerSocket~new(0, "127.0.0.1")
  c = .TCPSocket~new("127.0.0.1", srv~localPort); s = srv~accept
  c~shutdownOutput
  call sysSleep 0.3
  say "the client's end:" (s~charIn == "")
  s~writeTimeout = 1
  call time "R"
  do
    s~charOut(copies("x", 30000000))
  catch c1 = notready
  end
  say "charOut, writeTimeout 1:" time("E") "s"
  do 3
    call time "R"
    r = .Network~select(.array~of(s), 1, "Write")
    say 'select "Write", 1 s:' r~items "ready," time("E") "s"
  end
  c~abort; s~abort; srv~close
::requires "oosockets.cls"
