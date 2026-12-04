/* Two activities that only run clauses. Each time slice (24 ms) the one
   running yields; the other, already waiting in line, should run at once.
   Prints how long main waited, each time it lost the CPU, over 2 seconds. */
numeric digits 20
.Spinner~new~start("spin")
call sysSleep 0.1
gaps = .array~new
t = time("F"); stop = t + 2000000
do while t < stop
  n = time("F")
  if n - t > 2000 then gaps~append((n - t) / 1000)
  t = n
end
.local~stop = .true
s = 0; big = 0
do g over gaps; s += g; if g >= 45 then big += 1; end
say gaps~items "waits; average" (s / max(1, gaps~items))~format(,1) "ms;" big "of them 45 ms or more"
::class Spinner
::method spin
  do until .local~stop == .true
    nop
  end
