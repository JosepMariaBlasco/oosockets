/* Ten connects in one process, each with a lookup delay of its own. */
srv = .TCPServerSocket~new(0, "127.0.0.1")
line = ""
do i = 1 to 10
  call value "OOSOCKETS_TEST_LOOKUP_DELAY", i, "ENVIRONMENT"
  call time "R"; c = .TCPSocket~new("localhost", srv~localPort, 30); t = time("E")
  line = line format(t,,3)
  c~close
end
say line
srv~close
::requires "oosockets.cls"
