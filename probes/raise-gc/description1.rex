/* RAISE SYNTAX 48.900 DESCRIPTION (churn(i)), 200 times, one activity: churn() makes a garbage
   collection likely while the expression is evaluated (Rony's RAISE_GC).
   Prints each round that did not come back as 48.900 with its insert, and
   the count. Before the fix of RaiseInstruction.cpp the RC (and the default
   ADDITIONAL array) could be collected meanwhile. */
bad = 0
do i = 1 to 200
  c = .nil
  do
    raise syntax 48.900 description (churn(i))
  catch c = syntax
  end
  if c~code \== "48.900" | c~description \== "round" i then do; bad += 1; say i c~code; end
  else if \c~additional~isA(.Array) then do; bad += 1; say i "additional not an array"; end
  else if c~additional~items \== 0 then do; bad += 1; say i "additional items" c~additional~items; end
end
say "description:" bad "bad of 200"
exit
::routine churn                    -- garbage enough for a garbage collection,
  use arg i                        -- then new objects in the freed memory
  a = .array~new
  do j = 1 to 20000
    a~append(j * 1.5)
  end
  return "round" i

::class RaiseGC.Worker
::method run
  use arg o, rounds
  bad = 0
  do i = 1 to rounds
    c = .nil
    do
      o~refuse("IPV6_V6ONLY")
    catch c = syntax
    end
    if c == .nil then bad += 1
    else if c~code \== "48.900" then bad += 1
  end
  return bad

::class RaiseGC.Raiser
::method refuse unguarded
  use arg name
  r = .array~of("ERROR", "Invalid argument", "EINVAL", 22, "", "SOCKET")
  raise syntax 48.900 array(prefix(self) name || ":" r[2] self~where, r[3], r[4], r[5], r[6])
::method where unguarded
  return "(127.0.0.1, port 1)"

::routine prefix
  use arg o
  return "Socket error:"
