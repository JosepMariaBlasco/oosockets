/* nested.rex threads rounds depth spinners: short-lived Java threads call Rexx, which calls
   Java, which calls Rexx again ("depth" times), while Rexx activities compute; the
   answer is the depth.                                                              */
parse arg threads rounds depth spinners .
.local~stop = .false
.local~nested = bsf.loadClass("Nested")
do spinners; .Spinner~new~run; end
proxy = BsfCreateRexxProxy(.Callback~new, , "java.util.function.IntUnaryOperator")
call time "R"
say .nested~bsf.invoke("run", proxy, threads, rounds, depth)"," time("E")~format(, 1) "s"
.local~stop = .true
::requires "BSF.CLS"
::class Callback
::method applyAsInt unguarded
  use arg n
  if n = 0 then return 0
  return 1 + .nested~back(n - 1)
::class Spinner
::method run unguarded
  reply
  do while \.stop
    do 20; nop; end
  end
