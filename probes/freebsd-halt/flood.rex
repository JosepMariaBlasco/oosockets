/* The flood of Halt.testGroup, halted again and again; one that goes on is looked at from outside. */
parse arg times
stuck = 0
do i = 1 to times
  srv = .TCPServerSocket~new(0, "127.0.0.1")
  c = .TCPSocket~new("127.0.0.1", srv~localPort); peer = srv~accept
  c~bufferOutput = .true
  w = .Waiter~new; m = w~start("flood", c); call sysSleep 0.5
  last = -1
  do 100
    now = w~written; if now > 0, now == last then leave
    last = now; call sysSleep 0.3
  end
  call time "R"; m~halt
  do 100 while \m~completed; call sysSleep 0.05; end
  if m~completed then say i "written" w~written m~result "in" time("E")
  else do
    stuck += 1; say "***" i "STUCK: written" w~written "after the HALT; before it" now
    address system "sh probes/freebsd-halt/look.sh" SysQueryProcess("PID")
    say "    written now" w~written "completed" m~completed
    if stuck == 3 then leave
  end
  peer~close; c~close; srv~close
  if stuck > 0, \m~completed then do; call sysSleep 1; say "    after the close:" m~completed; end
end
say "stuck:" stuck "of" min(i, times)
exit 0
::requires "oosockets.cls"
::class Waiter
::attribute written get unguarded
::method flood unguarded
  expose written
  use arg s
  line = copies("x", 1000); written = 0
  loop 1000000
    written += 1
    s~lineOut(line)
  catch halt
    return "HALT at" sigl
  end
  return "all written?!"
