/* ports.rex: connections made and left as fast as it goes: when are the machine's ports used up, what does ooSockets say, and how many wait (TIME_WAIT)? */
srv = .TCPServerSocket~new(0, "127.0.0.1"); .P~new~start("run", srv); call time "R"
address system "sysctl net.inet.ip.portrange.first net.inet.ip.portrange.last net.inet.tcp.msl"
say "waiting before:" waiting(); bad = 0; good = 0; call time "R"
do while time("E") < 60, bad < 5
  r = one(srv~localPort)
  if r == "" then good += 1; else do; bad += 1; say "   after" good "connections and" format(time("E"), , 1) "s:" r", waiting:" waiting(); end
end
say good "connections in" format(time("E"), , 1) "s, waiting then:" waiting(); call SysSleep 35; say "35 s later:" waiting() "waiting, and a connection:" word(one(srv~localPort) "right", 1)
srv~close; exit 0
one: procedure; use arg port; signal on syntax; s = .TCPSocket~new("127.0.0.1", port, 5); s~close; return ""; syntax: return condition("O")~message
waiting: o = .array~new; address system "netstat -an -p tcp | grep -c TIME_WAIT" with output using (o); return o[1]~strip
::requires "oosockets.cls"
::class P
::method run unguarded
  use arg srv
  signal on syntax
  do forever; c = srv~accept; c~close; end
syntax:
