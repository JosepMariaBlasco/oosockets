/* What Windows' chain engine builds for a chain with an intermediate, when
   the root is trusted explicitly (Schannel, schTrust): the library built
   with OOSOCKETS_PROBE_CHAIN prints each chain's elements and their
   status. Server: tests/certs/rev/good.pem (leaf + intermediate). */
parse arg certs
sep = .file~separator
do tls over "", "openssl"
  call value "OOSOCKETS_TLS", tls, "ENVIRONMENT"
  say "=== client and server with OOSOCKETS_TLS="tls
  srv = .TLSServerSocket~new(0, .TLSOptions~new~certificate(certs || sep || "rev" || sep || "good.pem"), "127.0.0.1")
  t = .Acceptor~new~start("serve", srv)
  do
    s = .TLSSocket~new("localhost", srv~localPort, .TLSOptions~new~trust(certs || sep || "rev" || sep || "root.pem"), 10)
    s~lineOut("hello"); say "client got:" s~lineIn
    s~close
  catch c = syntax
    say "client failed:" c~additional[1]
  end
  say "server:" t~result
  srv~close
end
::requires "oosockets.cls"
::class Acceptor
::method serve
  use arg srv
  c = srv~accept
  do
    c~readTimeout = 10
    c~lineOut(c~lineIn)
    return "OK"
  catch notready
    return c~description
  finally
    c~close
  end
