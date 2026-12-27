/* because.rex rounds: a HALT with a description, m~halt("because n"), while a slow UNINIT runs: does the program get it, and the text? */
parse arg rounds; if rounds == "" then rounds = 100
got = 0; text = 0; lost = 0; own = 0
do i = 1 to rounds
  .Slow~inside = .false; w = .W~new; m = w~start("run"); call SysSleep 0.03
  do 200 while \.Slow~inside; call SysSleep 0.005; end
  if .Slow~inside then own += 1
  m~halt("because" i || copies("!", i // 50)); do 300 while \m~completed; call SysSleep 0.005; end
  if \m~completed then do; lost += 1; w~stop = .true; m~result; iterate; end
  got += 1; if m~result == "because" i || copies("!", i // 50) then text += 1; else if got - text < 4 then say "   text:" m~result
end
say rounds "HALTs," own "of them during an UNINIT:" got "came to CATCH HALT," text "with their text;" lost "lost"
::class W
::attribute stop unguarded
::method init; expose stop; stop = .false
::method run unguarded
  expose stop
  do
    do until stop
      do 400; x = .Slow~new(.false); end; x = .Slow~new(.true); drop x; y = .array~new; do 3000; y~append(.array~new(20)); end
    end
  catch c = halt; return c~description
  end
  return "stopped"
::class Slow
::attribute inside class unguarded
::method init class; self~inside = .false
::method init; expose slow; use arg slow
::method uninit
  expose slow
  if slow then do; .Slow~inside = .true; do 40; call SysSleep 0.002; a = .array~new(100); end; .Slow~inside = .false; end
