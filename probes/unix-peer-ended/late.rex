/* late.rex path gofile: listens on the Unix domain socket path, but accepts
   only once gofile exists, that is after the peer (client.rex) has written
   its line and ended; then says what peerProcess, peerUser and peerUserId
   give for a peer that ended before its connection was accepted
   (probes/unix-peer-ended, part A2). */
parse arg path gofile .
srv = .UnixServerSocket~new(path, .true)
srv~acceptTimeout = 90
say "server (process" SysQueryProcess("PID")") listens on" path", accepts only after the peer has ended"
call time "R"
do while \SysFileExists(gofile) & time("E") < 120
  call SysSleep 0.1
end
c = srv~accept
if c == .nil then do
  say "server: nobody connected"
  exit 1
end
c~readTimeout = 10
say "server: accepted; got" "'"c~lineIn"'"
say "  peerProcess:" try(c, "peerProcess")
say "  peerUser:   " try(c, "peerUser")
say "  peerUserId: " try(c, "peerUserId")
c~close; srv~close
exit

try: procedure
  use arg c, m
  signal on syntax
  return c~send(m)
syntax:
  return condition("O")~code condition("O")~message
::requires "oosockets.cls"
