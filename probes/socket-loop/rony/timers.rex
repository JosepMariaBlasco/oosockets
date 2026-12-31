/* timers.rex n: n timers, no socket: run must return when the last one was there */
parse arg n .
loop = .SocketLoop~new; h = .H~new
do i = 1 to n; loop~after(i / 20, h, "tick"); end
call time "R"; r = loop~run
say n "timers: run returned" r "after" format(time("E"), , 2) "s," h~count "ticks"
::class H
::method init; expose count; count = 0
::attribute count get
::method tick; expose count; count += 1
::requires "oosockets.cls"
