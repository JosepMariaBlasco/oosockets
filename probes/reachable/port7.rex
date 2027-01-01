/* Network~isReachable's last way, port 7 (OOSOCKETS_TEST_ECHO=2, a test
   build): port7.rex <timeout> <address>...: what it says and how long it took. */
parse arg timeout hosts
call value "OOSOCKETS_TEST_ECHO", 2, "ENVIRONMENT"
do host over hosts~makeArray(" ")
  call time "R"
  do
    r = .Network~isReachable(host, timeout)
    if r then r = ".true"; else r = ".false"
  catch c = syntax, user Sockets.Error
    r = c~code c~additional[1] "/" c~additional[6]
  end
  say "   " host~left(14) format(time("E"),,2)"s" r
end
::requires "oosockets.cls"
