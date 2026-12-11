/* client.rex port ca.pem: a TLSSocket that trusts the probe's CA;
   says the protocol. The library prints what it saw (probe: lines). */
parse arg port ca
opts = .TLSOptions~new~trust(ca)
do
  s = .TLSSocket~new("127.0.0.1", port, opts, 10)
catch co = syntax
  say "  client: failed:" co~additional[1]
  exit
end
say "  client:" s~protocol
s~close
::requires "oosockets.cls"
