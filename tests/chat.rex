parse arg port acts
server = .HTTPServer~new(port)
if acts \== "" then server~activities = acts
server~log = .nil
server~webSocket("/chat", .Chat~new)
server~webSocket("/echo", .Echo~new, .array~of("a","b"))
server~on("GET","/chat",.routines~page)
server~run
::routine page
  return "page"
::class Echo
::method received unguarded
  use arg ws, m, b
  if b then ws~sendBinary(m); else ws~send(m)
::class Chat
::method init
  expose here
  here = .set~new
::method opened
  expose here
  use arg ws
  here~put(ws)
::method received
  expose here
  use arg ws, text
  do each over here; each~send(text); end
::method closed
  expose here
  use arg ws
  here~remove(ws)
  say "closed" ws~closeCode ws~closeReason "left" here~items
::requires "httpserver.cls"
