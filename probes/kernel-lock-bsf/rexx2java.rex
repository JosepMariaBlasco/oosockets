/* rexx2java.rex spinners calls: how long do calls from Rexx to Java take, while others compute? */
parse arg spinners calls .
.local~stop = .false
do spinners; .Spinner~new~run; end
call sysSleep 0.1
text = .bsf~new("java.lang.StringBuilder", "abc")
longest = 0
began = time("F")
do i = 1 to calls until time("F") - began > 20000000   -- 20 s at most
  t = time("F")
  n = text~length
  longest = max(longest, time("F") - t)
end
used = time("F") - began
.local~stop = .true
say spinners "computing:" min(i, calls) "calls of Java in" (used / 1000000)~format(, 2) "s =" -
    (used / 1000 / min(i, calls))~format(, 2) "ms each, longest" (longest / 1000)~format(, 1) "ms"
::options digits 20
::requires "BSF.CLS"
::class Spinner
::method run unguarded
  reply
  do while \.stop
    do 20; nop; end
  end
