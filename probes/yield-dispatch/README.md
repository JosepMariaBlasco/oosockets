# An activity that yields does not wake the next one (50 ms per yield)

The probe for
`oorexx-bridges/oorexx-bugs/2026-12-04-yield-does-not-wake-next-activity.md`,
and for what Rony asked before a patch goes in (his answer of 4/12/2026).

## The history

`ActivityManager::addWaitingActivity` releases the kernel with
`releaseAccess()` ("release the kernel semaphore and poke the next
activity"). Until r13007 (24/8/2025, Dom Wise's patch for bug #2030)
`ActivityManager::releaseAccess()` always dispatched the next activity.
r13007 gave it a parameter, for `InterpreterInstance::terminate`'s
`exitCurrentThread(false)`, with the default `true` in
`Activity::releaseAccess` but `false` in `ActivityManager::releaseAccess`;
in the same commit it called `ActivityManager::releaseAccess()` "with the
usual nudge to the dispatch queue". That call became an explicit
`dispatchNext` later (bug #2072). In trunk (r13810) the only call of
`ActivityManager::releaseAccess` without an argument is
`addWaitingActivity`'s; every other `releaseAccess()` Rony listed is
`Activity`'s, whose default is `true`.

## The variants (files at r13807, copied over the checkout)

- **orig**: r13807 as it is.
- **fix1** (`fix1/`): `ActivityManager::releaseAccess`'s default back to
  `true`. The 50 ms go; but with many activities each waits longer, not
  less (measured here, Linux x86_64, 2 cores: 16 spinning activities, the
  longest wait 0.7–1.0 s as is, 1.1–2.0 s with fix1). The reason: a
  waiter in the dispatch queue waits `MaxDispatchWait` (50 ms) and then
  leaves the line for the kernel lock, which is not FIFO. With 16
  activities a turn of the queue is 16 × 24 ms, so most of them have left
  the line; with fix1 the activity just dispatched comes fresh to the lock
  and gets ahead of those that have waited longest.
- **fix3** (`fix3/`): fix1, and `Activity::waitForDispatch` (now in
  `Activity.cpp`) keeps its place while the queue moves: a wait that times
  out ends only if nobody was dispatched during it
  (`ActivityManager::dispatchCount()`, counted by `dispatchNext`). The
  timeout stays a guard against a stall (a dispatch that never comes), not
  a turn limit. (A "fix2", fix1 with `MaxDispatchWait` 1000 ms, showed the
  same order but makes a real stall cost a second.)
- **fix4** (`fix4/`): fix3, and `addWaitingActivity` pokes nobody while an
  API call waits (`releaseAccess(!hasApiWaiters())`): the API caller has
  priority, goes straight for the kernel lock and dispatches the next
  activity itself once it has it (`addWaitingApiActivity`). With fix1 and
  fix3, on Linux aarch64, the API callers made about 9,000 calls in 2 s
  instead of 65,000–75,000: the activity poked raced them for the lock.
- **fix5** (`fix5/`): fix4, and the kernel lock goes to the activity
  dispatched last (`ActivityManager::designated`): in `waitForKernel` the
  others (not an API call) let it have the lock first, for at most
  `MaxDispatchWait`. fix3 and fix4 still starved activities on macOS (0
  rounds in 2 s): one dispatched, so out of the queue, lost the lock to
  fresh ones again and again. Here (Linux x86_64) 64 activities take turns
  in order (the longest wait 1.58 s = 64 × 24 ms); but 8 API threads that
  call without pause leave the Rexx activities almost nothing (862 rounds
  in 2 s in one run): how much priority an API call should have is a
  question of design.

## The probes

- `yield50.rex`: two activities; how long the main one waits each time it
  loses the CPU.
- `many.rex <n> <s> spin|guard|native`: n activities for s seconds; the
  rounds in all, the fewest and most of one activity, the longest wait of
  any. Starvation: few rounds or a long wait; a lost wake-up: no end.
- `apicallers.cpp <threads> <spinners> <s>`: native threads calling into
  Rexx through the API (AttachThread, CallRoutine, DetachThread: the
  `hasApiWaiters()` path) while Rexx activities spin.
- `run.sh <label> <home>`: all of them; `suite.sh`: ooRexx's test suite.
- The workflow *Yield dispatch probe* runs them on five platforms.
