-- background servers for the client examples
do p over .array~of(80, 7000, 8888)
  .Echo~new(.TCPServerSocket~new(p))~start("run")
end
o = .TLSOptions~new~~certificate("server.p12", "secret", , "server.ocsp")
o~protocols = .array~of("h2", "http/1.1")
.Echo~new(.TLSServerSocket~new(443, o))~start("run")
o = .TLSOptions~new~~certificate("server.p12", "secret")~~trust("clients-ca.pem")
o~clientCertificate = "request"
.Echo~new(.TLSServerSocket~new(9999, o, "127.0.0.1"))~start("run")
.Echo~new(.TCPServerSocket~new(587))~start("smtp")
say "ready"
call SysSleep 900
::class Echo
::method init
  expose srv
  use arg srv
::method run unguarded
  expose srv
  do forever
    s = srv~accept
    s~readTimeout = 5
    .Echo~new(s)~start("one")
  end
::method one
  expose srv
  do
    l = srv~lineIn
    if l~startsWith("HEAD") then srv~lineOut("HTTP/1.1 200 OK")
    else srv~lineOut(l~upper)
  catch notready
    nop
  finally
    srv~close
  end
::method smtp
  expose srv
  do forever
    s = srv~accept
    s~lineOut("220 smtp.example.com ESMTP"); s~lineIn
    s~lineOut("250-smtp.example.com"); s~lineOut("250 STARTTLS"); s~lineIn
    s~lineOut("220 Ready to start TLS")
    s~startTLSServer(.TLSOptions~new~~certificate("server.p12", "secret"))
    s~lineIn
  end
::requires "oosockets.cls"
