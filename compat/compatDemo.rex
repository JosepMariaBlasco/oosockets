/* compatDemo.rex: tries out socket.cls and streamsocket.cls on ooSockets.

   Put this program in the same directory as the draft socket.cls and
   streamsocket.cls: ::requires then finds them before the installed ones.
   Needs only what ooSockets offers today (none of the proposals).

   Windows:          rexx compatDemo.rex
   Linux, macOS:     rexx compatDemo.rex                                     */

say "the draft socket.cls is loaded:" .Socket~new~hasMethod("ooSocket")

/* a server: bind, listen, and an activity that echoes what clients send */
server = .Socket~new
call check server~setOption("SO_REUSEADDR", 1) = 0, "setOption"
call check server~bind(.InetAddress~new("127.0.0.1", 0)) = 0, "bind"   -- port 0: the system chooses
call check server~listen(5) = 0, "listen"
port = server~getSockName~port
say "server listening on 127.0.0.1, port" port
.EchoServer~new~start("serve", server, 2)       -- answers 2 clients, then stops

/* client 1: the Socket class */
client = .Socket~new
call check client~connect(.InetAddress~new("localhost", port)) = 0, "connect"
call check client~send("hello") = 5, "send"
say "Socket client got:" client~recv(100)
call check client~close = 0, "close"

/* client 2: the StreamSocket class, line by line */
stream = .StreamSocket~new("127.0.0.1", port)
call check stream~lineOut("hello, line") = 0, "lineOut"
say "StreamSocket client got:" stream~lineIn
say "its description:" stream~description
stream~close

/* options are kept until the socket is used, and can be read back */
s = .Socket~new
call check s~setOption("SO_KEEPALIVE", 1) = 0, "setOption"
say "SO_KEEPALIVE:" s~getOption("SO_KEEPALIVE"),
    " SO_LINGER:" s~getOption("SO_LINGER"),
    " SO_TYPE:" s~getOption("SO_TYPE")
s~close

/* hosts */
h = .Socket~getHostByName("localhost")
say "localhost is" h~address "("h~name")"
say "this machine:" .Socket~getHostName .Socket~getHostId

say "all checks passed"
exit 0

/* stops the program when a check fails */
check:
  use arg ok, what
  if \ok then do
    say what "failed"
    exit 1
  end
  return

::requires "streamsocket.cls"                  -- which requires socket.cls

/* echoes, for count clients, what each sends (one read), then closes */
::class EchoServer
::method serve
  use arg server, count
  do count
    client = server~accept
    data = client~recv(1000)
    client~send(data)
    client~close
  end
  server~close
