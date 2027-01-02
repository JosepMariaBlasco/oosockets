server = .HTTPServer~new(9311); server~log = .nil; server~maxBody = 67108864
server~webSocket("/echo", .Echo~new); server~run
::class Echo
::method received unguarded
  use arg ws, m, b
  if b then ws~sendBinary(m); else ws~send(m)
::requires "httpserver.cls"
