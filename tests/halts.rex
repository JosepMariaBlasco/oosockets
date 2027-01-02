/* HALTs at any moment of send and receive: is the WebSocket as good as before, or
   over? halts.rex [times] [kilobytes] */
parse arg times size .; if times == "" then times = 300; if size == "" then size = 0
server = .HTTPServer~new(0); server~log = .nil; server~webSocket("/echo", .Echo~new); m = server~start("run")
u = "ws"server~url~substr(5)"echo"
ws = .WebSocket~new(u); good = 0; over = 0; stuck = 0; other = .bag~new
call random 1,2,17
do i = 1 to times
  a = .Asker~new; m = a~start("go", ws, "x"~copies(size * 1024))
  call sysSleep random(1, 40) / 1000
  m~halt
  r = m~result; other~put(r)
  c = .Checker~new; k = c~start("check", ws, i)
  do 500 until k~completed; call sysSleep 0.01; end
  if \k~completed then do; stuck += 1; say "stuck at" i; ws~socket~abort; ws = .WebSocket~new(u); iterate; end
  if k~result == "good" then good += 1
  else do; over += 1; if over < 4 then say i k~result; ws~socket~abort; ws = .WebSocket~new(u); end
end
say "good" good "over" over "stuck" stuck
do r over .set~new~union(other); say "  " r other~allAt(r)~items; end
server~close; exit
::class Echo
::method received unguarded
  use arg ws, text
  ws~send(text)
::class Asker
::method go unguarded
  use arg ws, text
  do
    do forever; ws~send(text); x = ws~receive; if x == .nil then return "closed"; end
  catch halt
    return "HALT"
  catch c = any
    return c~condition c~code c~message
  end
::class Checker
::method check unguarded
  use arg ws, i
  do
    ws~send("mark" i)
    do 1000
      x = ws~receive(4)
      if x == .nil then return "closed" ws~closeCode
      if x == "mark" i then return "good"
    end
  catch c = any
    return c~condition c~description
  end
::requires "httpserver.cls"
::requires "websocket.cls"
