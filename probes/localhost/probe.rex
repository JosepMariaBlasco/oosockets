#!/usr/bin/env rexx
/* What a server asked to listen on "localhost" listens on, and who can
   reach it (Rony's finding F5, 1/12/2026): ServerSocket~new(port, name)
   listens on the first address of the name that binds. See README.md. */
  parse source system . .
  say "system:" system
  say "resolve('localhost'):" oo:Network~resolve("localhost")~toString(, ", ")
  do name over .array~of("localhost", "127.0.0.1", "::1")
    srv = .nil
    do
      srv = oo:TCPServerSocket~new(0, name)
    catch c = syntax, user SocketError
      say "ServerSocket~new(0, '"name"'):" c~additional[1]
      iterate
    end
    port = srv~localPort
    say "ServerSocket~new(0, '"name"'): listens on" srv~localAddress", port" port
    do to over .array~of("127.0.0.1", "::1", "localhost")
      do
        s = oo:TCPSocket~new(to, port, 3)
        say "    oosockets.cls client to" to~left(10) "connected to" s~remoteAddress
        s~close
      catch c = syntax, user SocketError
        say "    oosockets.cls client to" to~left(10) c~additional[1]
      end
    end
    do to over .array~of("127.0.0.1", "localhost")    -- RxSock is IPv4 only
      old = .Socket~new
      rc = old~connect(.InetAddress~new(to, port))
      say "    socket.cls client to   " to~left(10) "rc =" rc", errno" old~errno
      old~close
    end
    srv~close
  end
  -- the command the compatibility draft falls back on for the host's name
  address path "hostname" with output stem out. error stem err.
  say "the command hostname: rc =" rc", lines =" out.0", first = '"out.1"'"

::requires "socket.cls"                      -- first: .Socket is RxSock's
::requires "oosockets.cls" namespace oo
