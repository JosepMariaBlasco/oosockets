/* N idle clients + 1 active: round trips; idle CPU */
parse arg n waker trips .
lp=.SocketLoop~new; lp~useWaker=(waker=="w")
srv=.TCPServerSocket~new(0,"127.0.0.1")
lp~add(srv,.Chat~new,"accepted"); m=lp~start("run")
c=.array~new
do n; c~append(.TCPSocket~new("127.0.0.1",srv~localPort)); end
a=.TCPSocket~new("127.0.0.1",srv~localPort); a~lineOut("x"); call lineIn2 a
c0=cpu(); call time "R"; do trips; a~lineOut("hello"); r=a~lineIn; end; e=time("E")
c1=cpu(); call sysSleep 3; c2=cpu()
say right(n,5) "clients: round trip" format(e/trips*1000,,2) "ms; idle CPU" format((c2-c1)/3,,1)"%"
/* wake: stop from another activity */
call time "R"; lp~stop; z=m~result; say "      stop seen after" format(time("E")*1000,,1) "ms"
do x over c; x~abort; end; a~abort; srv~close
exit
lineIn2: return arg(1)~lineIn
cpu: if \sysFileExists("/proc/self/stat") then return 0; s=.stream~new("/proc/self/stat"); l=s~lineIn; s~close; parse var l ") " . . . . . . . . . . . u k .; return u+k
::class Chat
::method accepted; use arg s, l; l~add(s~accept, self, "lineArrived", "Line")
::method lineArrived; use arg c, l; c~lineOut(c~lineIn~upper)
::requires "oosockets.cls"
