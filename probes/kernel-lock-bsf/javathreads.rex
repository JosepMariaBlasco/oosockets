/* javathreads.rex [javaThreads [spinners [seconds]]]: BSF4ooRexx850's Java threads
   calling into ooRexx while Rexx activities spin (for the 50 ms yield stall,
   see Josep Maria Blasco's probes/yield-dispatch: this is apicallers.cpp with
   Java threads instead of native C threads).

   - javaThreads Java threads (class CallLoop) each call a RexxProxy as often
     as they can for the given time; each call goes from Java into ooRexx
     through BSF4ooRexx850 (the API path).
   - spinners Rexx activities loop at the same time (as many.rex "spin").

   Prints, for the Java threads: the calls in all, the fewest and most of one
   thread, the longest time between two calls of a thread; for the
   spinners: the rounds in all, the fewest and most, the longest wait.
   Starvation shows as a thread or activity with few calls/rounds or a long
   wait; a lost wake-up as a run that never ends.

   Needs CallLoop.class (javac CallLoop.java) on the CLASSPATH.          */
parse arg nj ns secs .
if nj == "" then nj = 8
if ns == "" then ns = 4
if secs == "" then secs = 2
numeric digits 20
.local~go = .false
.local~stop = .false
signal on syntax                                  -- stop the spinners on an error

spinners = .array~new                             -- the Rexx activities
do i = 1 to ns
  spinners~append(.Spinner~new~start("run"))
end

proxy = BsfCreateRexxProxy(.Callback~new, , "java.util.function.IntSupplier")
loops = .array~new; threads = .array~new          -- the Java threads
do i = 1 to nj
  loop = .bsf~new("CallLoop", proxy, secs * 1000)
  loops~append(loop)
  threads~append(.bsf~new("java.lang.Thread", loop))
end

call sysSleep 0.2
.local~go = .true
do t over threads
  t~bsf.invoke("start")                           -- Java's start (ooRexx's START is another method)
end
call sysSleep secs
.local~stop = .true
do t over threads                                 -- poll, not join: SysSleep gives up the kernel lock while it waits
  do while t~isAlive
    call sysSleep 0.05
  end
end

calls = 0; lo = 1e20; hi = 0; worst = 0
do loop over loops
  c = loop~getCalls; g = loop~getLongestGap
  calls += c; lo = min(lo, c); hi = max(hi, c); worst = max(worst, g)
end
rounds = 0; rlo = 1e20; rhi = 0; rworst = 0
do m over spinners
  parse value m~result with r gap
  rounds += r; rlo = min(rlo, r); rhi = max(rhi, r); rworst = max(rworst, gap)
end
if ns = 0 then do; rlo = 0; rworst = 0; end
say "java" nj"/"ns"," secs "s:" calls "calls; fewest" lo", most" hi"; longest gap" worst "ms |" -
    "spin:" rounds "rounds; fewest" rlo", most" rhi"; longest wait" (rworst / 1000)~format(,1) "ms"
exit

syntax:                                           -- an error: let the spinners end, then report it
  .local~stop = .true
  raise propagate

::requires "BSF.CLS"

::class Callback                                  -- the Java threads call this
::method getAsInt unguarded
  return 1

::class Spinner                                   -- as many.rex "spin"
::method run unguarded
  numeric digits 20
  do while .local~go \== .true; call sysSleep 0.01; end
  rounds = 0; gap = 0; t = time("F")
  do while .local~stop \== .true
    do 20; nop; end
    rounds += 1
    n = time("F"); gap = max(gap, n - t); t = n
  end
  return rounds gap
