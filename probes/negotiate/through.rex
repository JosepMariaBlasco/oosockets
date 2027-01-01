/* through.rex ticket|none <the proxy's certificate>: see run.sh. Each line, a connection
   through one of its proxies: what was expected, and what came. */
parse arg has cert
net = oo:Network
srv = oo:TCPServerSocket~new(0, "127.0.0.1")
.Echo~new~start("run", srv)
bad = 0
o = oo:TLSOptions~new; o~trust(cert)
u = "proxy.example.test"
call try "Kerberos, the ticket",              "http://"u":18891", (has == "ticket")
call try "Kerberos, the ticket, https",       "https://"u":18896", (has == "ticket")
net~proxyLogon = "NONE"
call try "Kerberos, the ticket, NONE",        "http://"u":18891", .false
net~proxyLogon = "ALL"
call try "NTLM, the user logged on",          "http://"u":18892", .false
net~proxyLogon = "KERBEROS"
call try "Kerberos, password",                "http://ana:secret-test@"u":18891", .true
call try "Kerberos, password, https",         "https://ana:secret-test@"u":18896", .true
call try "Kerberos, ana@example.test",        "http://ana%40example.test:secret-test@"u":18891", .true
call try "Kerberos, EXAMPLE.TEST\ana",        "http://EXAMPLE.TEST%5Cana:secret-test@"u":18891", .true
call try "Kerberos, wrong password",          "http://ana:wrong@"u":18891", .false
call try "Kerberos, wrong password, preauth", "http://eva:wrong@"u":18891", .false
call try "Kerberos, no such user",            "http://nobody:wrong@"u":18891", .false
call try "Kerberos, a proxy it does not know", "http://ana:secret-test@other.example.test:18891", .false
call try "Kerberos, an address",              "http://ana:secret-test@127.0.0.1:18891", .false
call try "NTLM",                              "http://ana:secret-test@"u":18892", .true
call try "NTLM, https",                       "https://ana:secret-test@"u":18897", .true
call try "NTLM, with a domain",               "http://PROXYBOX%5Cana:secret-test@"u":18892", .true
call try "NTLM, wrong password",              "http://ana:wrong@"u":18892", .false
call try "NTLM as Negotiate",                 "http://PROXYBOX%5Cana:secret-test@"u":18893", .true
call try "Negotiate and Basic: Kerberos",     "http://ana:secret-test@"u":18894", .true
call try "Negotiate and Basic: Basic",        "http://ana:secret-test@127.0.0.1:18894", .true
call try "Negotiate and Basic: wrong",        "http://ana:wrong@"u":18894", .false
refused = "Kerberos did not accept the user and the password: "       -- the end: no Basic
call try "Negotiate and Basic: locked",       "http://lena:secret-test@"u":18894", .false, refused
call try "Negotiate and Basic: expired",      "http://olga:secret-test@"u":18894", .false, refused
call try "Negotiate and Basic: password expired", "http://paul:secret-test@"u":18894", .false, refused
call try "Negotiate and Basic: no such user", "http://nobody:wrong@"u":18894", .false, -
         "the proxy did not accept the user and the password: 407 Proxy Authentication Required; Kerberos: "
srv~close
if bad > 0 then say bad "not as expected"
exit bad

try:
  use arg title, proxy, expected, says = ""
  call time "R"
  got = .true; text = ""
  do
    s = oo:TCPSocket~viaProxy(proxy, "127.0.0.1", srv~localPort, 40, if(proxy~startsWith("https"), o, .nil))
    s~lineOut("hello"); got = s~lineIn == "hello"
    s~close
  catch c = syntax, user Sockets.Error
    got = .false; text = c~additional[1]
  end
  good = got == expected & text~left(says~length) == says
  say if(good, "ok ", "BAD") title":" if(got, "connected", text) format(time("E"),,2)"s"
  if \good then bad += 1
  return

if: procedure
  use arg c, a, b
  if c then return a
  return b

::requires "oosockets.cls" namespace oo
::class Echo
::method run unguarded
  use arg srv
  loop
    c = srv~accept
    do
      c~lineOut(c~lineIn)
    catch notready
    end
    c~close
  catch syntax, user Sockets.Error
  end
