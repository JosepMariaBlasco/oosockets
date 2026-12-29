::requires "oosockets.cls"
::routine desk public                    -- KDE's settings name this script ("" : discovery)
  use arg address
  call value "XDG_CURRENT_DESKTOP", "KDE", "ENVIRONMENT"; call value "XDG_CONFIG_HOME", directory()"/kde", "ENVIRONMENT"; call SysMkDir "kde"
  s = .stream~new("kde/kioslaverc")~~open("write replace"); s~lineOut("[Proxy Settings]"); s~lineOut("ProxyType="word("3 2", 1 + (address \== ""))); if address \== "" then s~lineOut("Proxy Config Script="address); s~close
::routine put public
  use arg name, text; call SysFileDelete name; s = .stream~new(name)~~open("write replace"); s~charOut(text); s~close; return directory()"/"name
::routine ask public
  signal on syntax; use arg url, limit = 10
  out = ""; do p over .Network~proxiesFor(url, limit); if p == .nil then out ||= " direct"; else out ||= " "p~string; end; return out~strip
syntax: return "!" condition("O")~code condition("O")~message~left(230)
