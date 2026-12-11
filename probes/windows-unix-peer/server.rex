/* server.rex path count [pidfile gofile]: accepts count connections on the
   Unix domain socket path and says who the peer is: peerProcess, peerUser,
   peerUserId (probes/windows-unix-peer, checks 2 and 3). With pidfile and
   gofile: writes the peer's process id to pidfile, waits until gofile
   exists (the peer has ended and its id may have gone to another process),
   and asks again. */
parse arg path count pidfile gofile .
if count == "" then count = 1
say "server (process" SysQueryProcess("PID")", user" value("USERNAME",, "ENVIRONMENT")") listens on" path
srv = .UnixServerSocket~new(path, .true)
call lineout path".ready", "ready"; call lineout path".ready"
do n = 1 to count
  c = srv~accept
  c~readTimeout = 30
  say "server: got" pp(c~lineIn)
  call who c, "while the peer runs"
  if pidfile \== "" then do
    call SysFileDelete pidfile
    call lineout pidfile, c~peerProcess; call lineout pidfile
    call time "R"
    do while \SysFileExists(gofile) & time("E") < 900
      call SysSleep 0.2
    end
    say "server:" gofile "after" format(time("E"),,1) "s:" linein(gofile)
    call stream gofile, "c", "close"
    call who c, "after the peer ended"
  end
  c~close
end
srv~close
exit

who: procedure
  use arg c, when
  say "server," when":"
  say "  peerProcess:" try(c, "peerProcess")
  say "  peerUser:   " try(c, "peerUser")
  say "  peerUserId: " try(c, "peerUserId")
  return
try: procedure
  use arg c, m
  signal on syntax
  return c~send(m)
syntax:
  return condition("O")~code condition("O")~message
pp: return "'"arg(1)"'"
::requires "oosockets.cls"
