parse arg what port
d=value('CERTS',,'ENVIRONMENT')
do
 if what="client" then do
  s=.TLSSocket~new("localhost",port,.TLSOptions~new~trust(d"clientca.pem"),8); say "connected?"
 end
 else do
  o=.TLSOptions~new~certificate(d"server.pem")~trust(d"clientca.pem"); o~clientCertificate="require"
  srv=.TLSServerSocket~new(port,o,"127.0.0.1"); srv~acceptTimeout=8; c=srv~accept; c~readTimeout=8; say "read" c~lineIn
 end
catch e=syntax
 say what e~code e~additional~toString(,"|")
catch notready
 say what "notready" c~failure~toString(,"|")
end
::requires "oosockets.cls"
