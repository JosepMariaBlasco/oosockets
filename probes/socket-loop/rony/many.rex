/* more connections than the system allows, with errorRaised: how often is it called in 3 s? */
loop = .SocketLoop~new; server = .TCPServerSocket~new(0, "127.0.0.1"); h = .Many~new
.file~writeChars("port.txt", server~localPort); loop~add(server, h, "accepted"); r = loop~run(4)
say "run returned" r"; errorRaised was called" h~count "times; the last:" h~last
::class Many
::method init; expose count last; count = 0; last = "-"
::attribute count get
::attribute last get
::method accepted; use arg server, loop; loop~add(server~accept, self, "lineArrived", "Line")
::method lineArrived; use arg client, loop; client~lineOut(client~lineIn)
::method errorRaised; expose count last; use arg socket, loop, condition; count += 1; last = condition~message
::requires "oosockets.cls"
