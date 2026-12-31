/* Rony's handler as written, a client that leaves: with the end not handled, and handled */
do raw over .array~of(.true,.false)
.SocketLoop~raw=raw
lp=.SocketLoop~new; srv=.TCPServerSocket~new(0,"127.0.0.1"); h=.Chat~new; lp~add(srv,h,"accepted"); m=lp~start("run")
c=.TCPSocket~new("127.0.0.1",srv~localPort); c~lineOut("a"); r=c~lineIn; c~close
call sysSleep 0.1; b=h~n; t=lp~turns; call sysSleep 1; say "raw" raw": after the client left, in 1 s:" h~n-b "messages," lp~turns-t "turns"
lp~stop; r=m~result; srv~close
end
/* slow client */
do way over .array~of("charOut","send")
.SocketLoop~raw=.false
lp=.SocketLoop~new; srv=.TCPServerSocket~new(0,"127.0.0.1"); h=.Big~new(way); lp~add(srv,h,"accepted"); m=lp~start("run")
slow=.TCPSocket~new("127.0.0.1",srv~localPort); quick=.TCPSocket~new("127.0.0.1",srv~localPort)
quick~lineOut("hi"); r=quick~lineIn; quick~readTimeout=3
slow~lineOut("big"); call sysSleep 0.3
call time "R"; do; quick~lineOut("hi"); r=quick~lineIn; say way": the other client waits" format(time("E")*1000,,1) "ms"
catch notready; say way": the other client got nothing in" format(time("E"),,1) "s"; end
got=0; call time "R"; slow~readTimeout=5; do while got<20000000; got+=slow~charIn(,min(1000000,20000000-got))~length; end; say "   slow got" got "in" time("E")
lp~stop; r=m~result; slow~close; quick~close; srv~close
end
/* handler raises */
lp=.SocketLoop~new; srv=.TCPServerSocket~new(0,"127.0.0.1"); lp~add(srv,.Bad~new,"accepted")
c=.TCPSocket~new("127.0.0.1",srv~localPort)
do; lp~run(2); catch syntax; e=condition("O"); say "run raised" e~code e~message; end
say "run again" lp~run(0.2)
/* timers */
lp=.SocketLoop~new; t=.T~new; do i=1 to 5; lp~after(i/20,t,"tick"); end; call time "R"; say "timers only: run returns" lp~run "after" time("E") "turns" lp~turns "late by ms" t~late
exit
::class T
::method init; expose t0 l n; t0=.dateTime~new; l=""; n=0
::method tick; expose t0 l n; n+=1; l=l format(((.dateTime~new-t0)~totalSeconds-n/20)*1000,,1)
::method late; expose l; return l
::class Bad
::method accepted; use arg s,l; c=s~accept; x=1/0
::class Chat
::method init; expose n; n=0
::attribute n unguarded
::method accepted; use arg s, l; l~add(s~accept, self, "lineArrived", "Line")
::method lineArrived; expose n; use arg c, l; n+=1; c~lineOut(c~lineIn~upper)
::class Big
::method init; expose way; use arg way
::method accepted; use arg s, l; l~add(s~accept, self, "lineArrived", "Line")
::method lineArrived; expose way; use arg c, l; x=c~lineIn
 if x=="big" then do; d="x"~copies(20000000); if way=="send" then l~send(c,d); else c~charOut(d); end; else c~lineOut(x)
::requires "oosockets.cls"
