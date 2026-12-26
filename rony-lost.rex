/* lost.rex rounds whats: one HALT; if the activity has not ended after 1.5 seconds the HALT was lost: does a second one get through? */
parse arg rounds whats
call random 1, 2, 2612
do what over whats~makeArray(" ")
  caught = 0; error4 = 0; lost = 0; second = 0; starts = 0
  srv = .TCPServerSocket~new(0, "127.0.0.1"); a = .W~new~start("serve", srv, what)
  do i = 1 to rounds
    w = .W~new; m = w~start("run", srv~localPort, what)
    do while \w~begun; call SysSleep 0.001; end            -- it has really started
    call SysSleep random(0, 15) / 1000
    m~halt
    do 150 while \m~completed; call SysSleep 0.01; end
    if \m~completed then do
      lost += 1; m~halt; do 150 while \m~completed; call SysSleep 0.01; end
      if m~completed then second += 1; else do; say "   round" i "still running after a second HALT"; leave; end
    end
    else if m~result == "HALT" then caught += 1; else do; error4 += 1; if error4 < 3 then say "  " m~result; end
  end
  say left(what, 8) rounds "HALTs:" caught "in CATCH HALT," error4 "other," lost "lost, of these" second "ended by a second one"
  srv~close
end
exit 0
::requires "oosockets.cls"
::class W
::attribute begun get unguarded
::method init
  expose begun
  begun = .false
::method serve unguarded
  use arg srv, what
  do while self~one(srv, what); end
::method one unguarded                                     -- .false: the server is closed
  use arg srv, what
  signal on syntax
  c = srv~accept
  if what == "lineIn" then self~start("feed", c); else c~close
  return .true
syntax:
  return srv~localPort \== 0 & \srv~string~contains("closed")
::method feed unguarded
  use arg c
  signal on syntax; signal on notready
  do forever; c~charOut("line" || "0a"x || "abc" || "0a"x); end
notready:
syntax:
  c~close
::method run unguarded
  expose begun
  use arg port, what
  do
    begun = .true
    select case what
      when "lineIn" then do; s = .TCPSocket~new("127.0.0.1", port); do forever; x = s~lineIn; end; end
      when "abort" then do forever; s = .TCPSocket~new("127.0.0.1", port, 5); s~abort; end
      when "close" then do forever; s = .TCPSocket~new("127.0.0.1", port, 5); s~close; end
      when "new" then do forever; s = .TCPServerSocket~new(0, "127.0.0.1"); s~close; end
      when "uninit" then do forever; x = .Kept~new(1); y = x~twice; end
      when "uninit0" then do forever; x = .Kept0~new(1); y = x~twice; end
      when "file" then do forever; f = .File~new("/tmp"); y = f~exists; end      -- ooRexx's own native methods
      when "function" then do forever; y = SysFileExists("/tmp"); end
      when "error" then do forever; self~caughtOne; end                          -- a SYNTAX condition, trapped
      when "connect" then do forever; s = .TCPSocket~new("127.0.0.1", port, 5); end
      when "closed" then do; s = .TCPSocket~new("127.0.0.1", port, 5); do forever; s~close; end; end
      when "native" then do; s = .TCPSocket~new("127.0.0.1", port, 5); do forever; x = s~localPort; end; end
      when "nClose" then do; s = .Bare~new("127.0.0.1", port, 5); s~close; do forever; s~onlyClose; end; end
      when "nDrain" then do; s = .Bare~new("127.0.0.1", port, 5); s~close; do forever; s~onlyDrain; end; end
      when "nFree" then do; s = .Bare~new("127.0.0.1", port, 5); do forever; x = s~onlyPort; end; end
      when "none" then do forever; x = .Plain~new(1); y = x~twice; end
    end
  catch halt; return "HALT"
  catch c = syntax; return c~code c~message~left(100)
  end
::method caughtOne
  signal on syntax
  x = 1 / 0
syntax:
  return
::class Plain
::method init
  expose v
  use arg v
::method twice
  expose v
  return v * 2
::class Kept subclass Plain                                -- as a socket: an UNINIT with some clauses
::method uninit
  a = 1; b = 2; c = a + b
  if c == 4 then say "never"
  d = c~string; e = d~length
::class Kept0 subclass Plain                               -- an UNINIT without a clause
::method uninit
::class Bare subclass TCPSocket
::method onlyClose unguarded
  self~nClose
::method onlyDrain unguarded
  self~drainInput
::method onlyPort unguarded
  return self~nName("LOCAL")
