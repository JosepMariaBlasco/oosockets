/* through.rex: what run.sh asks of each proxy. */
srv = .TCPServerSocket~new(0, "127.0.0.1")
echo = .Echo~new
echo~start("run", srv)
port = srv~localPort
bad = 0
do p over .array~of("http://127.0.0.1:18881", "http://ana:secret@127.0.0.1:18882", "http://127.0.0.1:18883", -
                    "socks5://127.0.0.1:18884", "socks5h://127.0.0.1:18884", "socks5h://ana:secret@127.0.0.1:18885", -
                    "http://ana:secret@127.0.0.1:18886", "socks4://ana@127.0.0.1:18887", "socks5h://127.0.0.1:18887")
  do host over .array~of("localhost", "127.0.0.1")
    s = .TCPSocket~viaProxy(p, host, port, 10)
    s~readTimeout = 10
    data = xrange()~copies(1000)
    s~start("charOut", data)
    ok = s~charIn(, data~length) == data
    s~close
    if \ok then bad += 1
    say p host "->" ok
  catch c = syntax
    bad += 1
    say p host "->" c~message
  end
end
-- what each refuses, and how it is said
do p over .array~of("http://127.0.0.1:18882", "http://ana:wrong@127.0.0.1:18882", "http://127.0.0.1:18881", "http://127.0.0.1:18883", -
                    "socks5h://127.0.0.1:18884", "socks5h://127.0.0.1:18885", "socks5h://ana:wrong@127.0.0.1:18885", "http://127.0.0.1:18884", -
                    "http://127.0.0.1:18886", "http://ana:wrong@127.0.0.1:18886", "socks4://127.0.0.1:18887", "socks4a://127.0.0.1:18887")
  do
    s = .TCPSocket~viaProxy(p, "127.0.0.1", 1, 10)          -- nobody listens on 1
    bad += 1
    say p "-> connected"
  catch c = syntax
    say p "->" c~additional[6] c~message
  end
end
say "bad:" bad
srv~close
exit bad
::class Echo
::method run unguarded
  use arg srv
  loop
    self~start("one", srv~accept)
  catch syntax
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
