/* own.rex rounds: HALTs while a program uses classes of ooRexx's own that are written in Rexx. What does its CATCH HALT get? No sockets. */
parse arg rounds; if rounds == "" then rounds = 200
call random 1, 2, 2612
do what over .array~of("DateTime", "TimeSpan", "File", "Set", "CircularQueue", "Properties", "a loop without them")
  halt = 0; four = 0; lost = 0; other = ""
  do rounds
    w = .W~new; w~stop = .false; m = w~start("run", what); call SysSleep random(2, 20) / 1000; m~halt
    do 200 while \m~completed; call SysSleep 0.005; end
    if \m~completed then do; lost += 1; w~stop = .true; m~result; iterate; end
    select
      when m~result == "HALT" then halt += 1
      when m~result~startsWith("4.1") then four += 1
      otherwise other ||= "["m~result"]"
    end
  end
  say what~left(20) rounds "HALTs:" halt~right(4) "in CATCH HALT," four~right(4) "Error 4.1," lost "lost" other~left(200)
end
::class W
::attribute stop unguarded
::method run unguarded
  expose stop
  use arg what
  a = .DateTime~new; b = a - a; n = 0
  do
    do until stop
      select case what
        when "DateTime" then x = .DateTime~new
        when "TimeSpan" then x = (a - b)~string
        when "File" then x = .File~new("/tmp/x")~name
        when "Set" then x = .set~of(1, 2, 3)~union(.set~of(3, 4))
        when "CircularQueue" then do; x = .CircularQueue~new(5); x~queue(1); x~queue(2); y = x~makeString; end
        when "Properties" then do; x = .Properties~new; x~setProperty("a", "b"); y = x~getProperty("a"); end
        otherwise n += 1; x = n~d2x
      end
    end
  catch halt; return "HALT"
  catch c = syntax; return c~code c~message
  end
  return "stopped"
