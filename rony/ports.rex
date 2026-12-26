/* ports.rex: how many times can a proxy be connected to and left before the ports are used up, and how many wait (TIME_WAIT)? */
srv = .TCPServerSocket~new(0, "127.0.0.1"); .P~new~start("run", srv); call time "R"
address system "sysctl net.inet.ip.portrange.first net.inet.ip.portrange.last net.inet.tcp.msl"
say "waiting before:" waiting()
do i = 1 to 40000
  s = .TCPSocket~new("127.0.0.1", srv~localPort, 5); s~close
catch c = syntax; say "connection" i "after" format(time("E"), , 1) "s:" c~message; leave
end
say "waiting then:" waiting(); call SysSleep 35; say "waiting 35 s later:" waiting()
do; s = .TCPSocket~new("127.0.0.1", srv~localPort, 5); s~close; say "and now it connects again"; catch c = syntax; say c~message; end
srv~close; exit 0
waiting: o = .array~new; address system "netstat -an -p tcp | grep -c TIME_WAIT" with output using (o); return o[1]~strip
::requires "oosockets.cls"
::class P
::method run unguarded
  use arg srv
  signal on syntax
  do forever; c = srv~accept; c~close; end
syntax:
