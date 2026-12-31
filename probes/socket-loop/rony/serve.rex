/* serve.rex how: a server that answers each line with 3 MB; how the answer is sent */
parse arg how tls .
if tls == "tls" then server = .TLSServerSocket~new(0, .TLSOptions~new~~certificate("server.pem"))
else server = .TCPServerSocket~new(0)
loop = .SocketLoop~new; loop~useWaker = .true
.file~writeChars("port.txt", server~localPort)
loop~add(server, .Big~new(how), "accepted")
signal on syntax
r = loop~run(12)
say "run returned" r
exit
syntax:
  say "THE SERVER ENDED:" condition("O")~code condition("O")~message
::class Big
::method init
  expose how
  use arg how
::method accepted
  use arg server, loop
  loop~add(server~accept, self, "lineArrived", "Line")
::method lineArrived
  expose how
  use arg client, loop
  line = client~lineIn
  answer = copies("x", 3000000)"0d0a"x
  select case how
    when "charOut" then client~charOut(answer)
    when "send" then loop~send(client, answer)
    when "sendClose" then do; loop~send(client, answer); loop~close(client); end
  end
::requires "oosockets.cls"
