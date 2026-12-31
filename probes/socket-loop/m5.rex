/* every client sends at once: lines served in a second. how: loop | plain | act */
parse arg how n .
srv=.TCPServerSocket~new(0,"127.0.0.1")
if how=="act" then .S~new~start("go",srv)
else do; .SocketLoop~plain=(how=="plain"); lp=.SocketLoop~new; lp~useWaker=.true; lp~add(srv,.Chat~new,"accepted"); m=lp~start("run"); end
c=.array~new; do n; c~append(.TCPSocket~new("127.0.0.1",srv~localPort)); end
do x over c; x~lineOut("a"); end; do x over c; r=x~lineIn; end
call time "R"; k=0; do while time("E")<3; do x over c; x~lineOut("hello"); end; do x over c; r=x~lineIn; k+=1; end; end
say how n "clients, all busy:" trunc(k/time("E")) "lines/s"
if how\=="act" then do; lp~stop; r=m~result; end; do x over c; x~abort; end; srv~close
::class Chat
::method accepted; use arg s, l; l~add(s~accept, self, "lineArrived", "Line")
::method lineArrived; use arg c, l; c~lineOut(c~lineIn~upper)
::class S
::method go unguarded; use arg srv; signal on syntax; do forever; s=srv~accept; .S~new~start("one",s); end
syntax: return
::method one unguarded; use arg s; do while s~lines>0; s~lineOut(s~lineIn~upper); end; s~close
::requires "oosockets.cls"
