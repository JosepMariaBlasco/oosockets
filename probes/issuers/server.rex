/* server.rex port mode certs trusted...: a TLSServerSocket that asks its
   client for a certificate (mode), trusting the files named; serves one
   connection and says whom it was with. */
parse arg port mode certs trusted
opts = .TLSOptions~new~~certificate(certs"/server.pem", "test")
do f over trusted~makeArray(" ")
  opts~trust(certs"/"f)
end
opts~clientCertificate = mode
srv = .TLSServerSocket~new(port, opts, "127.0.0.1")
srv~acceptTimeout = 20
c = srv~accept
if c == .nil then do
  say "  server: no client"
  exit
end
c~readTimeout = 10
who = "?"
do
  who = c~peerCertificate
catch notready
  say "  server:" c~description
end
if who \== "?" then do
  if who == .nil then say "  server:" c~protocol", the client presented no certificate"
  else say "  server:" c~protocol", client" who~subject
  c~lineOut("hello")
end
c~close
srv~close
::requires "oosockets.cls"
