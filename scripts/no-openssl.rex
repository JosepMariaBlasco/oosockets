#!/usr/bin/env rexx
/* With no OpenSSL 3 or later to be found (the CI hides Homebrew's on macOS, or
   points OOSOCKETS_OPENSSL at a directory without one): every way into
   OpenSSL's TLS and DTLS must throw Sockets.Error saying what to do, and
   nothing else may break (the plain sockets' tests run after this). Needs
   oosockets.cls and its library on REXX_PATH and the library path.
     rexx no-openssl.rex <tests/certs> [windows]
   The text expected: with OOSOCKETS_OPENSSL set, that OpenSSL 3 or later is not
   in its directory; else what each system says when it finds none by
   itself. windows: Windows, where Schannel does TLS without OpenSSL, and
   reads the certificate files: only the DTLS server, and everything with
   OOSOCKETS_TLS=openssl, need OpenSSL; the DTLS client, which uses OpenSSL
   when it can, is then Schannel's (which cannot present a certificate of
   the client's own: that needs OpenSSL too).                             */

  parse arg certs mode
  sep = .file~separator
  if certs~right(1) \== sep then certs = certs || sep
  windows = mode~strip~lower == "windows"
  dir = value("OOSOCKETS_OPENSSL", , "ENVIRONMENT")
  parse source os .
  if dir \== "" then
    want = "OpenSSL 3 or later not found in" dir "(OOSOCKETS_OPENSSL)"
  else if os~upper~pos("DARWIN") > 0 | os~upper~pos("MAC") > 0 then
    want = "OpenSSL 3 or later not found; install it with ""brew install openssl"" or ""sudo port install openssl"""
  else if os~upper~pos("WINDOWS") > 0 then do
    arch = "-x64"                       -- OpenSSL's own names; 32 bit has none
    if .RexxInfo~architecture == 32 then arch = ""
    want = "OpenSSL 3 or later not found; put libssl-3"arch".dll and libcrypto-3"arch".dll (or those of a later OpenSSL) next to oosockets.dll"
  end
  else
    want = "OpenSSL 3 or later not found; install it with the system's package manager"
  say "expected:" want
  failures = 0
  v = .TLSOptions~openSSLVersion                -- no OpenSSL: .nil
  if v == .nil then say "ok: TLSOptions~openSSLVersion is .nil"
  else do
    say "FAILED: TLSOptions~openSSLVersion is" v; failures += 1
  end
  srv = .TCPServerSocket~new(0, "127.0.0.1")
  port = srv~localPort
  do
    if windows then do
      call works "TLSOptions~trust", 'x = .TLSOptions~new~~trust("'certs'ca.pem")'
      call works "TLSOptions~trust (PKCS#12)", 'x = .TLSOptions~new~~trust("'certs'server.p12", "test")'
      call works "TLSOptions~certificate", 'x = .TLSOptions~new~~certificate("'certs'server.p12", "test")'
      call works "TLSOptions~certificate (PEM)", 'x = .TLSOptions~new~~certificate("'certs'server.pem")'
      opts = .TLSOptions~new~~certificate(certs"server.pem")
      call try "DTLSServerSocket~new", 'x = .DTLSServerSocket~new(0, opts, "127.0.0.1")'
      call schannelDTLS port
      -- ... but not with a certificate of the client's own: that needs OpenSSL
      cert = .TLSOptions~new~~certificate(certs"client.pem")
      call try "DTLSSocket~new with a client's certificate", 'x = .DTLSSocket~new("127.0.0.1",' port', cert, 2)'
      call value "OOSOCKETS_TLS", "openssl", "ENVIRONMENT"
    end
    call try "TLSSocket~new", 'x = .TLSSocket~new("127.0.0.1",' port', , 5)'
    if \windows then
      call try "TLSOptions~trust", 'x = .TLSOptions~new~~trust("'certs'ca.pem")'
    call try "TLSOptions~certificate", 'x = .TLSOptions~new~~certificate("'certs'server.p12", "test")'
    call try "DTLSSocket~new", 'x = .DTLSSocket~new("127.0.0.1",' port', , 5)'
    s = .TCPSocket~new("127.0.0.1", port)       -- a plain one still connects
    c = srv~accept
    do
      call try "TCPSocket~startTLS", 's~startTLS'
    finally
      c~close
    end
  finally                                       -- however it ends: the setting back, the server closed
    if windows then
      call value "OOSOCKETS_TLS", "", "ENVIRONMENT"
    srv~close
  end
  say "plain sockets connected; failures:" failures
  exit failures > 0

-- Without OpenSSL, Windows' DTLS client is Schannel's: DTLSSocket~new to a
-- port where nobody answers fails, but not for want of OpenSSL.
schannelDTLS: procedure expose failures want
  use arg port
  do
    x = .DTLSSocket~new("127.0.0.1", port, , 2)
  catch c = syntax, user Sockets.Error
    a = c~additional
    if c~condition == "USER SOCKETS.ERROR", a[1]~pos("OpenSSL") == 0 then
      say "ok: DTLSSocket~new (Schannel) without OpenSSL:" a[1]
    else do
      say "FAILED: DTLSSocket~new (Schannel) without OpenSSL:" c~code a[1]; failures += 1
    end
    return
  end
  say "FAILED: DTLSSocket~new (Schannel) connected to nobody"; failures += 1
  return

works: procedure expose failures opts
  use arg what, code
  do
    interpret code
  catch c = syntax, user Sockets.Error
    say "FAILED:" what":" c~code c~additional[1]; failures += 1
    return
  end
  say "ok:" what "works"
  return

try: procedure expose want failures s opts cert
  use arg what, code
  do
    interpret code
  catch c = syntax, user Sockets.Error
    a = c~additional
    if c~condition == "USER SOCKETS.ERROR", a[1]~pos(want) > 0 then
      say "ok:" what":" a[1]
    else do
      say "FAILED:" what":" c~code a[1]; failures += 1
    end
    return
  end
  say "FAILED:" what "did not raise a condition"; failures += 1
  return

::requires "oosockets.cls"
