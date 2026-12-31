/* how late a timer is: 40 of 50 ms, one after the other */
say "sysSleep:        " run("sleep"); say "loop, no socket: " run("none"); say "loop, one socket:" run("one")
exit
run: use arg how; .T~late=.array~new
 if how=="sleep" then do 40; t0=.dateTime~new; call sysSleep .05; .T~late~append(((.dateTime~new-t0)~totalSeconds-.05)*1000); end
 else do; lp=.SocketLoop~new; if how=="one" then lp~useWaker=.true; .T~new(lp)~next; r=lp~run; end
 a=0; x=0; do v over .T~late; a+=v; x=max(x,v); end; return "late by" format(a/40,,1) "ms on average," format(x,,1) "at most"
::class T
::attribute late class
::method init; expose lp n; use arg lp; n=0
::method next; expose lp n t0; n+=1; if n>40 then return; t0=.dateTime~new; lp~after(.05,self,"due")
::method due; expose t0; .T~late~append(((.dateTime~new-t0)~totalSeconds-.05)*1000); self~next
::requires "oosockets.cls"
