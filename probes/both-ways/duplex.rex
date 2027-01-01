/* TLS with no proxy: both ends write much while another activity of theirs
   reads.  duplex.rex [lines [size [maxVersion]]] */
parse arg lines size version .
if lines == "" then lines = 2000
if size == "" then size = 8000
srv = oo:TCPServerSocket~new(0, "127.0.0.1")
part = .Part~new
.local~at = .directory~new
so = serverOptions("server.pem", "test"); co = oo:TLSOptions~new~~trust(certFile("ca.pem"))
if version \== "" then co~maxVersion = version
acc = part~start("server", srv, so)
c = oo:TLSSocket~new("localhost", srv~localPort, co)
c~charOut("!"); s = acc~result
do k over .array~of(c, s); k~readTimeout = 15; k~writeTimeout = 15; end
call time "R"
w1 = part~start("write", c, lines, size, "client writes"); w2 = part~start("write", s, lines, size, "server writes")
r1 = part~start("read", c, lines, size, "client reads");   r2 = part~start("read", s, lines, size, "server reads")
bad = w1~result + w2~result + r1~result + r2~result
say "#####" c~protocol lines "lines of" size":" word("ok WRONG", 1 + (bad > 0)) time("E")~format(, 2)"s"
do k over .at~allIndexes~sort; say "   " k":" .at[k]; end
c~abort; s~abort
exit (bad > 0)
::requires 'oosockets.cls' namespace oo
::requires 'peer.cls'
::class Part
::method server unguarded
  use arg srv, so
  s = srv~accept; s~startTLSServer(so); x = s~charIn
  return s
::method write unguarded
  use arg s, lines, size, who
  do i = 1 to lines
    .at[who] = "line" i
    if s~lineOut(i "y"~copies(size)) \== 0 then do; .at[who] ||= " stopped:" s~description; return 1; end
  end
  .at[who] = "all"
  return 0
::method read unguarded
  use arg s, lines, size, who
  do i = 1 to lines
    .at[who] = "line" i
    if s~lineIn \== i "y"~copies(size) then do; .at[who] ||= " stopped:" s~description; return 1; end
  end
  .at[who] = "all"
  return 0
