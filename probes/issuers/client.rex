/* client.rex port certs [file]: a TLSSocket with the certificate in file
   (none: no certificate); says the protocol and the authorities named. */
parse arg port certs file
opts = .TLSOptions~new~~trust(certs"/ca.pem")
if file \== "" then opts~certificate(certs"/"file, "test")
do
  s = .TLSSocket~new("localhost", port, opts, 10)
catch co = syntax, user Sockets.Error
  say "  client: failed:" co~additional[1]
  exit
end
s~readTimeout = 5
line = ""
do
  line = s~lineIn
catch notready
  line = "(" || s~description || ")"
end
say "  client:" s~protocol", read" line", acceptedIssuers" s~acceptedIssuers~items":" s~acceptedIssuers~makeString("L", " ; ")
s~close
::requires "oosockets.cls"
