/* halts.rex rounds [url]: a HALT at a random moment while .Network~proxiesFor finds, reads, loads or runs a script: does the program's CATCH HALT get it, is a HALT
   ever lost, and is an answer ever wrong ("direct") because of it? url: the script server's (server.py) */
parse arg rounds base only
call random 1, 2, 2912
list = ""; do i = 1 to 300; list ||= '"h' || i || '.big.example", '; end
big = 'var hits = [' || list || '"z"]; function one(h) { if (/^h(\d+)\.(big|small)\.example$/.test(h)) return true; return false; }' || "0a"x -
 'function FindProxyForURL(url, host) { var n = 0; for (var i = 0; i < hits.length; i++) { one(hits[i]) && n++; if (shExpMatch(hits[i], "z*")) return "PROXY p:" + n; } return "DIRECT"; }' || "0a"x
fat = 'function FindProxyForURL(url, host) { return "PROXY p:300"; }' || "0a"x || "// "copies("x", 1048400)
.local~here = directory(); .local~want = "http://p:300/"; .local~base = base; .local~big = big; .local~fat = fat
kinds = .array~of("load and run", "run", "a file of 1 MiB", "a name"); if base \== "" then kinds~append("over http")
if only \== "" then kinds = .array~of("over http")
do what over kinds
  .local~done = 0; halts = 0; lost = 0; other. = 0; names = ""
  -- two settings with two scripts, used in turn: so each time it is read or fetched anew
  do i = 1 to 2
    select case what
      when "a file of 1 MiB" then x = put("h"i".pac", fat"// "i)
      when "a name" then x = put("h"i".pac", big~changeStr("var n = 0;", 'var n = 0; dnsResolve("localhost"); isResolvable(host); myIpAddress();')"// "i)
      when "over http" then x = base"/fresh.pac?"i
      otherwise x = put("h"i".pac", big"// "i)
    end
    call desk x; call SysMkDir "k"i; call SysFileDelete "k"i"/kioslaverc"; call SysFileCopy "kde/kioslaverc", "k"i"/kioslaverc"
  end
  do rounds
    m = .W~new~start("run", what); call SysSleep random(1, 60) / 1000; if \m~completed then m~halt
    t = time("T"); do while \m~completed, time("T") - t < 4; call SysSleep 0.005; end
    if \m~completed then do; lost += 1; do while \m~completed; m~halt; call SysSleep 0.05; end; r = m~result; iterate; end
    r = m~result; if r == "HALT" then halts += 1; else do; if other.r == 0 then names ||= r || "0a"x; other.r += 1; end
  end
  say what~left(16) rounds "HALTs:" halts "to CATCH HALT," lost "lost;" .done "right answers in between"
  do n over names~makeArray("0a"x); say "   " right(other.n, 3) n; end; .output~flush
end
exit 0
::requires "lib.rex"
::class W
::method run
  use arg what; n = 0; if what == "run" then call value "XDG_CONFIG_HOME", .here"/k1", "ENVIRONMENT"
  do
    do forever
      n = \n; if what \== "run" then call value "XDG_CONFIG_HOME", .here"/k"n + 1, "ENVIRONMENT"
      r = .Network~proxiesFor("https://www.example.org/", 20)
      x = r[1]; if x == .nil then return "WRONG: direct, at" n "after" .done "answers;" probe(); if x~string \== .want then return "WRONG:" x; .local~done += 1
    end
  catch halt; return "HALT"
  catch c = syntax; return c~code c~message~left(150)
  end
::routine probe    -- can this machine still make connections?
  signal on syntax; t = .TCPSocket~new("127.0.0.1", 21180, 5); t~close; return "a connection works"
syntax: return "no connection:" condition("O")~message
