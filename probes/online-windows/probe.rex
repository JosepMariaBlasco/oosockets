/* The online-windows probe (Rony's (i), 13/12/2026): see README.md.
     rexx probe.rex client WAYS FILE [system]
       a Schannel client (explicit trust of online/root.pem, or the system's
       with "system") connects to an OpenSSL server that presents FILE
       (online/), once for each letter of WAYS: "y" fetchIntermediates on,
       "n" off
     rexx probe.rex server FILE [EXTRA...]
       Windows' own server presents FILE; an OpenSSL client that trusts
       root.pem and each EXTRA (online/), fetching nothing, connects three
       times
   Both print each connection's outcome and what the HTTP server in this
   process (127.0.0.1:39847, the files of online/) was asked. */
  parse arg what rest
  dir = filespec("location", .context~package~name) || "../../tests/certs/online/"
  http = .HttpServer~new(dir)
  do
    select
      when what == "client" then do
        parse var rest ways file sys .
        do i = 1 to ways~length
          o = .TLSOptions~new
          if sys \== "system" then o~trust(dir || "root.pem")
          o~fetchIntermediates = ways~subchar(i) == "y"
          say "probe: connect" i "fetchIntermediates" o~fetchIntermediates":" attempt(dir || file, o, "openssl", "")
        end
      end
      when what == "server" then do
        parse var rest file extra
        o = .TLSOptions~new~trust(dir || "root.pem")
        do e over extra~makeArray(" ")
          o~trust(dir || e)
        end
        o~fetchIntermediates = .false
        do i = 1 to 3
          say "probe: connect" i":" attempt(dir || file, o, "", "openssl")
          call SysSleep 1
        end
        call SysSleep 3
      end
    end
  finally
    say "probe: asked" http~list
    http~stop
  end
  return

-- A server (OOSOCKETS_TLS serverTls) presenting file, and a client
-- (clientTls) with o that sends a line: "hello" back, or why not.
::routine attempt
  use arg file, o, serverTls, clientTls
  call value "OOSOCKETS_TLS", serverTls, "ENVIRONMENT"
  srv = .TLSServerSocket~new(0, .TLSOptions~new~certificate(file), "127.0.0.1")
  call value "OOSOCKETS_TLS", clientTls, "ENVIRONMENT"
  do
    t = .Peer~new~start("serve", srv)
    do
      s = .TLSSocket~new("localhost", srv~localPort, o, 20)
    catch c = syntax
      t~result
      return "refused:" c~additional[1]
    end
    s~readTimeout = 20
    s~lineOut("hello")
    r = s~lineIn
    s~close
    t~result
    return r
  catch notready
    return "failed:" s~description
  finally
    srv~close
    call value "OOSOCKETS_TLS", "", "ENVIRONMENT"
  end

::requires 'oosockets.cls'

::class Peer
::method serve
  use arg srv
  srv~acceptTimeout = 20
  c = srv~accept
  if c == .nil then return
  do
    c~readTimeout = 20
    c~lineOut(c~lineIn)
  catch notready
    say "probe: the server's side:" c~description
  finally
    c~close
  end

-- An HTTP server on 127.0.0.1:39847: /ocsp/NAME is NAME.ocsp, /FILE is FILE.
::class HttpServer
::method init
  expose srv asked dir
  use arg dir
  asked = .array~new
  srv = .TCPServerSocket~new(39847, "127.0.0.1")
  self~start("serve")
::method stop unguarded
  expose srv
  srv~close
::method list unguarded
  expose asked
  if asked~items == 0 then return "nothing"
  return asked~makeString("L", " ")
::method note unguarded
  expose asked
  use arg path
  asked~append(path)
::method serve unguarded
  expose srv
  loop
    do
      c = srv~accept
    catch syntax
      leave
    end
    self~start("answer", c)
  end
::method answer unguarded
  expose dir
  use arg c
  crlf = "0d0a"x
  do
    c~readTimeout = 10
    parse value c~lineIn with method path .
    loop
      if c~lineIn == "" then leave
    end
    parse var path "/" first "/" second "/" .
    self~note(method path~left(min(40, path~length)))
    f = dir || first
    if first == "ocsp" then f = dir || second || ".ocsp"
    if SysFileExists(f) then do
      body = charIn(f, 1, chars(f)); call stream f, "c", "close"
      c~charOut("HTTP/1.1 200 OK" || crlf || "Content-Length:" body~length || crlf || "Connection: close" || crlf || crlf || body)
    end
    else c~charOut("HTTP/1.1 404 Not Found" || crlf || "Content-Length: 0" || crlf || "Connection: close" || crlf || crlf)
  catch notready
  finally
    c~close
  end
