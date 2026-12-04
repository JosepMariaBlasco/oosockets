#!/usr/bin/env rexx
/* raisegc.rex: RAISE SYNTAX loses its error number, or crashes the interpreter,
   when a garbage collection runs while RAISE evaluates its other expressions.

     rexx raisegc.rex [rounds]          (default 200)

   Part 1: RAISE SYNTAX 48.900 ARRAY(churn(i)). Each round should arrive as
           48.900 with "round i" as ADDITIONAL[1]; without the fix some arrive
           as 98.941 ("Unknown error number specified on RAISE SYNTAX").
   Part 2: RAISE SYNTAX 48.900 DESCRIPTION (churn(i)). Each round should arrive
           with an empty ADDITIONAL array; without the fix ADDITIONAL can be
           some other object, and the interpreter can crash.

   churn() allocates enough for a garbage collection, and then fills the freed
   memory with new numbers. Exit status 1 if any round was wrong.

   Run on ooRexx 5.3.0 r13718, Ubuntu 24.04 x86_64: part 1, 47 of 200 rounds
   wrong; part 2, a wrong ADDITIONAL, then a segmentation fault.           */

  parse arg rounds .
  if rounds == "" then rounds = 200
  parse version v
  say "ooRexx:" v

  bad = 0                                 -- part 1: ARRAY
  do i = 1 to rounds
    c = .nil
    do
      raise syntax 48.900 array(churn(i))
    catch c = syntax
    end
    if c~code \== "48.900" | c~additional[1] \== "round" i then do
      bad += 1
      if bad <= 5 then say "ARRAY, round" i":" c~code "|" c~additional[1]
    end
  end
  say "ARRAY:" bad "of" rounds "rounds wrong"
  total = bad

  bad = 0                                 -- part 2: DESCRIPTION
  do i = 1 to rounds
    c = .nil
    do
      raise syntax 48.900 description (churn(i))
    catch c = syntax
    end
    ok = c~code == "48.900" & c~description == "round" i
    if ok then ok = c~additional~isA(.array)
    if ok then ok = c~additional~items == 0
    if \ok then do
      bad += 1
      if bad <= 5 then say "DESCRIPTION, round" i":" c~code "|" c~description "|" c~additional
    end
  end
  say "DESCRIPTION:" bad "of" rounds "rounds wrong"
  total += bad
  exit total > 0

/* churn(i): garbage enough for a garbage collection, then new numbers in the
   freed memory; returns "round i"                                           */
::routine churn
  use arg i
  a = .array~new
  do j = 1 to 20000
    a~append(j * 1.5)
  end
  return "round" i
