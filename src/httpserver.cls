/*----------------------------------------------------------------------------*/
/*                                                                            */
/* Copyright (c) 2027 Rexx Language Association. All rights reserved.         */
/*                                                                            */
/* This program and the accompanying materials are made available under       */
/* the terms of the Common Public License v1.0 which accompanies this         */
/* distribution. A copy is also available at the following address:           */
/* https://www.oorexx.org/license.html                                        */
/*                                                                            */
/* Redistribution and use in source and binary forms, with or                 */
/* without modification, are permitted provided that the following            */
/* conditions are met:                                                        */
/*                                                                            */
/* Redistributions of source code must retain the above copyright             */
/* notice, this list of conditions and the following disclaimer.              */
/* Redistributions in binary form must reproduce the above copyright          */
/* notice, this list of conditions and the following disclaimer in            */
/* the documentation and/or other materials provided with the distribution.   */
/*                                                                            */
/* Neither the name of Rexx Language Association nor the names                */
/* of its contributors may be used to endorse or promote products             */
/* derived from this software without specific prior written permission.      */
/*                                                                            */
/* THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS        */
/* "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT          */
/* LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS          */
/* FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT   */
/* OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,      */
/* SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED   */
/* TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA,        */
/* OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY     */
/* OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING    */
/* NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS         */
/* SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.               */
/*                                                                            */
/*----------------------------------------------------------------------------*/



/* httpserver.cls: a small HTTP server for ooRexx, on SocketLoop. For teaching,
   for tests, and for tools on one's own machine; not to face the Internet.

   .HTTPServer~new(8080)~~files("/", "site")~run          -- a directory

   server = .HTTPServer~new(8080)
   server~on("GET", "/", .Site~new, "home")               -- pages and data
   server~on("GET", "/orders/{id}", .Site~new, "order")
   server~run

   ::class Site
   ::method home
     return "<h1>Hello</h1>"                              -- HTML
   ::method order
     use arg request, id
     return .HTTP~json(.array~of(id, "tea"))

   How it works. An HTTPServer has a SocketLoop, which sends its messages to the
   server (a client has come) and to an HTTPConnection for each client (it has
   sent something; it takes more). Those run in the activity of run, and wait
   for nobody. A request that is whole goes to its handler in an activity of
   its own, at most activities of them, and that activity gives the answer
   to the connection, which sends it with the loop.

   A request for a WebSocket (websocket.cls) ends its HTTPConnection: an
   HTTPSocket takes its place, which hands what comes to the program's handler,
   in activities too, one thing at a time for each client.

   Locks: an HTTPConnection's guarded methods may call the server's, and both
   the loop's; never the other way round.                                     */

/*============================================================================*/
/* HTTPServer                                                                 */
/*============================================================================*/
::class HTTPServer public

/** new(port [, options [, address]]): listens at once, on this machine only
    unless address says another ("": all). port 0: a free one. options: a
    TLSOptions, for https://. new(socket): on a server socket that the program
    has made. */
::method init
  expose sockets loop exact patterns folders connections waiting running full -
         timeout idle maxBody maxConnections activities hosts log types url local front closed
  use strict arg port, options = .nil, address = .nil
  if options \== .nil, \options~isA(.TLSOptions) then
    raise syntax 88.914 array("options", "TLSOptions")
  sockets = .array~new
  if port~isA(.TCPServerSocket) then do
    if arg() > 1 then raise syntax 88.938 array("options", "a server socket", "new(socket)")
    sockets~append(port)
  end
  else if address == .nil then self~listenHere(port, options)
  else sockets~append(listenOn(port, options, address))
  loop = .SocketLoop~new
  exact = .stringTable~new; patterns = .array~new; folders = .array~new
  connections = .identityTable~new; waiting = .queue~new; running = 0; full = .false; closed = .false
  timeout = 30; idle = 15; maxBody = 10485760; maxConnections = 500; activities = 32
  hosts = .array~new; log = .error
  types = .stringTable~new
  do line over .resources~types
    do extension over line~subWord(2)~makeArray(" ")
      types[extension] = line~word(1)
    end
  end
  front = .HTTPFront~new(self)
  s = sockets[1]
  local = .true
  if \s~isA(.UnixServerSocket) then do each over sockets
    if \isLoopback(each~localAddress) then local = .false
  end
  select
    when s~isA(.UnixServerSocket) then url = "http://localhost/"
    when local then url = "//localhost:"s~localPort"/"
    otherwise
      host = address
      if host == .nil then host = s~localAddress
      if host == "" | host == "0.0.0.0" | host == "::" then host = .Network~localHostName
      if host~pos(":") > 0 then host = "["host"]"
      url = "//"host":"s~localPort"/"
  end
  if url~startsWith("//") then
    if s~isA(.TLSServerSocket) then url = "https:"url
    else url = "http:"url
  do each over sockets
    loop~add(each, front, "came")
  end

-- This machine only: 127.0.0.1, and ::1 where there is one, since a browser
-- may try either for "localhost".
::method listenHere private
  expose sockets
  use arg port, options
  do attempt = 1 to 20
    first = listenOn(port, options, "127.0.0.1")
    do
      second = listenOn(first~localPort, options, "::1")
    catch c = user SocketError
      if c~additional~name \== "EADDRINUSE" then second = .nil       -- no IPv6 here
      else do
        first~close
        if port == 0, attempt < 20 then iterate
        throw propagate
      end
    end
    leave
  end
  sockets~append(first)
  if second \== .nil then sockets~append(second)

/** on(method, path, handler [, message]): for this method and path, message
    is sent to handler, with the HTTPRequest, and what stood in the place of
    each {name} of path ({name*}, at the end: all the rest). Without message,
    handler is a Routine, and is called. What it returns is the answer. */
::method on
  use strict arg method, path, handler, message = .nil
  method = method~string~upper
  if \isToken(method) | method == "CONNECT" then
    raise syntax 88.917 array("method", "must be the name of an HTTP method, and not CONNECT; found" visible(method))
  if message == .nil then do
    if \handler~isA(.Routine) then raise syntax 88.917 array("handler", "must be a Routine where there is no message; found" handler~string)
  end
  else if \handler~hasMethod(message~string), \handler~hasMethod("UNKNOWN") then
    raise syntax 97.1 array(handler, message)
  self~route(method, path, .HTTPRoute~new(handler, message))

/** webSocket(path, handler [, protocols]): who asks for a WebSocket at this
    path gets one (websocket.cls). To handler are sent received(ws, message,
    binary), and, if it has the methods, opened(ws, request, and what stood in
    the place of each {name}) at the beginning and closed(ws) at the end.
    protocols: the subprotocols that it knows, an Array or a string. */
::method webSocket
  use strict arg path, handler, protocols = .nil
  if \handler~hasMethod("received"), \handler~hasMethod("UNKNOWN") then
    raise syntax 97.1 array(handler, "RECEIVED")
  if protocols == .nil then protocols = .array~new
  if \protocols~isA(.Array) then protocols = .array~of(protocols)
  do each over protocols
    if \isToken(each~string) then
      raise syntax 88.917 array("protocols", "must be names of subprotocols; found" visible(each))
  end
  self~route("=WEBSOCKET", path, .HTTPSocketRoute~new(handler, protocols))

-- ("=WEBSOCKET", among the methods of a path: no method has that name.)
::method route private
  expose exact patterns
  use arg method, path, r
  path = path~string
  if path~left(1) \== "/" then
    raise syntax 88.917 array("path", 'must begin with "/"; found' visible(path))
  segments = path~substr(2)~makeArray("/")
  if path~right(1) == "/" then segments~append("")
  holes = .false
  do i = 1 to segments~items
    s = segments[i]
    if s~verify("{}", "M") == 0 then iterate
    holes = .true
    parse var s "{" name "}" after
    if s~left(1) \== "{" | after \== "" | s~right(1) \== "}" | name~strip("T", "*") == "" | name~verify("{}", "M") > 0 then
      raise syntax 88.917 array("path", "must have {name} as a whole segment; found" visible(path))
    if name~right(1) == "*", i < segments~items then
      raise syntax 88.917 array("path", "must have {name*} at its end only; found" visible(path))
  end
  key = segments~toString("L", "00"x)
  if \holes then do
    if \exact~hasIndex(key) then exact[key] = .stringTable~new
    exact[key][method] = r
    return
  end
  do p over patterns
    if p[1] == key then do
      p[2][method] = r
      return
    end
  end
  patterns~append(.array~of(key, .stringTable~new~~put(r, method), segments))

/** files(path, directory): GET for the files of directory, under path. */
::method files
  expose folders
  use strict arg path, directory
  path = path~string; directory = directory~string
  if path~left(1) \== "/" | path~verify("{}", "M") > 0 then
    raise syntax 88.917 array("path", 'must begin with "/", and have no "{" or "}"; found' visible(path))
  if \SysIsFileDirectory(directory) then
    raise syntax 88.917 array("directory", "must be a directory; found" directory)
  path = path~strip("B", "/")
  if path == "" then under = .array~new
  else under = path~makeArray("/")
  folders~append(.array~of(under, .File~new(directory)~absolutePath))

/** run([timeout]): serves, until stop (.true), or until the seconds have
    passed (.false). */
::method run unguarded
  expose loop
  use strict arg seconds = .nil
  self~sweep
  forward to (loop) message("run") array(seconds)
/** stop: ends run, from any activity. */
::method stop unguarded
  expose loop
  use strict arg
  loop~stop
/** close: listens no more, and drops the connections. */
::method close unguarded
  expose sockets closed
  use strict arg
  closed = .true
  self~stop
  do s over sockets
    self~loop~remove(s)
    s~close
  end
  do c over self~all
    c~drop
  end

/** Where it listens, and its URL, to show or to open. */
::method port unguarded
  expose sockets
  use strict arg
  return sockets[1]~localPort
::attribute url get unguarded
/** The SocketLoop, for the program's own timers and sockets. */
::attribute loop get unguarded

/** How many handlers run at once, each in an activity: 32. 0: they run in
    the activity of run, one by one. */
::attribute activities get unguarded
::attribute activities set
  expose activities
  use strict arg value
  activities = wholeOf("activities", value)
/** The seconds for a request to come whole, and for a client to take
    something of its answer: 30. */
::attribute timeout get unguarded
::attribute timeout set
  expose timeout
  use strict arg value
  timeout = secondsOf("timeout", value)
/** The seconds that a connection waits for another request: 15. */
::attribute idle get unguarded
::attribute idle set
  expose idle
  use strict arg value
  idle = secondsOf("idle", value)
/** The bytes of the largest body: 10 MB. */
::attribute maxBody get unguarded
::attribute maxBody set
  expose maxBody
  use strict arg value
  maxBody = wholeOf("maxBody", value)
/** The connections at once: 500. The others wait to be accepted. */
::attribute maxConnections get unguarded
::attribute maxConnections set
  expose maxConnections
  use strict arg value
  if \value~datatype("W") | value < 1 then
    raise syntax 88.917 array("maxConnections", "must be a positive whole number; found" value~string)
  maxConnections = value + 0
/** An Array: names, besides localhost, that a request may be for while the
    server listens on this machine only (a proxy in front, for instance). */
::attribute hosts get unguarded
::attribute hosts set
  expose hosts
  use strict arg value
  if \value~isA(.Array) then value = .array~of(value)
  hosts = value
/** A stream that gets a line for each request: .error; .nil, none. */
::attribute log get unguarded
::attribute log set
  expose log
  use strict arg value
  log = value
/** A StringTable: an extension, in lowercase, and its media type. */
::attribute types get unguarded

::attribute local package get unguarded

/* ---- its connections ---- */

::method came package unguarded
  expose loop
  use arg server
  s = server~accept
  c = .HTTPConnection~new(self, s, loop)
  self~in(c)
  loop~add(s, c, "arrived")
::method in private
  expose connections full maxConnections loop sockets
  use arg c
  connections[c] = c
  if full | connections~items < maxConnections then return
  full = .true
  do s over sockets; loop~remove(s); end
-- A connection has ended.
::method gone package
  expose connections full maxConnections loop sockets front closed
  use arg c
  connections~remove(c)
  if \full | connections~items >= maxConnections | closed then return
  full = .false
  do s over sockets
    loop~add(s, front, "came")
  end
-- A WebSocket in the place of the connection that asked for it. .false: the
-- server is closed, and has looked at its connections for the last time.
::method becomes package
  expose connections closed
  use arg c, new
  connections~remove(c)
  if closed then return .false
  connections[new] = new
  return .true
::method all private
  expose connections
  return connections~allItems
-- Who has taken too long. (One timer for all.)
::method sweep package unguarded
  expose loop timeout idle sweeper front
  if var("sweeper"), sweeper \== .nil then loop~remove(sweeper)
  now = time("F")
  do c over self~all
    c~late(now)
  end
  sweeper = loop~after(min(1, timeout / 2, idle / 2), front, "sweep")

/* ---- which handler ---- */

-- For a request: an HTTPRoute with its values; an HTTPFile; or an HTTPResponse.
::method find package unguarded
  expose exact patterns folders types
  use arg request, method = (request~method)
  segments = request~segments
  if segments == .nil then return statusPage(400)
  tried = .array~of(method)
  if method == "HEAD" then tried~append("GET")
  allowed = .set~new
  key = segments~toString("L", "00"x)
  if exact~hasIndex(key) then do
    of = exact[key]
    do m over tried
      if of~hasIndex(m) then return .array~of(of[m], .array~of(request))
    end
    allowed~putAll(of~allIndexes)
  end
  do p over patterns
    values = matched(p[3], segments)
    if values == .nil then iterate
    do m over tried
      if p[2]~hasIndex(m) then return .array~of(p[2][m], .array~of(request)~~appendAll(values))
    end
    allowed~putAll(p[2]~allIndexes)
  end
  do f over folders
    file = self~fileOf(f, segments, request)
    if file == .nil then iterate
    if wordPos(method, "GET HEAD") > 0 then return file
    allowed~put("GET")
  end
  forSockets = allowed~hasItem("=WEBSOCKET")
  allowed~remove("=WEBSOCKET")
  if allowed~isEmpty, forSockets then do
    r = statusPage(426)                        -- only as a WebSocket
    r~headers["Upgrade"] = "websocket"
    return r
  end
  if allowed~isEmpty then return statusPage(404)
  if allowed~hasItem("GET") then allowed~put("HEAD")
  allowed~put("OPTIONS")
  if method == "OPTIONS" then r = .HTTPResponse~new(204)
  else r = statusPage(405)
  r~headers["Allow"] = allowed~makeArray~sort~toString("L", ", ")
  return r

-- The file of a directory that a path names; .nil if there is none that may be
-- shown. Nothing of a name is trusted: each is looked at, and no link followed.
::method fileOf private unguarded
  expose types
  use arg folder, segments, request
  under = folder[1]; n = under~items
  if segments~items < n then return .nil
  do i = 1 to n
    if segments[i] \== under[i] then return .nil
  end
  separator = .File~separator
  name = folder[2]~strip("T", separator)
  directory = .true
  do i = n + 1 to segments~items
    s = segments[i]
    if s == "" then do
      if i == segments~items then leave
      return .nil
    end
    if \directory | \isShown(s) then return .nil
    name ||= separator || s
    if SysIsFileLink(name) then return .nil
    directory = SysIsFileDirectory(name)
    if \directory, \SysIsFile(name) then return .nil
  end
  if directory then do
    if segments~items == n & n > 0 | segments~items > n & segments[segments~items] \== "" then do
      if \SysIsFile(name || separator"index.html") then return .nil
      -- with its "/" at the end, or the page's own links would be wrong
      to = request~target
      parse var to to "?" query
      to = "/"to~strip("L", "/")"/"
      if query \== "" then to ||= "?"query
      return .HTTPResponse~redirect(to, 301)
    end
    name ||= separator"index.html"
    if SysIsFileLink(name) | \SysIsFile(name) then return .nil
  end
  else if segments[segments~items] == "" then return .nil
  type = "application/octet-stream"
  extension = name~substr(name~lastPos(".") + 1)~lower
  if types~hasIndex(extension) then type = types[extension]
  return .HTTPFile~new(name, type)

/* ---- the handlers' activities ---- */

-- A request that is whole: now, or when another handler ends.
::method launch package unguarded
  expose activities
  use arg c
  if activities == 0 then c~serve
  else if self~enter(c) then c~start("work")
::method enter private
  expose running waiting activities
  use arg c
  if running >= activities then do
    waiting~queue(c)
    return .false
  end
  running += 1
  return .true
-- The next that waits; .nil: none, and the activity ends.
::method next package
  expose running waiting
  if \waiting~isEmpty then return waiting~pull
  running -= 1
  return .nil

-- One that has more to do, but others wait: after them. .false: nobody waits.
::method afterOthers package
  expose waiting
  use arg c
  if waiting~isEmpty then return .false
  waiting~queue(c)
  return .true

/* ---- what it says ---- */

-- What a programmer would look for in vain.
::method explain package unguarded
  use arg text
  .error~lineOut("HTTPServer:" text)
::method told package unguarded
  expose log
  use arg address, what, status, bytes, since
  if log == .nil then return
  now = .DateTime~new
  log~lineOut(now~isoDate~left(19)~translate(" ", "T") address visible(what) status bytes -
              format((time("F") - since) / 1000, , 0)"ms")
-- A handler's condition, as the interpreter would show it.
::method complain package unguarded
  use arg where, c
  lines = .array~new
  lines~append("HTTPServer:" visible(where))
  if c~traceback \== .nil then do t over c~traceback
    lines~append(t)
  end
  if c~condition == "SYNTAX" then do
    lines~append("Error" c~rc "running" c~program "line" c~position":" c~errorText)
    lines~append("Error" c~code":" c~message)
  end
  else lines~append(c~condition":" c~description)
  .error~lineOut(lines~toString)

-- What the loop tells of the server's own sockets and of its timer: a loop's
-- messages must be public, and these are not for programs.
::class HTTPFront
::method init
  expose server
  use arg server
::method came unguarded
  expose server
  use arg socket
  server~came(socket)
::method sweep unguarded
  expose server
  server~sweep
-- accept failed: a client that left, or too many open files (then the loop waits
-- a little).
::method errorRaised unguarded
  expose server
  use arg socket, loop, c
  if c~condition == "SYNTAX" then server~complain("error in httpserver.cls", c)

/*============================================================================*/
/* HTTPRequest: what a client asks                                            */
/*============================================================================*/
::class HTTPRequest public
::method init
  expose method target version headers body secure host socket remoteAddress wrong query form
  use arg method, target, version, headers, host, secure, socket, remoteAddress
  body = ""; wrong = .nil; query = .nil; form = .nil
/** Its method, in the client's own case: "GET". */
::attribute method get
/** The path, decoded: /a b for /a%20b. */
::method path
  use strict arg
  segments = self~segments
  if segments == .nil then return ""
  return "/"segments~toString("L", "/")
-- As they came.
::attribute host package get
::attribute target package get
-- What is between the "/", each decoded; .nil if it cannot be.
::method segments package
  expose target
  if target == "*" then return .array~of("*")
  parse var target path "?"
  segments = .array~new
  do s over path~substr(2)~makeArray("/")
    if s~pos("%") > 0 then do
      s = decoded(s)
      if s == .nil then return .nil
      if s~pos("00"x) > 0 then return .nil
    end
    segments~append(s)
  end
  if path~right(1) == "/" then segments~append("")
  return segments
/** The whole URL, a .URL. */
::method url
  expose target host secure
  use strict arg
  scheme = "http"
  if secure then scheme = "https"
  if target == "*" then return .URL~new(scheme"://"host)
  do
    return .URL~new(scheme"://"host || target)
  catch c = syntax                             -- what .URL refuses and clients send: a "%" alone, "|"...
    if c~code == 4.1 then raise halt
  end
  parts = target~makeArray("%")
  if target~right(1) == "%" then parts~append("")
  text = .URL~encode(parts[1], "/?:@!$&'()*+,;=")
  do part over parts~section(2)
    if part~length > 1, part~left(2)~verify("0123456789abcdefABCDEF") == 0 then
      text ||= "%" || part~left(2) || .URL~encode(part~substr(3), "/?:@!$&'()*+,;=")
    else text ||= "%25" || .URL~encode(part, "/?:@!$&'()*+,;=")
  end
  return .URL~new(scheme"://"host || text)
::attribute version get
::attribute headers get
/** The bytes that came after the head. */
::attribute body get
::attribute body set package
::attribute remoteAddress get
/** The connection, for what is not here (peerCertificate, for instance). */
::attribute socket get
::method string
  expose method target
  return method target
/** The fields of the URL's query, and of a body that is a form: of one that
    is there more than once, the first; of one that is not there, "". */
::method query
  expose query target
  use strict arg
  if query == .nil then do
    parse var target "?" text
    query = .HTTPFields~new(text)
  end
  return query
::method form
  expose form body
  use strict arg
  if form == .nil then
    if self~contentType == "application/x-www-form-urlencoded" then form = .HTTPFields~new(body)
    else form = .HTTPFields~new("")
  return form
/** all(name): an Array of every value of a field, the query's first. */
::method all
  use strict arg name
  return self~query~every(name)~~appendAll(self~form~every(name))
/** The body, read with json.cls. Not JSON: the client gets a 400, unless the
    handler traps USER HTTPError. */
::method json
  expose body wrong method target
  use strict arg
  text = body
  if text~startsWith("EFBBBF"x) then text = text~substr(4)
  do
    value = .context~package~loadPackage("json.cls")~findClass("JSON")~fromJSON(text)
  catch c = syntax
    if c~code == 4.1 then raise halt
    wrong = .HTTPFailure~new("json", "the body of the request is not JSON", method, target, .nil, .true, .nil)
    throw user HTTPError description (wrong~text) additional (wrong)
  end
  return value
::attribute wrong package get
::method contentType
  expose headers
  use strict arg
  return .HTTPResponse~new(200, "", headers)~contentType
::method charset
  expose headers
  use strict arg
  return .HTTPResponse~new(200, "", headers)~charset
/** The cookies, a StringTable. */
::method cookies
  expose headers
  use strict arg
  found = .stringTable~new
  do line over headers~all("Cookie")
    do pair over line~makeArray(";")
      parse var pair name "=" value
      name = name~strip; value = value~strip
      if name == "" | pair~pos("=") == 0 then iterate
      if value~length > 1, value~left(1) == '"', value~right(1) == '"' then value = value~substr(2, value~length - 2)
      if \found~hasIndex(name) then found[name] = value
    end
  end
  return found

-- The fields of a query or of a form.
::class HTTPFields subclass StringTable
::method init
  expose many
  use arg text
  self~init:super
  many = .stringTable~new
  do pair over text~makeArray("&")
    if pair == "" then iterate
    parse var pair name "=" value
    name = plain(name); value = plain(value)
    if \self~hasIndex(name) then self[name] = value
    if \many~hasIndex(name) then many[name] = .array~new
    many[name]~append(value)
  end
::method "[]"
  use strict arg name
  if self~hasIndex(name) then return self~"[]":super(name)
  return ""
::method at
  forward message("[]")
::method every package
  expose many
  use arg name
  if many~hasIndex(name) then return many[name]~copy
  return .array~new

/*============================================================================*/
/* HTTPConnection: a client                                                   */
/*============================================================================*/
/* stage: "head", a request is to come, or is coming; "body" (left, the bytes
   still to come); "chunks" (part, what of them); "busy", its handler runs;
   "sending", its answer goes; "drain", the last answer has gone, and what
   still comes is thrown away for a moment: closed at once, the system would
   reset the connection, and the client might lose the answer; "over".       */
::class HTTPConnection
::method init
  expose server s loop stage buffer request body left part paused ended keep began since address source going
  use arg server, s, loop
  stage = "head"; buffer = ""; request = .nil; body = .nil; left = 0; part = ""
  paused = .false; ended = .false; keep = .true; source = .nil
  going = .false
  began = .nil                                 -- when the request's first byte came
  since = time("F")                            -- when something last happened
  address = "-"
  if \s~isA(.UnixSocket) then address = s~remoteAddress

-- Something to read.
::method arrived
  expose s loop stage buffer paused began since
  got = ""
  do
    got = s~read(65536)
  catch notready
  end
  if got == "" then return                     -- (its end comes to connectionEnded)
  select
    when stage == "drain" | stage == "over" then return
    when stage == "busy" | stage == "sending" then do
      buffer ||= got
      if buffer~length > 131072 then do        -- it asks faster than it is answered
        paused = .true
        loop~remove(s, "Read")
      end
      return
    end
    otherwise
      buffer ||= got
      self~go
  end

-- The client sends no more. Its answer, if there is one to come, still goes.
::method connectionEnded
  expose s loop stage ended buffer
  ended = .true
  if stage == "busy" then return
  if stage == "sending" then do
    if s~state \== "READY" & s~description~pos("EOF") == 0 then self~over
    else loop~add(s, self, "takes", "Write")
    return
  end
  self~over

::method errorRaised
  expose server
  use arg socket, loop, c
  if c~condition == "SYNTAX" then server~complain("error in httpserver.cls", c)
  self~over

-- The end, whatever it was.
::method over
  expose server s loop stage source request
  use arg how = "drop"
  if stage == "over" then return .false
  stage = "over"
  if source \== .nil then source~close
  source = .nil; request = .nil
  loop~remove(s)
  if how == "close" then loop~close(s)
  else s~abort
  server~gone(self)
  return .false
::method drop
  self~over

-- The server's timer: has it taken too long?
::method late
  expose server stage began since
  use arg now
  quiet = (now - since) / 1000000
  select
    when stage == "busy" | stage == "over" then return
    when stage == "drain" then
      if quiet > 2 then self~over("close")
    when stage == "sending" then
      if quiet > server~timeout then self~over
    when began == .nil then
      if quiet > server~idle then self~over("close")
    when (now - began) / 1000000 > server~timeout then self~refuse(408)
    otherwise nop
  end

/* ---- reading a request ---- */

-- As far as what has come allows.
::method go
  expose stage buffer began going
  going = .true
  do until \more
    if began == .nil, buffer \== "" then began = time("F")
    select
      when stage == "head" then more = self~readHead
      when stage == "body" then more = self~readBody
      when stage == "chunks" then more = self~readChunks
      otherwise more = .false
    end
  end
  going = .false

::method readHead
  expose server s loop stage buffer request body left part keep address
  -- (an empty line or two before it: RFC 9112, 2.2)
  do while buffer \== "", "0D0A"x~pos(buffer~left(1)) > 0
    buffer = buffer~strip("L", "0A"x)
    if buffer~left(2) == "0D0A"x then buffer = buffer~substr(3)
    else if buffer~left(1) == "0D"x then
      if buffer~length > 1 then return self~refuse(400)
      else return .false
  end
  a = buffer~pos("0A0D0A"x); b = buffer~pos("0A0A"x)
  if a == 0 | b > 0 & b < a then end = b
  else end = a
  if end == 0 | end > 65536 then do
    if buffer~length <= 65536 then return .false
    if buffer~left(65536)~pos("0A"x) == 0 then return self~refuse(414)
    return self~refuse(431)
  end
  head = buffer~left(end - 1)
  buffer = buffer~substr(end + 2 + (end == a))
  lines = head~makeArray("0A"x)
  do i = 1 to lines~items
    if lines[i]~right(1) == "0D"x then lines[i] = lines[i]~left(lines[i]~length - 1)
  end
  line = lines[1]
  parse var line method " " target " " version
  if \isToken(method) | target == "" | target~verify(xrange("00"x, "20"x) || "7F"x, "M") > 0 then return self~refuse(400, line)
  select
    when version == "HTTP/1.1" then keep = .true
    when version == "HTTP/1.0" then keep = .false
    when version~left(5) == "HTTP/", version~length == 8 then return self~refuse(505, line)
    otherwise return self~refuse(400, line)
  end
  headers = .HTTPHeaders~new
  do i = 2 to lines~items
    parse value lines[i] with name ":" value
    if lines[i]~pos(":") == 0 | \isToken(name) | value~verify(xrange("00"x, "08"x) || xrange("0A"x, "1F"x) || "7F"x, "M") > 0 then
      return self~refuse(400, line)
    headers~add(name, value)
  end
  -- who it is for
  names = headers~all("Host")
  if names~items > 1 | names~isEmpty & version == "HTTP/1.1" then return self~refuse(400, line)
  host = ""
  if \names~isEmpty then host = names[1]
  if target~left(1) \== "/", target \== "*" then do
    if \target~caselessStartsWith("http://"), \target~caselessStartsWith("https://") then return self~refuse(400, line)
    parse var target "://" host "/" rest
    target = "/"rest
  end
  if target == "*", method \== "OPTIONS" then return self~refuse(400, line)
  if host~verify("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_:[]%") > 0 then return self~refuse(400, line)
  if \self~forUs(host) then return self~refuse(421, line)
  if \self~fromUs(method, headers) then return self~refuse(403, line)
  connection = list(headers, "Connection")
  if connection~hasItem("close") then keep = .false
  else if connection~hasItem("keep-alive") then keep = .true
  if host == "" then host = "localhost"
  request = .HTTPRequest~new(method, target, version~substr(6), headers, host, s~secure, s, address)
  -- its body (RFC 9112, 6.3)
  lengths = headers~all("Content-Length")
  coding = headers["Transfer-Encoding"]
  expects = .false
  if headers~hasIndex("Expect") then
    if headers["Expect"]~caselessEquals("100-continue") then expects = .true
    else return self~refuse(417, line)
  if coding \== .nil then do
    if \lengths~isEmpty | version == "HTTP/1.0" then return self~refuse(400, line)
    if \coding~caselessEquals("chunked") then return self~refuse(501, line)
    body = .mutableBuffer~new
    stage = "chunks"; part = "size"
  end
  else if \lengths~isEmpty then do
    n = lengths[1]
    if lengths~items > 1 | n == "" | n~verify("0123456789") > 0 | n~length > 17 then return self~refuse(400, line)
    left = n + 0
    if left > server~maxBody then return self~refuse(413, line)
    body = .mutableBuffer~new
    stage = "body"
  end
  else return self~whole("")
  if expects, buffer == "" then loop~send(s, "HTTP/1.1 100 Continue" || "0D0A0D0A"x)
  return .true

-- While the server listens on this machine only, a name that is not this
-- machine's is another's that has been made to point here, to let a page of
-- its own read what is here (DNS rebinding).
::method forUs
  expose server
  use arg host
  if \server~local | host == "" then return .true
  name = bare(host)
  if isLocalName(name) then return .true
  do h over server~hosts
    if h~string~caselessEquals(name) then return .true
  end
  return .false
-- And a page of another site may send a form here, which changes something,
-- though it cannot read the answer: the browser says where it comes from.
::method fromUs
  expose server
  use arg method, headers
  if \server~local | wordPos(method, "GET HEAD OPTIONS") > 0 then return .true
  site = headers["Sec-Fetch-Site"]
  if site \== .nil then return \site~caselessEquals("cross-site")
  origin = headers["Origin"]
  if origin == .nil then return .true
  parse var origin "://" name
  return name \== "" & self~forUs(name)

::method readBody
  expose buffer body left
  n = min(left, buffer~length)
  body~append(buffer~left(n))
  buffer = buffer~substr(n + 1)
  left -= n
  if left > 0 then return .false
  return self~whole(body~string)

::method readChunks
  expose server buffer body left part trailer
  do forever
    if part == "data" then do
      n = min(left, buffer~length)
      body~append(buffer~left(n))
      buffer = buffer~substr(n + 1)
      left -= n
      if left > 0 then return .false
      part = "end"
    end
    p = buffer~pos("0A"x)
    if p == 0 then do
      if buffer~length > 4096 then return self~refuse(400)
      return .false
    end
    line = buffer~left(p - 1)~strip("T", "0D"x)
    buffer = buffer~substr(p + 1)
    select
      when part == "end" then do
        if line \== "" then return self~refuse(400)
        part = "size"
      end
      when part == "size" then do
        parse var line size ";"
        size = size~strip("T", "2009"x)
        if size == "" | size~verify("0123456789abcdefABCDEF") > 0 | size~strip("L", "0")~length > 13 then return self~refuse(400)
        left = size~x2d
        if left == 0 then do
          part = "trailer"; trailer = 0
        end
        else part = "data"
        if body~length + left > server~maxBody then return self~refuse(413)
      end
      otherwise                                -- the trailer: not kept
        trailer += p
        if trailer > 65536 then return self~refuse(431)
        if line == "" then return self~whole(body~string)
    end
  end

-- A whole request: to its handler.
::method whole
  expose server stage request body found since
  use arg text
  request~body = text
  body = .nil
  stage = "busy"
  since = time("F")
  if request~method == "GET", list(request~headers, "Upgrade")~hasItem("websocket"), -
     list(request~headers, "Connection")~hasItem("upgrade") then do
    found = server~find(request, "=WEBSOCKET")
    if found~isA(.Array) then return self~switch(found)
  end
  found = server~find(request)
  if found~isA(.Array) then server~launch(self)
  else self~answer(found)
  return stage == "head"

-- A request for a WebSocket (RFC 6455, 4.2), to a path that has one.
::method switch
  expose server s loop stage buffer request ended address began since
  use arg found
  headers = request~headers
  if request~version \== "1.1" | request~body \== "" then return self~refuse(400, request~string)
  if headers["Sec-WebSocket-Version"] \== "13" then do
    r = statusPage(426)
    r~headers["Sec-WebSocket-Version"] = "13"; r~headers["Upgrade"] = "websocket"
    self~answer(r)
    return stage == "head"
  end
  key = headers["Sec-WebSocket-Key"]
  good = key \== .nil
  if good then good = key~length == 24 & key~right(2) == "==" & -
                      key~left(22)~verify(xrange("ALNUM")"+/") == 0
  if \good then return self~refuse(400, request~string)
  -- Browsers let any page open a WebSocket to any server, with the user's
  -- cookies, and read what comes: only who it says that it is can stop it.
  origin = headers["Origin"]
  if origin \== .nil, \self~fromHere(origin, request~host) then do
    text = "a page of" visible(origin) "was refused a WebSocket at" visible(request~path)
    if origin == "null" then text ||= ": a page opened from the disk; open it from this server (files, or on)"
    else text ||= ": it is not this server's (see hosts)"
    server~explain(text)
    return self~refuse(403, request~string)
  end
  route = found[1]; protocol = ""
  asked = headers["Sec-WebSocket-Protocol"]
  if asked \== .nil then do p over asked~space(0)~makeArray(",") until protocol \== ""
    if route~protocols~hasItem(p) then protocol = p
  end
  if ended then return self~over
  CRLF = "0D0A"x
  package = webSocketPackage()
  head = "HTTP/1.1 101 Switching Protocols" || CRLF"Upgrade: websocket" || CRLF"Connection: Upgrade" || -
         CRLF"Sec-WebSocket-Accept:" package~findRoutine("acceptOf")~call(key) || CRLF
  if protocol \== "" then head ||= "Sec-WebSocket-Protocol:" protocol || CRLF
  went = .false
  do
    loop~send(s, head || CRLF)
    went = .true
  catch notready
  end
  if \went then return self~over
  server~told(address, request~string, 101, 0, began)
  stage = "over"                               -- for this object
  loop~remove(s)
  ws = package~findClass("WebSocket")~over(s, buffer, protocol, server~maxBody)
  new = .HTTPSocket~new(server, route~handler, ws)
  ws~listen(loop, new)                         -- (tells nothing before this message ends)
  arguments = .array~of(ws)~~appendAll(found[2])
  request = .nil; buffer = ""
  if server~becomes(self, new) then new~event("opened", arguments)
  else new~drop                                -- the server was closed meanwhile
  return .false

-- Whether a page's origin is this server: its name, or one in hosts.
::method fromHere
  expose server
  use arg origin, host
  do h over server~hosts
    if h~string~caselessEquals(origin) then return .true
  end
  parse var origin "://" name
  if name == "" then return .false
  name = bare(name)
  if name == bare(host) | server~local & isLocalName(name) & isLocalName(bare(host)) then return .true
  do h over server~hosts
    if h~string~caselessEquals(name) then return .true
  end
  return .false

-- A request that is none, or that is not for here.
::method refuse
  expose stage keep request
  use arg status, line = ""
  stage = "busy"
  keep = .false
  request = .nil
  parse var line line " HTTP/"
  self~answer(statusPage(status), line)
  return .false

/* ---- its handler ---- */

-- An activity: this request, and then those that wait for one.
::method work unguarded
  expose server
  c = self
  do while c \== .nil
    c~serve
    c = server~next
  end
::method serve unguarded
  expose server stage request found
  if stage == "over" then return               -- the client left while this waited
  r = .nil
  do
    route = found[1]
    r = asResponse(route~call(found[2]))
  catch c = any
    if c~condition == "HALT", server~activities == 0 then throw propagate
    if c~condition == "SYNTAX" then if c~code == 4.1, server~activities == 0 then raise halt
    if request \== .nil, request~wrong \== .nil, c~additional == request~wrong then r = statusPage(400)
    else do
      r = statusPage(500)
      server~complain(request, c)
    end
  end
  self~answer(r)

/* ---- its answer ---- */

::method answer
  expose server s loop stage request keep began since address source ended status bytes line
  use arg r, line = ""
  if stage \== "busy" then return              -- dropped meanwhile
  stage = "sending"; since = time("F")
  method = "GET"; version = "1.1"
  if request \== .nil then do
    method = request~method; version = request~version
    line = request~string
  end
  text = ""; source = .nil
  if r~isA(.HTTPFile) then do
    r = r~answer(request)
    if r~isA(.Array) then do
      source = r[2]; r = r[1]
    end
  end
  headers = r~headers
  status = r~status
  if source == .nil then do
    text = r~body
    size = text~length
  end
  else size = source~size
  if list(headers, "Connection")~hasItem("close") | ended then keep = .false
  CRLF = "0D0A"x
  head = .mutableBuffer~new("HTTP/1.1" status r~reason || CRLF"Date:" httpDate() || CRLF)
  do with index name item value over headers
    if wordPos(name~lower, "content-length transfer-encoding connection date") == 0 then
      head~append(name, ": ", value, CRLF)
  end
  if status == 204 | status == 304 then do
    size = 0; text = ""
  end
  else do
    if size > 0, \headers~hasIndex("Content-Type") then head~append("Content-Type: text/html; charset=utf-8", CRLF)
    head~append("Content-Length: ", size, CRLF)
  end
  if \keep then head~append("Connection: close", CRLF)
  else if version == "1.0" then head~append("Connection: keep-alive", CRLF)
  head~append(CRLF)
  bytes = size
  if method == "HEAD" then do
    text = ""; bytes = 0
    if source \== .nil then source~close
    source = .nil
  end
  if source == .nil, text~length > 262144 then source = .HTTPText~new(text)
  if source == .nil then self~put(head~string || text)
  else self~put(head~string)

-- Sends, and goes on when there is no more to send.
::method put
  expose s loop stage source since
  use arg text
  kept = .nil
  do
    kept = loop~send(s, text)
  catch notready
    kept = .nil
  end
  if kept == .nil then return self~over
  since = time("F")
  if kept == 0, source == .nil then self~sent
  else loop~add(s, self, "takes", "Write")
-- The client takes more.
::method takes
  expose s loop stage source
  if stage \== "sending" then do
    loop~remove(s, "Write")
    return
  end
  text = ""
  if source \== .nil then do
    text = source~next
    if text == .nil then return self~over      -- the file is not what it was
    if source~isEmpty then do
      source~close
      source = .nil
    end
  end
  kept = .nil
  do
    kept = loop~send(s, text)
  catch notready
    kept = .nil
  end
  if kept == .nil then return self~over
  self~moved(kept)
  if kept == 0, source == .nil then do
    loop~remove(s, "Write")
    self~sent
  end
-- Something went, if less is kept, or there was something new to send.
::method moved
  expose since before
  use arg kept
  if \var("before") then before = -1
  if kept \== before then since = time("F")
  before = kept

-- The answer has gone: another request, or the end.
::method sent
  expose server s loop stage request keep began since address paused ended buffer going status bytes line
  if began == .nil then began = since
  server~told(address, line, status, bytes, began)
  request = .nil; began = .nil; since = time("F")
  if \keep | ended then do
    if ended then return self~over("close")
    stage = "drain"
    buffer = ""
    do
      s~shutdownOutput
    catch notready
    catch user SocketError
    end
    if paused then loop~add(s, self, "arrived")
    return
  end
  stage = "head"
  if paused then do
    paused = .false
    loop~add(s, self, "arrived")
  end
  if buffer \== "", \going then self~go        -- (going: it goes on by itself)

/*============================================================================*/
/* HTTPSocket: a WebSocket of the server's                                    */
/*============================================================================*/
/* What its WebSocket tells, in the loop's activity, waits in events for the
   program's handler: an Array with the message's name and its arguments. busy:
   they are being handed over, by an activity or by one that is to come. So a
   client's messages come in order, one at a time.                            */
::class HTTPSocket
::method init
  expose server handler ws events busy size paused
  use arg server, handler, ws
  events = .queue~new; busy = .false; size = 0; paused = .false
::method received unguarded
  use arg ws, message, binary
  self~event("received", .array~of(ws, message, binary), message~length)
::method closed unguarded
  expose server
  use arg ws
  if \self~first then return
  self~event("closed", .array~of(ws))
  server~gone(self)
::method first
  expose over
  if var("over") then return .false
  over = .true
  return .true
-- The loop's: an error of ours.
::method errorRaised unguarded
  expose server
  use arg ws, loop, c
  server~complain("error in websocket.cls", c)
  ws~dismiss(1011)
  self~closed(ws)

::method event unguarded
  expose server
  use arg name, arguments, length = 0
  if self~add(name, arguments, length) then server~launch(self)
::method add
  expose events busy size paused ws
  use arg name, arguments, length
  events~queue(.array~of(name, arguments, length))
  size += length
  if \paused, size > 1048576, events~items > 1 then do      -- the handler is behind
    paused = .true
    ws~pause
  end
  if busy then return .false
  busy = .true
  return .true
-- The next; .nil: none, and nobody hands over.
::method next
  expose events busy size paused ws
  if events~isEmpty then do
    busy = .false
    return .nil
  end
  e = events~pull
  size -= e[3]
  if paused, size < 262144 then do
    paused = .false
    ws~resume
  end
  return e

-- An activity of the server's (or its loop): as with a request.
::method work unguarded
  expose server
  c = self
  do while c \== .nil
    c~serve
    c = server~next
  end
::method serve unguarded
  expose server handler ws
  do forever
    e = self~next
    if e == .nil then return
    if e[1] == "received" | handler~hasMethod(e[1]) then do
      do
        handler~sendWith(e[1], e[2])
      catch c = any
        if c~condition == "HALT", server~activities == 0 then throw propagate
        if c~condition == "SYNTAX" then if c~code == 4.1, server~activities == 0 then raise halt
        server~complain("WebSocket," e[1], c)
        ws~close(1011)
      end
    end
    if server~afterOthers(self) then return
  end

-- The server's timer, and its end.
::method late unguarded
  return
::method drop unguarded
  expose ws
  ws~dismiss(1001)
  self~closed(ws)                              -- the loop may run no more

/*============================================================================*/
/* A route, a file, a long text                                               */
/*============================================================================*/
::class HTTPRoute
::method init
  expose handler message
  use arg handler, message
-- What the handler returns; .nil if it returns nothing.
::method call unguarded
  expose handler message
  use arg arguments
  drop result
  if message == .nil then handler~callWith(arguments)
  else handler~sendWith(message, arguments)
  if var("RESULT") then return result
  return .nil

-- Of webSocket.
::class HTTPSocketRoute
::method init
  expose handler protocols
  use arg handler, protocols
::attribute handler get
::attribute protocols get

-- A file to send.
::class HTTPFile
::method init
  expose name type
  use arg name, type
-- An HTTPResponse, with a source for its body, or without one: 304, 404.
::method answer
  expose name type
  use arg request
  changed = .File~new(name)~lastModified
  source = .HTTPSource~new(name)
  if changed == .nil | \source~opened then return statusPage(404)
  r = .HTTPResponse~new(200)
  date = httpDate(changed~toUtcTime)
  r~headers["Last-Modified"] = date
  if request~headers["If-Modified-Since"] == date then do
    source~close
    r = .HTTPResponse~new(304)
    r~headers["Last-Modified"] = date
    return r
  end
  r~headers["Content-Type"] = type
  return .array~of(r, source)

-- A body that goes piece by piece: of a file,
::class HTTPSource
::method init
  expose file size left opened
  use arg name
  file = .stream~new(name)
  opened = file~open("read shared") == "READY:"
  size = 0
  if opened then size = file~chars
  left = size
::attribute size get
::attribute opened get
::method isEmpty
  expose left
  return left == 0
-- .nil if the file has less than it had.
::method next
  expose file left
  n = min(left, 262144)
  if n == 0 then return ""
  text = ""
  do
    text = file~charIn(, n)
  catch notready
  end
  if text~length < n then return .nil
  left -= n
  return text
::method close
  expose file
  file~close
-- or of a string.
::class HTTPText
::method init
  expose text at
  use arg text
  at = 1
::attribute size
::method isEmpty
  expose text at
  return at > text~length
::method next
  expose text at
  piece = text~substr(at, min(262144, text~length - at + 1))
  at += piece~length
  return piece
::method close
  return

/*============================================================================*/
/* Routines                                                                   */
/*============================================================================*/
::routine listenOn
  use arg port, options, address
  if options == .nil then return .TCPServerSocket~new(port, address)
  return .TLSServerSocket~new(port, options, address)

-- websocket.cls, from the first time that it is needed.
::routine webSocketPackage
  return .context~package~loadPackage("websocket.cls")

-- What a handler returned, as an answer.
::routine asResponse
  use arg value
  if value == .nil then return .HTTPResponse~new(204)
  if value~isA(.HTTPResponse) then return value
  if value~isA(.HTTPBody) then return .HTTPResponse~new(200, value)
  if value~isA(.String), value~length == 3, value~datatype("W"), value >= 200, value <= 599 then return statusPage(value)
  return .HTTPResponse~new(200, value)

-- A short page with the name of a status.
::routine statusPage
  use arg status
  r = .HTTPResponse~new(status)
  if wordPos(status, "204 304") > 0 then return r
  title = (status r~reason)~strip
  return .HTTPResponse~new(status, "<!DOCTYPE html><title>"title"</title><h1>"title"</h1>")

-- The values of a path's {} in the segments of a request; .nil: it is another path.
::routine matched
  use arg pattern, segments
  n = pattern~items
  rest = .false
  if n > 0 then rest = pattern[n]~right(2) == "*}"
  if rest then do
    if segments~items < n then return .nil
  end
  else if segments~items \== n then return .nil
  values = .array~new
  do i = 1 to n
    if pattern[i]~left(1) \== "{" then do
      if pattern[i] \== segments[i] then return .nil
    end
    else if rest & i == n then values~append(segments~section(i)~toString("L", "/"))
    else do
      if segments[i] == "" then return .nil
      values~append(segments[i])
    end
  end
  return values

-- Whether a file with this name may be shown.
::routine isShown
  use arg name
  if name~left(1) == "." | name~pos("/") > 0 | name~verify(xrange("00"x, "1F"x), "M") > 0 then return .false
  if .File~separator == "/" then return .true
  -- Windows: what is no name there, or another name of something else
  if name~verify('\:*?"<>|', "M") > 0 | name~right(1) == "." | name~right(1) == " " then return .false
  if name~pos("~") > 0 then return .false      -- GIT~1 is .git
  parse upper var name first "."
  first = first~strip
  if wordPos(first, "CON PRN AUX NUL CONIN$ CONOUT$ CLOCK$") > 0 then return .false
  return \(first~length == 4 & wordPos(first~left(3), "COM LPT") > 0)

::routine isLoopback
  use arg address
  return address~startsWith("127.") | address == "::1" | address~caselessStartsWith("::ffff:127.")
-- A host without its port, and without the [ ] of IPv6.
::routine bare
  use arg host
  if host~left(1) == "[" then parse var host "[" name "]"
  else parse var host name ":"
  return name~strip("T", ".")~lower
::routine isLocalName
  use arg name
  return name == "localhost" | name~endsWith(".localhost") | name == "::1" | -
         name~startsWith("127.") & name~verify("0123456789.") == 0

-- The items of a header field that is a list, in lowercase.
::routine list
  use arg headers, name
  value = headers[name]
  if value == .nil then return .array~new
  return value~space(0)~lower~makeArray(",")

-- "%XX" as the bytes; .nil if it is wrong.
::routine decoded
  use arg text
  do
    text = .URL~decode(text)
  catch syntax
    return .nil
  end
  return text
-- A name or a value of a form; what is wrong, as it is.
::routine plain
  use arg text
  text = text~translate(" ", "+")
  if text~pos("%") == 0 then return text
  out = decoded(text)
  if out == .nil then return text
  return out

-- Sat, 02 Jan 2027 10:00:00 GMT
::routine httpDate
  use arg when = .nil
  now = .nil
  if when == .nil then do                      -- now: made once each second
    now = time("F") % 1000000
    made = .context~package~local~httpNow
    if made \== .nil then if made[1] == now then return made[2]
    when = .DateTime~new~toUtcTime
  end

  text = word("Mon Tue Wed Thu Fri Sat Sun", when~weekDay)"," when~day~right(2, 0) -
         word("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", when~month) when~year~right(4, 0) when~isoDate~substr(12, 8) "GMT"
  if now \== .nil then .context~package~local~httpNow = .array~of(now, text)
  return text

-- As http.cls's, which are its own.
::routine isToken
  use arg text
  return text \== "" & text~verify("!#$%&'*+-.^_`|~0123456789" || xrange("ALPHA")) == 0
::routine visible
  use arg text
  text = text~string
  if text~length > 200 then text = text~left(200)"..."
  return text~translate("?"~copies(33), xrange("00"x, "1F"x) || "7F"x)
::routine secondsOf
  use arg name, value
  if \value~datatype("N") | value <= 0 then
    raise syntax 88.917 array(name, "must be a number of seconds above 0; found" value~string)
  return value + 0
::routine wholeOf
  use arg name, value
  if \value~datatype("W") | value < 0 then
    raise syntax 88.917 array(name, "must be 0 or a positive whole number; found" value~string)
  return value + 0

::requires "http.cls"
::options digits 18

::resource types
text/html;charset=utf-8 html htm
text/css;charset=utf-8 css
text/javascript;charset=utf-8 js mjs
text/plain;charset=utf-8 txt md rex cls log
text/csv;charset=utf-8 csv
application/json json map
application/xml xml
application/pdf pdf
application/wasm wasm
application/zip zip
application/gzip gz
image/png png
image/jpeg jpg jpeg
image/gif gif
image/webp webp
image/avif avif
image/svg+xml svg
image/x-icon ico
font/woff woff
font/woff2 woff2
font/ttf ttf
audio/mpeg mp3
audio/wav wav
audio/ogg ogg
video/mp4 mp4
video/webm webm
::END
