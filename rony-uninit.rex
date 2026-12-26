/* uninit.rex [rounds]: ooRexx alone. A HALT that comes while ooRexx runs the UNINIT method of some object on that activity
   ends the UNINIT, and the program never gets it. */
parse arg rounds .
if rounds == "" then rounds = 60
parse version v; say v "on" SysVersion()
.local~cleaned = 0
do kind over .array~of("with UNINIT", "without UNINIT")
  caught = 0; other = 0; lost = 0; lates = 0
  do rounds
    w = .Worker~new; m = w~start("run", kind)
    call SysSleep random(50, 150) / 1000               -- this activity only waits, so the other one cleans up
    done = m~halt                                       -- .true: "the activity has been told"
    call SysSleep 0.5
    late = \m~completed                                  -- half a second later it still runs
    w~stop                                              -- so that it ends if the HALT is lost
    r = m~result
    if r == "HALT" then do; caught += 1; lates += late; end
    else if r == "stopped", done then lost += 1
    else other += 1
  end
  say left(kind, 15) rounds "HALTs:" caught "in CATCH HALT (" || lates "of them late)," other "other," lost "lost;" .cleaned "UNINITs so far"
end
exit 0
::class Worker
::attribute begun get unguarded
::method init
  expose begun go
  begun = .false; go = .true
::method stop unguarded
  expose go
  go = .false
::method run unguarded
  expose begun go
  use arg kind
  do
    begun = .true
    if kind == "with UNINIT" then do while go; o = .WithUninit~new; s = .Array~new(300000); end
    else do while go; o = .Object~new; s = .Array~new(300000); end
  catch halt
    return "HALT"
  end
  return "stopped"
::class WithUninit
::method uninit                                         -- frees something; others run meanwhile
  .local~cleaned += 1
  call SysSleep 0.002
