/* Bug #2222's test_hostinfo_threads, with what differs printed: the
   same three lookups, first in one thread (24,000 calls), then in 8
   threads of 3,000 each. Every answer that is not the first one's is
   counted and shown, with the field that differs.
   Usage: rexx probe.rex [threads [loops]] */
parse arg threads loops .
if threads == "" then threads = 8
if loops == "" then loops = 3000
calls = .array~of(.array~of('SockGetHostByName', 'localhost'), -
                  .array~of('SockGetHostByName', '127.0.0.1'), -
                  .array~of('SockGetHostByAddr', '127.0.0.1'))
expected = .array~new
do c over calls
  expected~append(resolve(c))
end
say "Expected (rc/name/addr/addr.0/alias.0/errno):"
do n = 1 to calls~items
  say "  "calls[n][1]"("calls[n][2]"): "expected[n]
end

say
say "One thread," threads * loops "calls:"
t0 = time('E')
seen = run(0, threads * loops, calls, expected)
call report seen, time('E') - t0

say
say threads "threads," loops "calls each:"
seen = .table~new
done = .queue~new
t0 = time('E')
do t = 1 to threads
  .resolver~new~start('go', t, loops, calls, expected, done)
end
do threads
  do while done~isEmpty
    call SysSleep 0.01
  end
  one = done~pull
  do key over one~allIndexes
    call count seen, key, one[key]
  end
end
call report seen, time('E') - t0
exit

::routine run
  use strict arg t, loops, calls, expected
  seen = .table~new
  do i = 1 to loops
    n = (i + t) // calls~items + 1
    got = resolve(calls[n])
    if got \== expected[n] then
      call count seen, calls[n][1]"("calls[n][2]"): "got, 1
  end
  return seen

::routine count
  use strict arg seen, key, more
  v = seen~at(key)
  if v == .nil then v = 0
  seen~put(v + more, key)

::routine report
  use strict arg seen, secs
  if seen~items == 0 then say "  every answer as expected (" || secs~format(, 2) "s)"
  else do
    total = 0
    do key over seen~allIndexes~sort
      say "  "seen[key]"x  "key
      total += seen[key]
    end
    say "  "total "answers differed (" || secs~format(, 2) "s)"
  end

-- rc, name, first address, number of addresses, of aliases, errno
::routine resolve
  use strict arg which
  drop h.
  if which[1] == 'SockGetHostByName' then
    rc = SockGetHostByName(which[2], 'h.!')
  else
    rc = SockGetHostByAddr(which[2], 'h.!')
  return rc'/'h.!name'/'h.!addr'/'h.!addr.0'/'h.!alias.0'/'errno

::class resolver
::method go unguarded
  use strict arg t, loops, calls, expected, done
  done~queue(run(t, loops, calls, expected))

::requires 'rxsock' LIBRARY
