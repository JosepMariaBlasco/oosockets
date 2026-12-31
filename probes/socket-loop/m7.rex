/* a server socket behind a proxy (BIND), a socket read elsewhere, UDP, DTLS */
lp=.SocketLoop~new; lp~useWaker=.true; h=.Chat~new
lp~add(.UDPSocket~new(0,"127.0.0.1"),h,"datagram")   -- so that run does not end
proxy=.BindProxy~new; done=proxy~start("bind",.false,"220 ready"||"0d0a"x)
srv=.TCPServerSocket~viaProxy("socks5://127.0.0.1:"proxy~port, ,20)
lp~add(srv,h,"accepted"); m=lp~start("run"); call sysSleep .3; t=lp~turns
o=.TCPSocket~new("127.0.0.1",srv~localPort,20); o~readTimeout=5; o~lineOut("via proxy"); say "BIND:" o~lineIn; call sysSleep .5
say "BIND: accepted" h~n "time(s), turns while idle" t "then" lp~turns; o~close; call sysSleep .1
/* read elsewhere */
s=.TCPServerSocket~new(0,"127.0.0.1"); a=.TCPSocket~new("127.0.0.1",s~localPort); b=s~accept
r=.Rd~new~start("go",b); call sysSleep .1; lp~add(b,h,"lineArrived","Line"); a~charOut("half"); t=lp~turns; call sysSleep 1
say "read elsewhere: turns in 1 s" lp~turns-t; a~charOut(" and the rest"||"0d0a"x); say "  the reader got" r~result; a~readTimeout=5; a~lineOut("mine"); say "  then the loop" a~lineIn; a~close
/* UDP */
u=.UDPSocket~new(0,"127.0.0.1"); lp~add(u,h,"datagram"); v=.UDPSocket~new(0,"127.0.0.1"); v~send("ping","127.0.0.1",u~localPort); v~receiveTimeout=2; d=v~receive; say "UDP:" d~data; lp~remove(u)
/* DTLS */
t="loop7.pem"; if sysFileExists(t) then call sysFileDelete t
.Certificate~selfSigned(t); so=.TLSOptions~new; so~certificate(t); co=.TLSOptions~new; co~trust(t)
ds=.DTLSServerSocket~new(0,so,"127.0.0.1"); lp~add(ds,h,"dtlsAccepted"); dc=.DTLSSocket~new("127.0.0.1",ds~localPort,co)
dc~send("ping"); dc~receiveTimeout=3; d=dc~receive; say "DTLS:" d~data; t0=lp~turns; dc~close; call sysSleep 1; say "DTLS: turns in 1 s after its end" lp~turns-t0 "end seen" h~ended
lp~stop; r=m~result; call sysFileDelete t; ds~close; srv~close; proxy~close
exit
::class Rd
::method go unguarded; use arg b; return b~lineIn
::class Chat
::method init; expose n ended; n=0; ended=0
::attribute n unguarded
::attribute ended unguarded
::method accepted; expose n; use arg s, l; n+=1; l~add(s~accept, self, "lineArrived", "Line")
::method lineArrived; use arg c, l; c~lineOut(c~lineIn~upper)
::method datagram; use arg u, l; d=u~receive; u~send(d~data~upper, d~address, d~port)
::method dtlsAccepted; use arg s, l; l~add(s~accept, self, "dtlsData")
::method connectionEnded; expose ended; use arg c, l; ended+=1; c~close
::method dtlsData; expose ended; use arg c, l; d=c~receive; if d==.nil then do; ended+=1; return; end; c~send(d~data~upper)
::class ProxyPeer
::method init unguarded
  expose srv certificate
  use strict arg certificate = "", address = "127.0.0.1"
  srv = .TCPServerSocket~new(0, address)
::method port unguarded
  expose srv
  return srv~localPort
::method close unguarded
  expose srv
  srv~close

-- Accepts one client. steps: how many bytes to read ("HEAD": up to an empty
-- line) and what to answer, by turns; "CLOSE" ends there. Then, with a port,
-- passes the bytes to and from 127.0.0.1's; without one, waits for the
-- client to close. Returns what it read, an Array.
::method run unguarded
  expose srv certificate
  use strict arg steps, port = .nil, delay = 0
  got = .array~new
  c = srv~accept
  other = .nil
  do
    c~readTimeout = 20
    if certificate \== "" then do
      c~startTLSServer(serverOptions(certificate, "test"))
    catch syntax                               -- the client did not want it
      return got
    end
    do i = 1 to steps~items
      if i // 2 == 0 then do
        c~charOut(steps[i])
        iterate
      end
      if steps[i] == "CLOSE" then return got
      if steps[i] == "HEAD" then do
        data = ""
        do until data~right(4) == crlf(2)
          data ||= c~charIn
        end
      end
      else data = c~charIn(, steps[i])
      got~append(data)
    end
    if port \== .nil then do
      other = .TCPSocket~new("127.0.0.1", port)
      other~readTimeout = 20
      back = self~start("pump", other, c, delay)
      self~pump(c, other)
      x = back~result
    end
    else c~read
  catch notready
  finally
    c~close
    if other \== .nil then other~close
  end
  return got

-- Two clients, one after the other.
::method twice unguarded
  use strict arg first, second
  one = self~run(first)
  return .array~of(one, self~run(second))

::method client unguarded
  expose srv
  return srv~accept

-- For BIND: the greeting, the request, and the second answer a byte at a time.
::method slowly unguarded
  expose srv
  use strict arg greeting, first, second
  c = srv~accept
  do
    c~readTimeout = 20
    c~charIn(, 4); c~charOut(greeting)
    c~charIn(, 10); c~charOut(first)
    c~noDelay = .true
    do i = 1 to second~length
      call SysSleep 0.05
      c~charOut(second~subchar(i))
    end
    c~read
  catch notready
  finally
    c~close
  end
  return 0

-- A TLS host that, once it has read a byte, sends a line in two records.
::method twoRecords unguarded
  expose srv
  c = srv~accept
  do
    c~readTimeout = 20
    c~startTLSServer(serverOptions("server.pem", "test"))
    x = c~charIn
    c~charOut("ab"); c~charOut("c" || crlf())
    c~read
  catch notready
  finally
    c~close
  end
  return 0

-- run twice, one client after the other: the second with port.
::method runTwice unguarded
  use strict arg first, second, port = .nil
  return self~run(first)~appendAll(self~run(second, port))

::method pump unguarded
  use arg from, to, delay = 0
  loop
    if delay > 0 then call sysSleep delay    -- so that several records come together
    to~charOut(from~read)
  catch notready
    do
      to~shutdownOutput
    catch notready
    end
  end

-- A SOCKS proxy that does BIND: listens, on 127.0.0.1, for who is to connect.
-- bind: four, SOCKS4; early, what the peer is made to say at once, in the same
-- piece as the answer. Returns the request.
::class BindProxy subclass ProxyPeer
::method init unguarded
  expose out
  use strict arg
  self~init:super
  out = .TCPServerSocket~new(0, "127.0.0.1")
::method outside unguarded
  expose out
  return out~localPort
::method close unguarded
  expose out
  out~close
  self~close:super
::method bind unguarded
  expose out
  use strict arg four, early
  c = self~client; p = .nil; asked = ""
  do
    c~readTimeout = 20
    if four then do
      asked = c~charIn(, 8)
      do n = 1 until x == "00"x
        x = c~charIn
      end
      c~charOut("005A"x || out~localPort~d2c(2) || "7F000001"x)
    end
    else do
      x = c~charIn(, 2)
      c~charIn(, x~right(1)~c2d)
      c~charOut("0500"x)
      asked = c~charIn(, 10)
      c~charOut("05000001 7F000001"x || out~localPort~d2c(2))
    end
    out~acceptTimeout = 20
    p = out~accept
    if p == .nil then return asked
    p~readTimeout = 20
    if four then c~charOut("005A"x || p~remotePort~d2c(2) || "7F000001"x || early)
    else c~charOut("05000001 7F000001"x || p~remotePort~d2c(2) || early)
    back = self~start("pump", p, c)
    self~pump(c, p)
    x = back~result
  catch notready
  catch syntax                                  -- closed by the test
  finally
    c~close
    if p \== .nil then p~close
  end
  return asked


::routine crlf; use arg n=1; return "0d0a"x~copies(n)
::requires "oosockets.cls"
