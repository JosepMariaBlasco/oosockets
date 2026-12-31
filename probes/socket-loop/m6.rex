/* TLS: 50 clients and a stranger who connects and says nothing; echo, many lines at once */
o=.TLSOptions~new; t="loop-test.pem"; if sysFileExists(t) then call sysFileDelete t
.Certificate~selfSigned(t)
o~certificate(t); srv=.TLSServerSocket~new(0,o)
lp=.SocketLoop~new; lp~useWaker=.true; h=.Chat~new; lp~add(srv,h,"accepted"); m=lp~start("run")
c=.TLSOptions~new; c~trust(t)
a=.TLSSocket~new("localhost",srv~localPort,c); a~readTimeout=5
a~lineOut("x"); r=a~lineIn
quiet=.TCPSocket~new("127.0.0.1",srv~localPort); call sysSleep .2
call time "R"; do; a~lineOut("hi"); r=a~lineIn; say "with a stranger in the handshake: the other client waits" format(time("E")*1000,,1) "ms"; catch notready; say "with a stranger in the handshake: nothing in" format(time("E"),,1) "s"; end
quiet~abort; call sysSleep .1
l=.array~new; call time "R"; do 50; l~append(.TLSSocket~new("localhost",srv~localPort,c)); end; say "50 TLS clients in" format(time("E"),,2) "s"
d=""; do i=1 to 200; d||="line" i||"0d0a"x; end; bad=0
do x over l; x~readTimeout=5; x~charOut(d); end; do x over l; do i=1 to 200; if x~lineIn\=="LINE" i then bad+=1; end; end
say "10000 lines sent 200 at a time: wrong or missing" bad
lp~stop; r=m~result; do x over l; x~abort; end; a~abort; srv~close; call sysFileDelete t
::class Chat
::method accepted; use arg s, l; do; c=s~accept; l~add(c, self, "lineArrived", "Line"); catch syntax; say "accept:" condition("O")~message; end
::method lineArrived; use arg c, l; c~lineOut(c~lineIn~upper)
::requires "oosockets.cls"
