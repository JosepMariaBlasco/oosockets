#!/usr/bin/env rexx
/* The 98.941 seen once on macOS 15 (ARM), 3/12/2026: one run of the tests
   got "Unknown error number specified on RAISE SYNTAX" where
   option("IPV6_V6ONLY") on a UDPSocket of IPv4 raises 48.900 (Options.
   testGroup, test_option_this_system_lacks). Every 48.900 in oosockets.cls
   is a constant RAISE SYNTAX 48.900, and the native code raises nothing, so
   Rony (3/12/2026, evening) suspects the interpreter, perhaps a race that
   only ARM's weaker memory ordering shows. This repeats that call, rounds
   times, while workers other activities do the same and also raise a
   plain 48.900 from a class of no package of ours; anything but 48.900 is
   written out whole (every index of the condition object, its traceback).

     rexx loop.rex [rounds [workers]]       (defaults 3000 and 4)

   Exit status 1 if anything but 48.900 was seen. */

  parse arg rounds workers .
  if rounds == "" then rounds = 3000
  if workers == "" then workers = 4
  parse version v
  parse source os .
  say "ooRexx:" v "on" os
  say "rounds:" rounds", workers:" workers

  stop = .Stop~new
  busy = .array~new
  do w = 1 to workers
    busy~append(.Worker~new~start("run", w, stop))
  end
  t = time("R")
  tally = .Tally~new
  call rounds "main", rounds, tally
  stop~set
  do m over busy
    tally~add(m~result)
  end
  say "main and workers:" tally~report "in" format(time("E"), , 1) "s"
  if tally~bad > 0 then do
    say "FOUND: conditions other than 48.900"
    exit 1
  end
  say "nothing but 48.900"
  exit 0

-- n rounds of: option("IPV6_V6ONLY") on a UDPSocket of IPv4; a plain RAISE
-- SYNTAX 48.900 of a class that is not ooSockets'.
::routine rounds
  use arg who, n, tally, stop = .nil
  u = .UDPSocket~new(0, "127.0.0.1")
  do
    i = 0
    loop
      i += 1
      if stop == .nil then do
        if i > n then leave
      end
      else if stop~isSet then leave
      c = .nil
      do
        u~option("IPV6_V6ONLY")
      catch c = syntax
      end
      if c == .nil then tally~answered
      else if c~code == 48.900 then tally~good
      else do
        tally~wrong
        call dump who "round" i "option", c
      end
      c = .nil
      do
        .Plain~raiser
      catch c = syntax
      end
      if c \== .nil, c~code == 48.900 then tally~good
      else do
        tally~wrong
        call dump who "round" i "plain", c
      end
    end
  finally
    u~close
  end

-- Everything in the condition object.
::routine dump
  use arg where, c
  say "----" where
  if c == .nil then do
    say "  no condition at all"
    return
  end
  do ix over c~allIndexes~sort
    v = c[ix]
    select
      when v~isA(.Array) then do
        say " " ix":" v~items "items"
        do k = 1 to v~last
          say "    ["k"]" v[k]
        end
      end
      when v~isA(.List) | v~isA(.Queue) then do
        say " " ix":"
        do line over v
          say "    " line
        end
      end
      otherwise say " " ix":" v
    end
  end

::class Worker
::method run
  use arg w, stop
  tally = .Tally~new
  call rounds "worker" w, 0, tally, stop
  return tally

::class Stop
::method init
  expose flag
  flag = .false
::method set unguarded
  expose flag
  flag = .true
::method isSet unguarded
  expose flag
  return flag

::class Tally
::method init
  expose good wrong answered
  good = 0; wrong = 0; answered = 0
::method good
  expose good
  good += 1
::method wrong
  expose wrong
  wrong += 1
::method answered
  expose answered
  answered += 1
::method bad
  expose wrong
  return wrong
::method add
  expose good wrong answered
  use arg other
  parse value other~report with g "48.900," x "other," a .
  good += g; wrong += x; answered += a
::method report
  expose good wrong answered
  return good "48.900," wrong "other," answered "answered"

::class Plain
::method raiser class
  raise syntax 48.900 array("Plain: not supported on this system (127.0.0.1, port 1)")

::requires "oosockets.cls"
