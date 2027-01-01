/* through.rex: what run.sh asks of each proxy. */
parse arg certs
srv = .TCPServerSocket~new(0, "127.0.0.1")
tlsProxy = .TLSOptions~new~~trust(certs"selfsigned.pem")
echo = .Echo~new
echo~start("run", srv)
port = srv~localPort
bad = 0
do p over .array~of("http://127.0.0.1:18881", "http://ana:secret@127.0.0.1:18882", "http://127.0.0.1:18883", -
                    "socks5://127.0.0.1:18884", "socks5h://127.0.0.1:18884", "socks5h://ana:secret@127.0.0.1:18885", -
                    "http://ana:secret@127.0.0.1:18886", "socks4://ana@127.0.0.1:18887", "socks5h://127.0.0.1:18887", -
                    "https://localhost:18888", "https://ana:secret@localhost:18889")
  do host over .array~of("localhost", "127.0.0.1")
    s = .TCPSocket~viaProxy(p, host, port, 10, tlsProxy)
    s~readTimeout = 10
    data = xrange()~copies(1000)
    s~start("charOut", data)
    ok = s~charIn(, data~length) == data
    s~close
    if \ok then bad += 1
    say p host "->" ok
  catch c = syntax, user Sockets.Error
    bad += 1
    say p host "->" c~additional[1]
  end
end
-- TLS to the host, through a proxy in clear and inside the TLS to one
tls = .TLSServerSocket~new(0, .TLSOptions~new~~certificate(certs"server.pem", "test"), "127.0.0.1")
echo~start("run", tls)
do p over .array~of("http://127.0.0.1:18883", "https://localhost:18888", "https://ana:secret@localhost:18889")
  do
    s = .TLSSocket~viaProxy(p, "localhost", tls~localPort, .TLSOptions~new~~trust(certs"ca.pem"), 10, tlsProxy)
    s~readTimeout = 60
    data = xrange()~copies(80000)               -- 20 MB
    call time "R"
    s~start("charOut", data)
    got = .mutableBuffer~new(, data~length)
    do while got~length < data~length
      got~append(s~read)
    end
    ok = got~string == data
    t = time("E")
    s~close
    if \ok then bad += 1
    say p "TLS ->" ok s~string "20 MB there and back in" t~format(, 1) "s"
  catch c = syntax, user Sockets.Error
    bad += 1
    say p "TLS ->" c~additional[1]
  end
end
-- what each refuses, and how it is said
do p over .array~of("http://127.0.0.1:18882", "http://ana:wrong@127.0.0.1:18882", "http://127.0.0.1:18881", "http://127.0.0.1:18883", -
                    "socks5h://127.0.0.1:18884", "socks5h://127.0.0.1:18885", "socks5h://ana:wrong@127.0.0.1:18885", "http://127.0.0.1:18884", -
                    "http://127.0.0.1:18886", "http://ana:wrong@127.0.0.1:18886", "socks4://127.0.0.1:18887", "socks4a://127.0.0.1:18887", -
                    "https://localhost:18888", "https://localhost:18889", "https://ana:wrong@localhost:18889", "https://localhost:18883")
  do
    s = .TCPSocket~viaProxy(p, "127.0.0.1", 1, 10, tlsProxy)          -- nobody listens on 1
    bad += 1
    say p "-> connected"
  catch c = syntax, user Sockets.Error
    say p "->" c~additional[6] c~additional[1]
  end
end
say "bad:" bad
srv~close; tls~close
exit bad
::class Echo
::method run unguarded
  use arg srv
  loop
    self~start("one", srv~accept)
  catch syntax, user Sockets.Error
    nop
  end
::method one unguarded
  use arg c
  loop
    c~charOut(c~read)
  catch notready
    c~close
  end
::requires "oosockets.cls"
