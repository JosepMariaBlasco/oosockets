/* server.rex path count [pidfile gofile [close]]: accepts count connections
   on the Unix domain socket path (waiting 90 s at most) and says who the
   peer is: peerProcess, peerUser, peerUserId (probes/unix-peer-ended,
   checks 2 and 3). With pidfile and gofile: writes the peer's process id to
   pidfile, waits until gofile exists (the peer has ended and its id may
   have gone to another process), and asks again. With close: closes the
   connection before it writes pidfile, so that nothing of ours refers to
   the peer while its id is hunted. */
parse arg path count pidfile gofile close .
if count == "" then count = 1
say "server (process" SysQueryProcess("PID")", user" userName()") listens on" path
srv = .UnixServerSocket~new(path, .true)
srv~acceptTimeout = 90
call lineout path".ready", "ready"; call lineout path".ready"
do n = 1 to count
  c = srv~accept
  if c == .nil then do
    say "server: nobody connected in 90 s"
    leave
  end
  c~readTimeout = 30
  say "server: got" pp(c~lineIn)
  call who c, "while the peer runs"
  if pidfile \== "" then do
    peerPid = c~peerProcess
    if close == "close" then do
      c~close
      say "server: closed the connection; nothing of ours refers to process" peerPid
    end
    call SysFileDelete pidfile
    call lineout pidfile, peerPid; call lineout pidfile
    call time "R"
    do while \SysFileExists(gofile) & time("E") < 900
      call SysSleep 0.2
    end
    say "server:" gofile "after" format(time("E"),,1) "s:" linein(gofile)
    call stream gofile, "c", "close"
    if close \== "close" then call who c, "after the peer ended"
  end
  if close \== "close" then c~close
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
userName: procedure
  u = value("USERNAME",, "ENVIRONMENT")
  if u == "" then u = value("USER",, "ENVIRONMENT")
  return u
::requires "oosockets.cls"
