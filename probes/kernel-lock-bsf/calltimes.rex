/* calltimes.rex javaThreads spinners seconds pause: how long do calls from Java into
   ooRexx take (BSF4ooRexx850), while Rexx activities compute?

   - javaThreads Java threads (class CallTimes) call a RexxProxy for the given
     time, with a pause (ms) between the calls, as a window's events do
   - spinners Rexx activities only compute meanwhile

   Shows the number of calls, the longest first call of a thread, and of
   all other calls the median, the 99th of 100 and the longest, in ms.      */
parse arg nj ns secs pause .
.local~stop = .false
spinners = .array~new
do ns
  spinners~append(.Spinner~new~start("run"))
end
proxy = BsfCreateRexxProxy(.Callback~new, , "java.util.function.IntSupplier")
loops = .array~new; threads = .array~new
do nj
  loop = .bsf~new("CallTimes", proxy, secs * 1000, pause)
  loops~append(loop)
  threads~append(.bsf~new("java.lang.Thread", loop))
end
do t over threads; t~bsf.invoke("start"); end
do t over threads
  do while t~isAlive; call sysSleep 0.05; end
end
.local~stop = .true
calls = 0; first = 0; median = 0; most = 0; longest = 0
do loop over loops
  parse value loop~getSummary with n f m p l
  calls += n; first = max(first, f); median = max(median, m); most = max(most, p); longest = max(longest, l)
end
rounds = 0; fewest = 1e9
do m over spinners; r = m~result; rounds += r; fewest = min(fewest, r); end
if ns = 0 then fewest = 0
say calls "calls; first" ms(first)"; then median" ms(median)", 99%" ms(most)", longest" ms(longest) "ms | spinners" rounds "rounds, fewest" fewest
exit
ms: return (arg(1) / 1000)~format(, 1)

::requires "BSF.CLS"
::class Callback
::method getAsInt unguarded
  return 1
::class Spinner
::method run unguarded
  rounds = 0
  do while \.local~stop
    do 20; nop; end
    rounds += 1
  end
  return rounds
