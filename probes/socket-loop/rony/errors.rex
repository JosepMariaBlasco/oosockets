/* errors.rex wants: a handler that divides by zero for the line "bad"; with or without a method errorRaised */
parse arg wants .
loop = .SocketLoop~new; server = .TCPServerSocket~new(0, "127.0.0.1")
if wants == "wants" then handler = .Careful~new; else handler = .Echo~new
loop~add(server, handler, "accepted")
a = .TCPSocket~new("127.0.0.1", server~localPort); b = .TCPSocket~new("127.0.0.1", server~localPort)
a~lineOut("bad"); b~lineOut("good"); a~lineOut("more")
do
  say "run returned" loop~run(1)
catch syntax
  say "run raised" condition("O")~code condition("O")~message
end
a~readTimeout = 1; b~readTimeout = 1
do; say "b got" b~lineIn; catch notready; say "b got nothing"; end
do; say "a got" a~lineIn; catch notready; say "a got nothing"; end
::class Echo
::method accepted
  use arg server, loop
  loop~add(server~accept, self, "lineArrived", "Line")
::method lineArrived
  use arg client, loop
  line = client~lineIn
  if line == "bad" then x = 1 / 0
  client~lineOut("answer to" line)
::class Careful subclass Echo
::method errorRaised
  use arg socket, loop, condition
  say "errorRaised:" condition~message
::requires "oosockets.cls"
