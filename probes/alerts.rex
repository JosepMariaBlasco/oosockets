-- each end refuses the other's certificate, over TLS 1.2 and 1.3, TLS and DTLS
d="/home/claude/oosockets/tests/certs/"
do v over "1.2","1.3"
 call tls v, "server needs a certificate, none given", .TLSOptions~new~trust(d"ca.pem"), "require"
 call tls v, "server does not trust the client's", .TLSOptions~new~trust(d"ca.pem")~certificate(d"otherclient.pem"), "require"
 call tls v, "client does not trust the server's", .TLSOptions~new~trust(d"clientca.pem"), "none"



end
exit
opts: procedure expose d
 use arg v, ask
 o=.TLSOptions~new~certificate(d"server.pem")
 if ask\=="none" then o~trust(d"clientca.pem")
 o~clientCertificate=ask; o~maxVersion=v
 return o
tls: procedure expose d
 use arg v, what, c, ask
 srv=.TLSServerSocket~new(0,opts(v,ask),"127.0.0.1")
 m=.S~new~start("tls",srv)
 say "TLS" v what
 do
  s=.TLSSocket~new("localhost",srv~localPort,c); s~readTimeout=8
  s~lineOut("hi"); call syssleep 0.2; x=s~lineIn; say "   client read" x
 catch e=syntax
  say "   client" e~code":" e~additional~toString(,"|")
 catch notready
  say "   client NOTREADY" s~description "=>" s~failure~toString(,"|")
 end
 say "   server" m~result; srv~close
 return
dtls: procedure expose d
 use arg v, what, c, ask
 srv=.DTLSServerSocket~new(0,opts(v,ask),"127.0.0.1")
 m=.S~new~start("dtls",srv)
 say "DTLS" v what
 do
  s=.DTLSSocket~new("localhost",srv~localPort,c,8); s~receiveTimeout=8
  s~send("hi"); x=s~receive; say "   client got" x
 catch e=syntax
  say "   client" e~code":" e~additional~toString(,"|")
 end
 say "   server" m~result; srv~close
 return
::requires "oosockets.cls"
::class S
::method tls
 use arg srv
 srv~acceptTimeout=8
 do
  c=srv~accept; c~readTimeout=8; x=c~lineIn; r="read" x; c~lineOut("ok"); c~close
 catch e=syntax
  r=e~code":" e~additional~toString(,"|")
 catch notready
  r="NOTREADY" c~description "=>" c~failure~toString(,"|"); c~close
 end
 return r
::method dtls
 use arg srv
 srv~acceptTimeout=8
 do
  c=srv~accept; if c==.nil then return "no client"
  c~receiveTimeout=8; x=c~receive; r="got" x; c~send("ok")
 catch e=syntax
  r=e~code":" e~additional~toString(,"|")
 end
 return r
