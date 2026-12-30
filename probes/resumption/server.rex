/* A server that resumes sessions, for openssl's own client (server.sh):
   rexx server.rex PORT. It answers each line; "clear" calls clearSessions,
   "stop" ends it. */
parse arg port
parse source . . me
c = filespec("location", me) || "../../tests/certs/"
o = .TLSOptions~new~~certificate(c"server.pem", "test", "localhost")~~certificate(c"sni.pem", "test", "other.example")
o~resumption = .true
s = .TLSServerSocket~new(port, o, "127.0.0.1")
s~acceptTimeout = 60
do forever
  t = s~accept
  if t == .nil then leave
  t~readTimeout = 5
  line = t~lineIn
  if line == "clear" then .TLSOptions~clearSessions
  t~lineOut("server: resumed" t~resumed "name" t~serverName)
  t~close
  if line == "stop" then leave
end
s~close
::requires "oosockets.cls"
