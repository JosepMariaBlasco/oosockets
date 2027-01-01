o = .TLSOptions~new; o~certificate("both.pem")
s = .DTLSServerSocket~new(39557, o, "127.0.0.1"); sv = .S~new~start("go", s)
ok = 0; bad = 0; call time "R"
do while time("E") < 85
  do; c = .DTLSSocket~new("127.0.0.1", 39571, .TLSOptions~new~~trust("cert.pem"), 4); ok += 1; c~close
  catch syntax, user Sockets.Error; bad += 1
  end
end
say "through the changes:" ok "connected," bad "not"
d = .DTLSSocket~new("127.0.0.1", 39557, .TLSOptions~new~~trust("cert.pem"), 5); say "directly afterwards:" d~protocol; d~close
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
  do; c~receiveTimeout = 4; c~receive; catch syntax, user Sockets.Error; end
  c~close
