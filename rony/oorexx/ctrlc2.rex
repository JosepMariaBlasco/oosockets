/* ctrlc2.rex how: other ways to trap a HALT, a Ctrl-C from outside; is the program all right afterwards? */
parse arg how
a = .DateTime~new; .local~p = .Properties~new; .local~q = .CircularQueue~new(5); say "ready"; .output~flush; n = 0; seen = 0
select case how
  when "signal" then signal on halt
  when "call" then call on halt name counted
  otherwise nop
end
if how == "catch in caller" then do
  do; call deep; catch halt; say "HALT" condition("D"); catch c = syntax; say c~code "in the routine that does not trap it"; end; call after; exit
end
do i = 1 to 100000000 while seen == 0
  x = (.DateTime~new - a)~totalSeconds; .p~setProperty("a", i); .q~queue(i); y = .q~makeString; n = i
  if \datatype(x, "N") then say "WRONG VALUE" x
end
say "HALT, and the loop went on to its end"; call after; exit
halt: say "HALT, line" sigl; call after; exit
counted: seen = 1; return
deep: procedure; do forever; x = .DateTime~new; end
after:
  m = .O~new~start("use"); do 100 while \m~completed; call SysSleep 0.01; end
  if m~completed then say "afterwards: another activity can use the same objects" m~result; else say "afterwards: BLOCKED"
  return
::class O
::method use; .p~setProperty("b", 1); .q~queue("z"); return .p~getProperty("b") .q~lastItem
