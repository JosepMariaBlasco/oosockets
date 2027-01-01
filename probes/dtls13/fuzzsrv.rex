o = .TLSOptions~new; o~certificate("both.pem")
s = .DTLSServerSocket~new(39556, o, "127.0.0.1"); s~acceptTimeout = 8; n = 0; say "up"
do forever
  c = s~accept; if c == .nil then leave; n += 1
  do; c~receiveTimeout = 0.2; d = c~receive; if d \== .nil then do; say c~protocol d~data; c~send("ok"); end; catch x = syntax, user Sockets.Error; end; c~close
end
say "accepted" n; s~close
::requires "oosockets.cls"
