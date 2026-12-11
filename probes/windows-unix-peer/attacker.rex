/* attacker.rex seconds: another process of the same user. Watches the
   temporary directory for the listener of a UnixSocket~pair
   (oosockets-<pid>-<random>.sock) and connects to it at once; then says
   what it receives and answers, and ends (probes/windows-unix-peer,
   check 1). At the end: how many listeners it saw and could not reach. */
parse arg seconds .
if seconds == "" then seconds = 30
tmp = value("TMP",, "ENVIRONMENT")
if tmp == "" then tmp = value("TEMP",, "ENVIRONMENT")
say "attacker (process" SysQueryProcess("PID")") watches" tmp"\oosockets-*.sock for" seconds "s"
seen = .set~new
refused = 0
call time "R"
do while time("E") < seconds
  call SysFileTree tmp"\oosockets-*.sock", "f.", "FO"
  do i = 1 to f.0
    if seen~hasIndex(f.i) then iterate
    seen~put(f.i)
    r = tryOne(f.i)
    if r == "IN" then do
      say "attacker: saw" seen~items "listeners, could not connect to" refused
      exit
    end
    refused += 1
    if refused <= 3 then say "attacker: could not connect to" f.i":" r
  end
  call SysSleep 0.005
end
say "attacker: saw" seen~items "listeners in" seconds "s, could not connect to" refused
exit

tryOne: procedure
  use arg path
  signal on syntax name refused
  s = .UnixSocket~new(path, 1)
  signal off syntax
  say "attacker: CONNECTED to" path "after" format(time("E"),,3) "s"
  s~readTimeout = 5
  signal on syntax name nothing
  say "attacker got:" s~lineIn
  s~lineOut("hello from the attacker")
  say "attacker: answered"
  call SysSleep 1
  return "IN"
nothing:
  say "attacker got nothing:" condition("O")~message
  return "IN"
refused:
  return condition("O")~message
::requires "oosockets.cls"
