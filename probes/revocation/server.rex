/* server.rex port file [count]: a TLSServerSocket with the certificate in
   file; serves count clients (default 1), a line each, then ends. */
parse arg port file count
if count == "" then count = 1
opts = .TLSOptions~new~certificate(file)
srv = .TLSServerSocket~new(port, opts, "127.0.0.1")
srv~acceptTimeout = 60
do count
  c = srv~accept
  if c == .nil then do
    say "  server: no client"
    leave
  end
  do
    c~lineOut("hello")
    call SysSleep 1
  catch notready
    say "  server:" c~description
  end
  c~close
end
srv~close
::requires "oosockets.cls"
