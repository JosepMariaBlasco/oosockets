/* PROBE (openssl4-probe): why DTLSSocket.testGroup's
   test_a_keytool_keystore_on_both_ends hangs with OpenSSL 4.1.1 (Arch
   Linux) while TLSSocket's passes. Each case: a server with acceptTimeout,
   a client in another activity; both results said, with the time. */
  parse arg certs
  if certs == "" then certs = "../../tests/certs"
  sep = .file~separator
  k = certs || sep || "keytool.p12"; srvPem = certs || sep || "server.pem"; ca = certs || sep || "ca.pem"
  cases = .array~of( -
    .array~of("A dtls keytool/keytool", "DTLS", .TLSOptions~new~certificate(k, "123456"), .TLSOptions~new~trust(k, "123456")), -
    .array~of("B dtls server.pem/trust keytool", "DTLS", .TLSOptions~new~certificate(srvPem), .TLSOptions~new~trust(k, "123456")), -
    .array~of("C dtls keytool/trust ca.pem", "DTLS", .TLSOptions~new~certificate(k, "123456"), .TLSOptions~new~trust(ca)), -
    .array~of("D tls keytool/keytool", "TLS", .TLSOptions~new~certificate(k, "123456"), .TLSOptions~new~trust(k, "123456")) )
  do c over cases
    say
    say "==" c[1] time("L")
    call runCase c[2], c[3], c[4]
  end
  exit 0

::routine runCase
  use arg kind, srvOpts, cliOpts
  if kind == "DTLS" then srv = .DTLSServerSocket~new(0, srvOpts, "127.0.0.1")
  else srv = .TLSServerSocket~new(0, srvOpts, "127.0.0.1")
  srv~acceptTimeout = 15
  msg = .Client~new~start("run", kind, srv~localPort, cliOpts)
  a = .nil
  do
    a = srv~accept
    if a == .nil then say "  server: accept timed out" time("L")
    else do
      say "  server: accepted" time("L")
      if kind == "DTLS" then do
        a~receiveTimeout = 10
        d = a~receive
        if d == .nil then say "  server: receive timed out"; else do; say "  server: got" d~data; a~send(d~data); end
      end
      else do
        l = a~lineIn; say "  server: got" l; a~lineOut(l)
      end
    end
  catch co = syntax
    say "  server:" co~code co~message
    if co~additional~items >= 2 then say "          " co~additional[1] "|" co~additional[2]
  end
  if a \== .nil then a~close
  srv~close
  say "  client:" msg~result time("L")

::class Client
::method run
  use arg kind, port, opts
  do
    if kind == "DTLS" then do
      s = .DTLSSocket~new("localhost", port, opts, 10)
      s~receiveTimeout = 10
      s~send("hello")
      d = s~receive
      r = "got" (d \== .nil)~?("'"d~data"'", ".nil") s~protocol
    end
    else do
      s = .TLSSocket~new("localhost", port, opts, 10)
      s~lineOut("hello")
      r = "got '"s~lineIn"'" s~protocol
    end
    s~close
    return r
  catch co = syntax
    t = co~code co~message
    if co~additional~items >= 2 then t = t "|" co~additional[1] "|" co~additional[2]
    return t
  end

::requires "oosockets.cls"
