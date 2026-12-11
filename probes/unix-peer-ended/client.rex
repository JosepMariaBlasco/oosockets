/* client.rex path [stay]: connects to path (trying for up to 60 s), says
   who it is, and stays connected stay seconds (default 0) before it ends
   (probes/unix-peer-ended). */
parse arg path stay .
if stay == "" then stay = 0
me = SysQueryProcess("PID")
user = userName()
call time "R"
s = .nil
do until s \== .nil
  s = connect(path)
  if s == .nil then do
    if time("E") > 60 then do
      say "client: cannot connect to" path
      exit 1
    end
    call SysSleep 0.2
  end
end
s~lineOut("hello from process" me", user" user)
say "client (process" me", user" user") connected to" path", stays" stay "s"
if stay > 0 then call SysSleep stay
s~close
exit

connect: procedure
  use arg path
  signal on syntax name notyet
  return .UnixSocket~new(path, 5)
notyet:
  return .nil
userName: procedure
  u = value("USERNAME",, "ENVIRONMENT")
  if u == "" then u = value("USER",, "ENVIRONMENT")
  return u
::requires "oosockets.cls"
