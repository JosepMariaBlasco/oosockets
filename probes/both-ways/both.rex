/* test_https_proxy_both_ways_at_once (Proxies.testGroup), many times, and
   where everybody is when it fails.  both.rex [rounds [load]]: load, as many
   activities that only count.  Needs what scripts/test.sh sets, and the
   current directory tests/. */
parse arg rounds load .
if rounds == "" then rounds = 50
if load == "" then load = 0
parse version v; say v "rounds" rounds "load" load
.local~stop = .false
do load; .Busy~new~start("run"); end
bad = 0; slowest = 0; all = time("E")
do n = 1 to rounds
  .local~where = .directory~new
  call time "R"
  why = round()
  t = time("E")
  slowest = max(slowest, t)
  if why \== "" then do
    bad += 1
    say "ROUND" n "WRONG after" t~format(, 2)"s:" why
    do k over .where~allIndexes~sort; say "   " k":" .where[k]; end
    .stream~new("STDOUT")~flush
    leave
  end
end
.local~stop = .true
say "##### bad" bad "of" min(n, rounds) "slowest" slowest~format(, 2)"s"
exit bad

::requires 'oosockets.cls' namespace oo
::requires 'peer.cls'

::routine note
  use arg who, what
  .where[who] = what "at" time("L")

::routine round
  peer = oo:TCPServerSocket~new(0, "127.0.0.1"); srv = oo:TCPServerSocket~new(0, "127.0.0.1")
  part = .Part~new
  msg = part~start("echo", peer); asked = part~start("proxy", srv, peer~localPort)
  s = oo:TLSSocket~viaProxy("https://localhost:"srv~localPort, "localhost", 443, oo:TLSOptions~new~~trust(certFile("ca.pem")), 20, oo:TLSOptions~new~~trust(certFile("selfsigned.pem")))
  s~readTimeout = 60; s~writeTimeout = 60
  writing = part~start("write", s)
  do i = 1 to 300
    call note "5 reader", "line" i
    t0 = time("E")
    line = s~lineIn
    if line \== i "y"~copies(8000) then do
      call note "5 reader", "line" i "length" line~length "begins <"line~left(20)"> after" (time("E") - t0)"s," s~state s~description
      f = s~failure; if f \== .nil then call note "6 reader's failure", f~makeString("L", " | ")
      call note "7 writer's socket now", s~state s~description
      call SysSleep 3
      return "line" i
    end
  end
  x = writing~result
  s~lineOut("bye"); s~close
  x = msg~result; x = asked~result
  peer~close; srv~close
  return ""

::class Busy
::method run
  do while \.stop; do j = 1 to 1000; x = j * 3; end; end

::class Part
::method write unguarded
  use arg s
  do i = 1 to 300
    call note "1 writer", "line" i
    r = s~lineOut(i "y"~copies(8000))
    if r \== 0 then call note "1b writer", "line" i "gave" r s~description
  end
  call note "1 writer", "done"
  return 0
::method echo unguarded
  use arg srv
  c = srv~accept
  do
    c~readTimeout = 10
    c~startTLSServer(serverOptions("server.pem", "test"))
    loop i = 1
      call note "3 echo", "reads" i
      line = c~lineIn
      if line == "bye" then leave
      call note "3 echo", "writes" i "length" line~length
      c~lineOut(line)
    catch e = notready
      call note "3b echo", "line" i "NOTREADY" c~description
    end
  finally
    c~close
  end
  return 0
::method proxy unguarded
  use arg srv, port
  c = srv~accept
  c~readTimeout = 20
  do
    c~startTLSServer(serverOptions("selfsigned.pem", "test"))
    data = ""
    do until data~right(4) == "0D0A0D0A"x; data ||= c~charIn; end
    c~charOut("HTTP/1.1 200 Connection established" || "0D0A0D0A"x)
    other = oo:TCPSocket~new("127.0.0.1", port)
    other~readTimeout = 20
    back = self~start("pump", other, c, "4 back")
    self~pump(c, other, "2 forth")
    x = back~result
  finally
    c~close
    if var("other") then other~close
  end
  return 0
::method pump unguarded
  use arg from, to, who
  loop i = 1
    call note who, "reads" i
    data = from~read
    call note who, "writes" i "length" data~length
    to~charOut(data)
  catch notready
    call note who"b", "round" i "NOTREADY, from:" from~description "to:" to~description
    do; to~shutdownOutput; catch notready; end
  end
