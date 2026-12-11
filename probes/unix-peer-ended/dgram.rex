/* dgram.rex: UnixDatagramSocket's (c) and (d) of P16 on this system
   (probes/unix-peer-ended): a socket made without a path gets a name of
   the system's choice and can be answered; close removes its file; and
   sendTimeout ends a send to a receiver that never reads. */
tmp = value("TMPDIR",, "ENVIRONMENT")
if tmp == "" then tmp = "/tmp"
tmp = strip(tmp, "T", "/")
u = .UnixDatagramSocket~new
say "a socket without a path: path" show(u~path)
r = .UnixDatagramSocket~new(tmp"/oo-dgram-r.sock", .true)
r~receiveTimeout = 5; u~receiveTimeout = 5
u~send("ping", r~path)
d = r~receive
say "r got" pp(d~data) "from" show(d~address)
r~send("pong", d~address)
say "u got" pp(u~receive~data)
p = u~path
u~close
if p~left(1) == "00"x then say "after close: an abstract name, no file"
else say "after close, its file is left:" SysFileExists(p)
r~close

s = .UnixDatagramSocket~new(tmp"/oo-dgram-silent.sock", .true)   -- never reads
w = .UnixDatagramSocket~new
w~sendTimeout = 1
say "sendTimeout" w~sendTimeout", option SO_SNDTIMEO" w~option("SO_SNDTIMEO")
n = 0
call time "R"
signal on syntax name timedOut
do forever
  w~send("datagram" n + 1, s~path)
  n += 1
end
timedOut:
say "sent" n", then after" format(time("E"),,3) "s:" condition("O")~code condition("O")~message
w~close; s~close
exit

show: return "'"arg(1)~changestr("00"x, "@")"'"
pp: return "'"arg(1)"'"
::requires "oosockets.cls"
