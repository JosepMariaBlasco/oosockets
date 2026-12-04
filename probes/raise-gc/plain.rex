#!/usr/bin/env rexx
/* The 98.941 of loop.rex without ooSockets: an unguarded method that
   raises SYNTAX 48.900 with an ARRAY whose items call a routine and a
   method, as OptionsByName~optionRefused in oosockets.cls does, run by
   workers activities at once, rounds times each. Anything but 48.900 is
   written out (code, message, additional).

     rexx plain.rex [rounds [workers [guarded]]]   (defaults 200000, 16, 0)

   guarded 1: the method is guarded, so only one activity runs it at once.
   Exit status 1 if anything but 48.900 was seen. */

  parse arg rounds workers guarded .
  if rounds == "" then rounds = 200000
  if workers == "" then workers = 16
  if guarded == "" then guarded = 0
  parse version v
  say "ooRexx:" v
  say "rounds:" rounds", workers:" workers", guarded:" guarded
  o = .Raiser~new
  busy = .array~new
  do w = 1 to workers
    busy~append(.Worker~new~start("run", o, rounds, guarded))
  end
  bad = 0
  do m over busy
    bad += m~result
  end
  say bad "other than 48.900"
  exit bad > 0

::class Worker
::method run
  use arg o, rounds, guarded
  bad = 0
  do i = 1 to rounds
    c = .nil
    do
      if guarded then o~refuseGuarded("IPV6_V6ONLY")
      else o~refuse("IPV6_V6ONLY")
    catch c = syntax
    end
    if c \== .nil, c~code == 48.900 then iterate
    bad += 1
    if bad <= 5 then do
      if c == .nil then say "round" i": no condition"
      else say "round" i":" c~code "|" c~message "| additional[1]:" c~additional[1]
    end
  end
  return bad

::class Raiser
::method refuse unguarded
  use arg name
  r = .array~of("ERROR", "Invalid argument", "EINVAL", 22, "", "SOCKET")
  raise syntax 48.900 array(prefix(self) name || ":" r[2] self~where, r[3], r[4], r[5], r[6])
::method refuseGuarded
  use arg name
  r = .array~of("ERROR", "Invalid argument", "EINVAL", 22, "", "SOCKET")
  raise syntax 48.900 array(prefix(self) name || ":" r[2] self~where, r[3], r[4], r[5], r[6])
::method where unguarded
  return "(127.0.0.1, port 1)"

::routine prefix
  use arg o
  return "Socket error:"
