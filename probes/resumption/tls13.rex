/* Windows' own TLS client and resumption (TLSOptions~resumption): when does a
   connection resume? tls13.rex openssl <port> | own. The page of openssl's
   server says by itself whether the session was new.                       */
parse arg kind port
certs = "tests/certs/"
if kind == "own" then do
  call value "OOSOCKETS_TLS", "openssl", "ENVIRONMENT"
  srv = .TLSServerSocket~new(0, .TLSOptions~new~~certificate(certs"server.pem", "test")~~sendWith("resumption=", .array~of(.true)), "127.0.0.1")
  port = srv~localPort
  .Server~new~start("serve", srv)
end
call value "OOSOCKETS_TLS", "schannel", "ENVIRONMENT"
do versions over .array~of("1.3 1.3", "1.2 1.3", "1.2 1.2")
  do wait over .array~of(0, 1)
    do how over .array~of("line", "end")
      .TLSOptions~clearSessions
      o = .TLSOptions~new~~trust(certs"ca.pem")
      o~minVersion = versions~word(1)
      o~maxVersion = versions~word(2)
      o~resumption = .true
      out = ""
      do 4
        do
          s = .TLSSocket~new("localhost", port, o, 10)
          s~readTimeout = 5
          s~charOut("GET / HTTP/1.0" || "0d0a0d0a"x)
          said = "?"; lines = 0
          do while s~chars > 0
            l = s~lineIn; lines += 1
            if l~pos("New, TLS") > 0 then said = "new"
            if l~pos("Reused, TLS") > 0 then said = "REUSED"
            if how == "line" then leave
          end
          call SysSleep wait
          out ||= " ["s~resumed || "," || said || "," || lines || "," || s~protocol"]"
          s~close
        catch c = syntax, user Sockets.Error
          out ||= " ["c~additional[1]"]"
        end
      end
      say kind "versions" versions "| wait" wait "| read to the" how "|" out
    end
  end
end
if kind == "own" then srv~close
::requires "oosockets.cls"
::class Server
::method serve
  use arg srv
  do forever
    do
      c = srv~accept
      c~readTimeout = 10
      do while c~lineIn \== ""; end
      c~charOut("New, TLS? an answer" || "0d0a"x || "and its second line" || "0d0a"x)
      c~close
    catch syntax, user Sockets.Error
      return
    end
  end
