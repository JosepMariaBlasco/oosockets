/* many.rex [activities [seconds [kind]]]: throughput and fairness with many
   activities. Each activity runs for the same wall time and counts its
   rounds; it also notes the longest time it was off the CPU (a gap between
   two rounds). kind: "spin" (only clauses), "guard" (each round enters a
   guarded method of one shared object), "native" (each round makes a call
   that releases the kernel, SysSleep 0).
   Prints the total, the fewest and most rounds of an activity, and the
   longest wait any activity had. Starvation shows as an activity with few
   rounds or a long wait; a lost wake-up as a run that never ends. */
parse arg n secs kind .
if n == "" then n = 16
if secs == "" then secs = 2
if kind == "" then kind = "spin"
numeric digits 20
shared = .Shared~new
.local~go = .false
.local~stop = .false
workers = .array~new
msgs = .array~new
do i = 1 to n
  w = .Worker~new(kind, shared)
  workers~append(w)
  msgs~append(w~start("run"))
end
call sysSleep 0.2
.local~go = .true
call sysSleep secs
.local~stop = .true
total = 0; lo = 1e20; hi = 0; worst = 0
do m over msgs
  parse value m~result with rounds gap
  total += rounds; lo = min(lo, rounds); hi = max(hi, rounds); worst = max(worst, gap)
end
say kind n "activities," secs "s:" total "rounds; fewest" lo", most" hi"; longest wait" (worst / 1000)~format(,1) "ms"
exit

::class Shared
::method touch guarded
  expose count
  if var("count") then count += 1; else count = 1

::class Worker
::method init
  expose kind shared
  use arg kind, shared
::method run unguarded
  expose kind shared
  numeric digits 20
  do while .local~go \== .true; call sysSleep 0.01; end
  rounds = 0; gap = 0; t = time("F")
  do while .local~stop \== .true
    select
      when kind == "guard" then shared~touch
      when kind == "native" then call sysSleep 0
      otherwise do 20; nop; end
    end
    rounds += 1
    n = time("F"); gap = max(gap, n - t); t = n
  end
  return rounds gap
