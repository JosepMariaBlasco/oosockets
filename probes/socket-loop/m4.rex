do w over .array~of(.false,.true)
lp=.SocketLoop~new; lp~useWaker=w; srv=.TCPServerSocket~new(0,"127.0.0.1"); h=.H~new; lp~add(srv,h,"tick"); m=lp~start("run"); call sysSleep .2
s=0; x=0; l=""
do i=1 to 40; call sysSleep 0.03+random(0,99)/1000; h~t=.nil; t0=.dateTime~new; lp~after(0,h,"tick"); do while h~t==.nil; call sysSleep 0.002; end; d=(h~t-t0)~totalSeconds*1000; s+=d; x=max(x,d); end
say "waker" w": woken after" format(s/40,,2) "ms on average," format(x,,2) "at most"
lp~stop; r=m~result; srv~close
end
::class H
::attribute t unguarded
::method tick; expose t; t=.dateTime~new
::requires "oosockets.cls"
