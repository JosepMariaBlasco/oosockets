/* server.rex port file: a TLSServerSocket with the certificate in file;
   serves one client (a line), then ends. */
parse arg port file
opts = .TLSOptions~new~certificate(file)
srv = .TLSServerSocket~new(port, opts, "127.0.0.1")
srv~acceptTimeout = 30
c = srv~accept
if c == .nil then do
  say "  server: no client"
  exit
end
do
  c~lineOut("hello")
  call SysSleep 1
catch notready
  say "  server:" c~description
end
c~close
srv~close
::requires "oosockets.cls"
