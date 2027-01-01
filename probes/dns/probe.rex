/* Network~lookup against the real DNS, with the system's name servers:
   what each type gives on this machine. Fails (exit 1) when a lookup that
   must answer does not. Run by the workflow "DNS probe".                 */
  must = 0
  call ask "example.com", "A", .true
  call ask "example.com", "AAAA", .true
  call ask "gmail.com", "MX", .true
  call ask "example.com", "NS", .true
  call ask "www.github.com", "CNAME", .false
  call ask "_imaps._tcp.gmail.com", "SRV", .true
  call ask "google.com", "TXT", .true         -- large: perhaps over TCP
  call ask "8.8.8.8", "PTR", .true
  call ask "2001:4860:4860::8888", "PTR", .true
  call ask "example.com", "SRV", .false        -- none
  call ask "no-such-name.example.invalid", "A", .false
  say
  if must > 0 then say must "lookup(s) that must answer did not"
  exit must > 0

ask: procedure expose must
  use arg name, type, needed
  call time "R"
  do
    r = .Network~lookup(name, type, 20)
    say name type":" r~items "record(s) in" format(time("E"),,2) "s"
    do x over r
      say "   " x~name x~ttl x~type x~data~left(100)
    end
    if needed, r~items == 0 then must += 1
  catch c = syntax, user Sockets.Error
    say name type":" c~additional[1] "("c~additional[2]") in" format(time("E"),,2) "s"
    if needed then must += 1
  end
  return

::requires "oosockets.cls"
