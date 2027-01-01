o = .TLSOptions~new; o~certificate("both.pem")
s = .DTLSServerSocket~new(39557, o, "127.0.0.1"); sv = .S~new~start("go", s)
do p over 39561, 39562, 39563
  t = ""; bad = 0
  do 15
    call time "R"
    do
      c = .DTLSSocket~new("127.0.0.1", p, .TLSOptions~new~~trust("cert.pem"), 12); t = t format(time("E"),,2) || "/" || right(c~protocol,1); c~close
    catch x = syntax, user Sockets.Error; bad += 1; t = t "FAIL:" x~additional[1]
    end
  end
  say p "bad" bad ":" t
end
s~close
::requires "oosockets.cls"
::class S
::method go
  use arg s
  do forever
    do; c = s~accept; .H~new~start("h", c); catch syntax, user Sockets.Error; return; end
  end
::class H
::method h
  use arg c
  do; c~receiveTimeout = 12; c~receive; catch syntax, user Sockets.Error; end
  c~close
