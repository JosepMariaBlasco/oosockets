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


/* websocket.cls: WebSocket (RFC 6455) for ooRexx, on http.cls.

   ws = .WebSocket~new("wss://example.org/prices")        -- a client
   ws~send("IBM")
   do forever
     text = ws~receive
     if text == .nil then leave                           -- the other side closed
     say text
   end

   In a server (httpserver.cls): server~webSocket("/chat", .Chat~new), where
   Chat has the methods received(ws, text, binary) and, if it wants them,
   opened(ws, request) and closed(ws).

   That the connection is lost, or never made, is the condition USER
   WebSocketError, thrown; its ADDITIONAL, a WebSocketFailure, says why. SYNTAX
   conditions are the program's own mistakes.

   How it works. What comes goes through parse, which knows the frames, puts
   the messages in inbox, and what is to be answered at once (a pong, a
   goodbye) in urgent. Two ways to get there: receive, in the program's
   activity, which waits; and, after listen, a SocketLoop, which waits for
   nobody. Writing: in the first way one activity at a time (writing), and who
   has a pong to send while another writes leaves it to that one; in the second,
   SocketLoop~send, which never waits.

   A HALT may come after any clause. Whose turn it is to read or to write is
   kept as an object of that one's (me), so that it can be given back in FINALLY
   and at the HALT label, whether it had been taken or not. And a HALT as bytes
   are taken from the socket (taking), or as a frame is written, leaves nobody
   knowing where the next begins: the connection is cut. Waiting is neither.

   Locks: the guarded methods here are short. They may call the loop's, never
   the other way round, and never a handler's or one that waits for the peer.

   Not here: compression, and messages in pieces for the program.             */

/*============================================================================*/
/* WebSocket                                                                  */
/*============================================================================*/
::class WebSocket public

/** new(url [, headers [, http]]): connects. url: ws:// or wss://, a string or
    a URL; headers, as HTTP~get's: a logon, or the subprotocols that the
    program knows (Sec-WebSocket-Protocol); http, an HTTP whose settings are
    used (proxy, tls, timeout, headers). */
::method init
  expose s
  signal on halt name halted
  use strict arg url, headers = .nil, http = .nil
  if url~isA(.WebSocketStart) then do          -- httpserver.cls's
    self~begin(url~socket, .true, url~rest, url~protocol)
    self~maxMessage = url~maxMessage
    return
  end
  u = .URL~new(url)
  if wordPos(u~scheme, "ws wss") == 0 then
    raise syntax 88.917 array("url", 'must begin with "ws://" or "wss://"; found' shown(u))
  if http == .nil then http = .HTTP~new
  else if \http~isA(.HTTP) then
    raise syntax 88.914 array("http", "HTTP")
  key = .Network~randomBytes(16)~encodeBase64
  mine = .HTTPHeaders~new
  mine["Sec-WebSocket-Key"] = key
  mine["Sec-WebSocket-Version"] = 13
  host = u~host
  do
    up = http~upgrade("http"u~string~substr(3), "websocket", headers, mine)
  catch c = syntax
    if c~code == 4.1 then signal halted
    throw propagate
  catch c = user HTTPError
    f = c~additional
    call throwWebSocket f~kind, f~text, f~response, f~cause
  end
  r = up[1]
  if r~status \== 101 then
    call throwWebSocket "status", host "did not open the WebSocket:" (r~status r~reason)~strip, r, .nil
  s = up[2]
  wrong = ""
  offered = list(up[4], "Sec-WebSocket-Protocol")
  chosen = r~headers["Sec-WebSocket-Protocol"]
  select
    when \list(r~headers, "Upgrade", .true)~hasItem("websocket") | \list(r~headers, "Connection", .true)~hasItem("upgrade") then
      wrong = "changed to another protocol"
    when r~headers["Sec-WebSocket-Accept"] \== acceptOf(key) then wrong = "did not answer as a WebSocket server"
    when r~headers~hasIndex("Sec-WebSocket-Extensions") then wrong = "chose an extension that nobody offered"
    when chosen \== .nil, \offered~hasItem(chosen) then wrong = "chose a subprotocol that nobody offered:" visible(chosen)
    otherwise nop
  end
  if wrong \== "" then do
    s~abort
    call throwWebSocket "protocol", host wrong, r, .nil
  end
  if chosen == .nil then chosen = ""
  self~begin(s, .false, up[3], chosen)
  s~writeTimeout = http~timeout
  return
halted:
  if var("s") then s~abort
  raise propagate

-- On a connection that is open already: httpserver.cls's. (Public because that
-- is another package; not for programs.)
::method over class
  use strict arg socket, rest, protocol, maxMessage
  return self~new(.WebSocketStart~new(socket, rest, protocol, maxMessage))

::method begin private
  expose s server buffer opcode fin mask left part whole kind inbox urgent isOver sentClose closing -
         closeCode closeReason failure heard pinged looked loop handler front timer paused drains -
         reading writing maxMessage heartbeat binary protocol told address unseen taking
  use arg s, server, rest, protocol
  left = -1; part = .nil; whole = .nil; kind = ""
  inbox = .queue~new; urgent = .queue~new
  isOver = .false; sentClose = .false; closing = .nil
  closeCode = .nil; closeReason = ""; failure = .nil
  heard = time("F"); pinged = .nil; looked = .false
  loop = .nil; handler = .nil; front = .nil; timer = .nil; paused = .false; drains = .false; told = .false
  reading = .nil; writing = .nil; taking = .false
  maxMessage = 10485760; heartbeat = 30; binary = .false
  address = ""
  if \s~isA(.UnixSocket) then address = s~remoteAddress
  -- what came with the answer: looked at in the first receive, or by the loop;
  -- the program may want another maxMessage first
  buffer = rest; unseen = rest \== ""

/* ---- what a program uses ---- */

/** send(text): a text message, in UTF-8. .true: sent (not that it arrived);
    .false: the connection is over. */
::method send unguarded
  use strict arg text
  forward message("sending") array("81"x, text)
/** sendBinary(bytes): a binary message, as send. */
::method sendBinary unguarded
  use strict arg bytes
  forward message("sending") array("82"x, bytes)

/** receive([seconds]): the next message, a string. .nil: the connection has
    been closed. Waits for it, at most the seconds: then USER WebSocketError,
    kind "timeout", and receive may be called again. */
::method receive unguarded
  expose loop
  use strict arg seconds = .nil
  if seconds \== .nil then if \seconds~datatype("N") | seconds < 0 then
    raise syntax 88.917 array("seconds", "must be .nil or a number of seconds; found" seconds~string)
  if loop \== .nil then
    raise syntax 88.938 array("receive", "a WebSocket after listen", "the handler's method received")
  forward message("receiving") array(seconds)
/** Whether the last message that receive returned was binary. */
::attribute binary get unguarded

/** close([code [, reason]]): says goodbye, and closes. code: 1000, "normal"
    (the default), 1001 and others of RFC 6455, 7.4.1, or 3000 to 4999, the
    programs' own; reason: a text of 123 bytes at most. Waits for the other
    side's goodbye, 5 seconds at most; after listen, and where another
    activity is in receive, it does not wait. .false: it was over already. */
::method close unguarded
  use strict arg code = 1000, reason = ""
  reason = reason~string
  if \code~datatype("W") then code = 0
  code += 0
  if \mayClose(code) then
    raise syntax 88.917 array("code", "must be 1000, another that RFC 6455 lets a program send, or from 3000 to 4999; found" arg(1)~string)
  if \isUTF8(reason) | reason~length > 123 then
    raise syntax 88.917 array("reason", "must be UTF-8, of 123 bytes at most; found" visible(reason))
  forward message("leaving") array(code, reason)

/** listen(loop, handler): from now on the messages come to handler, in the
    activity of the loop's run: received(ws, message, binary), and closed(ws),
    if it has one, at the end. */
::method listen
  expose s loop handler front reading inbox
  use strict arg newLoop, newHandler
  if \newLoop~isA(.SocketLoop) then
    raise syntax 88.914 array("loop", "SocketLoop")
  if \newHandler~hasMethod("received"), \newHandler~hasMethod("UNKNOWN") then
    raise syntax 97.1 array(newHandler, "RECEIVED")
  if loop \== .nil then
    raise syntax 88.938 array("listen", "a WebSocket that has a loop already", "the first")
  guard on when reading == .nil
  reading = self                               -- for ever
  loop = newLoop; handler = newHandler
  if handler~hasMethod("errorRaised") then front = .WebSocketFront2~new(self, handler)
  else front = .WebSocketFront~new(self)
  if \self~isGone then loop~add(s, front, "arrived")
  self~wakeIn(0)

/** .true until either side says goodbye, or the connection is lost. */
::method isOpen unguarded
  expose isOver sentClose
  use strict arg
  return \(isOver | sentClose)
/** Why it ended: the code and the text of the first goodbye, whoever said it.
    .nil: none yet; 1005: one without a code; 1006: lost, without a goodbye. */
::attribute closeCode get unguarded
::attribute closeReason get unguarded
/** The subprotocol that the server chose; "": none. */
::attribute protocol get unguarded
::method remoteAddress unguarded
  expose address
  use strict arg
  return address
/** The TCPSocket or TLSSocket below, for what is not here. */
::method socket unguarded
  expose s
  use strict arg
  return s
/** The bytes of the largest message that is accepted: 10 MB. */
::attribute maxMessage get unguarded
::attribute maxMessage set unguarded
  expose maxMessage
  use strict arg value
  if \value~datatype("W") | value < 0 then
    raise syntax 88.917 array("maxMessage", "must be 0 or a positive whole number; found" value~string)
  maxMessage = value + 0
/** The seconds of silence after which the other side is asked whether it is
    there, and those that it has to answer: 30. .nil: never asked. */
::attribute heartbeat get unguarded
::attribute heartbeat set
  expose heartbeat loop pinged
  use strict arg value
  if value \== .nil then do
    if \value~datatype("N") | value <= 0 then
      raise syntax 88.917 array("heartbeat", "must be .nil or a number of seconds above 0; found" value~string)
    value += 0
  end
  heartbeat = value; pinged = .nil
  if loop \== .nil then self~wakeIn(0)
::method string unguarded
  expose s
  return "WebSocket" s~string

/* ---- reading, in the program's activity ---- */

::method receiving private unguarded
  expose binary failure
  signal on halt name halted
  use arg seconds
  me = .object~new
  ends = .nil
  if seconds \== .nil then ends = time("F") + seconds * 1000000
  do
    self~enterReading(me)
    tried = .false
    do forever
      self~after
      m = self~next
      if m \== .nil then do
        binary = m[2]
        return m[1]
      end
      if self~isGone then do
        if failure == .nil then return .nil
        call throwWebSocket failure~kind, failure~text, .nil, failure~cause
      end
      wait = self~pulse
      if wait == .nil then iterate
      if ends \== .nil then do
        rest = (ends - time("F")) / 1000000
        if rest <= 0, tried then call throwWebSocket "timeout", "no message in" seconds "seconds", .nil, .nil
        wait = max(0, min(wait, rest))
      end
      self~readSome(wait)
      tried = .true
    end
  catch c = syntax
    if c~code == 4.1 then raise halt
    throw propagate
  finally
    self~leaveReading(me)
  end
halted:
  self~leaveReading(me)
  raise halt

::method enterReading private
  expose reading loop
  use arg me
  guard on when reading == .nil | loop \== .nil
  if loop \== .nil then
    raise syntax 88.938 array("receive", "a WebSocket after listen", "the handler's method received")
  reading = me
-- (A HALT as bytes were being taken: see the beginning.)
::method leaveReading private
  expose reading taking
  signal on halt name halted
  use arg me
  if reading == me, taking then self~cut("a HALT came as a message was being read", .nil)
  if reading == me then reading = .nil
  return
halted:
  if reading == me, taking then self~cut("a HALT came as a message was being read", .nil)
  if reading == me then reading = .nil
  raise propagate
::method tryReading private
  expose reading
  use arg me
  if reading \== .nil then return .false
  reading = me
  return .true

-- What has come, waiting for it at most some seconds.
::method readSome private unguarded
  expose s taking
  use arg wait
  if \s~readable(wait) then return
  s~readTimeout = 0.05                         -- (TLS: what came may be no data, or not all)
  taking = .true
  self~take
  taking = .false
::method take private unguarded
  expose s
  got = ""
  do
    got = s~read(65536)
  catch notready
    f = s~failure
    select
      when s~description~pos("EOF") > 0 then self~cut("the connection was closed without a goodbye", .nil)
      when f == .nil then nop                  -- (another activity wrote meanwhile: seen in the next)
      when f~kind == "TIMEOUT" then nop
      otherwise self~cut("the connection was lost ("f~text")", f)
    end
  end
  if got \== "" then self~parse(got)

-- After something has come: what is to be answered, and the end if it is that.
::method after private unguarded
  expose loop isOver unseen
  if unseen then do
    unseen = .false
    self~parse("")
  end
  if loop == .nil then self~tryUrgent
  else self~urgentNow
  if isOver then self~finish

-- The next message; .nil: none.
::method next private
  expose inbox
  if inbox~isEmpty then return .nil
  return inbox~pull
::method isGone private unguarded
  expose isOver
  return isOver

-- Is the other side there? Asks, or gives it up. Returns the seconds until this
-- is to be looked at again, at most 5 (a close from another activity gives
-- no sign here); .nil: something has changed.
::method pulse private
  expose heartbeat heard pinged looked sentClose closing paused urgent isOver
  if isOver then return .nil
  now = time("F")
  if sentClose then do
    wait = 5 - (now - closing) / 1000000
    if wait <= 0 then do
      self~cut("no goodbye came", .nil)
      return .nil
    end
    return max(wait, 0.01)
  end
  if heartbeat == .nil | paused then return 5
  if pinged == .nil then do
    wait = heartbeat - (now - heard) / 1000000
    if wait > 0 then return min(5, max(wait, 0.01))
    urgent~queue(.array~of("89"x, ""))
    pinged = now; looked = .false
    return .nil
  end
  wait = heartbeat - (now - pinged) / 1000000
  if wait > 0 then return min(5, max(wait, 0.01))
  if \looked then do                           -- its answer may have come, and nobody read it
    looked = .true
    return 0
  end
  self~cut("no sign of the other side in" (2 * heartbeat) "seconds", .nil)
  return .nil

/* ---- the frames (RFC 6455, 5) ---- */

-- left: the bytes of the frame's data still to come; -1: its head is to come.
-- part: its data, as they come; whole: the message's, of the frames before;
-- kind: "T" or "B", a message has begun; "": none.
::method parse private
  expose server buffer opcode fin mask left part whole kind isOver heard pinged looked maxMessage
  use arg got
  heard = time("F"); pinged = .nil; looked = .false
  if isOver then return
  buffer ||= got
  at = 1; n = buffer~length
  do until isOver
    if left < 0 then do
      if n - at < 1 then leave
      first = buffer~subChar(at)~c2d; second = buffer~subChar(at + 1)~c2d
      masked = second >= 128
      size = second // 128
      head = 2
      if size == 126 then head = 4
      else if size == 127 then head = 10
      opcode = first // 16; fin = first >= 128
      -- what is wrong is known by now
      select
        when first % 16 // 8 > 0 then wrong = "it uses an extension that nobody agreed on"
        when wordPos(opcode, "0 1 2 8 9 10") == 0 then wrong = "a frame of no known kind:" opcode
        when masked \== server then wrong = .array~of("it is masked", "it is not masked")[1 + server]
        when opcode >= 8 & (\fin | size > 125) then wrong = "a control frame that is too long, or in pieces"
        when opcode == 0 & kind == "" then wrong = "the rest of a message that had not begun"
        when (opcode == 1 | opcode == 2) & kind \== "" then wrong = "a message inside another"
        otherwise wrong = ""
      end
      if wrong \== "" then do
        self~fail(1002, "protocol", "what came is not WebSocket:" wrong)
        leave
      end
      more = head
      if masked then more += 4
      if n - at + 1 < more then leave
      if size == 126 then size = buffer~substr(at + 2, 2)~c2d
      else if size == 127 then size = buffer~substr(at + 2, 8)~c2d
      if masked then mask = buffer~substr(at + head, 4)
      else mask = ""
      at += more
      before = 0
      if opcode < 8, whole \== .nil then before = whole~length
      if opcode < 8, before + size > maxMessage then do
        self~fail(1009, "size", "a message is larger than" maxMessage "bytes")
        leave
      end
      left = size
      part = .nil
    end
    take = min(left, n - at + 1)
    if take < left then do                     -- not all of it: kept apart, or many small reads
      if take > 0 then do                      -- would copy what came before each time
        if part == .nil then part = .mutableBuffer~new(, min(left, 1048576))
        part~append(buffer~substr(at, take))
        left -= take
      end
      at = n + 1
      leave
    end
    data = buffer~substr(at, take)
    at += take
    if part \== .nil then data = part~append(data)~string
    part = .nil
    left = -1
    if mask \== "", data \== "" then data = masked(data, mask)
    self~frame(data)
  end
  if isOver then buffer = ""
  else buffer = buffer~substr(at)

-- A whole frame.
::method frame private
  expose opcode fin whole kind inbox urgent sentClose isOver closeCode closeReason
  use arg data
  select
    when opcode == 9 then do
      if \sentClose then urgent~queue(.array~of("8A"x, data))
      if urgent~items > 100 then urgent~pull   -- pings without end: the newest count
    end
    when opcode == 10 then nop
    when opcode == 8 then do
      code = 1005; reason = ""
      if data~length == 1 then return self~fail(1002, "protocol", "what came is not WebSocket: a goodbye with half a code")
      if data \== "" then do
        code = data~left(2)~c2d; reason = data~substr(3)
        if \mayClose(code) then return self~fail(1002, "protocol", "what came is not WebSocket: a goodbye with the code" code)
        if \isUTF8(reason) then return self~fail(1007, "protocol", "what came is not WebSocket: a goodbye that is not UTF-8")
      end
      if closeCode == .nil then do             -- (or it answers ours)
        closeCode = code; closeReason = reason
      end
      if \sentClose then urgent~queue(.array~of("88"x, data~left(min(2, data~length))))
      sentClose = .true
      isOver = .true
    end
    otherwise
      if opcode == 1 then kind = "T"
      else if opcode == 2 then kind = "B"
      if \fin then do
        if whole == .nil then whole = .mutableBuffer~new
        whole~append(data)
        return
      end
      if whole \== .nil then data = whole~append(data)~string
      isText = kind == "T"
      whole = .nil; kind = ""
      if isText then if \isUTF8(data) then return self~fail(1007, "protocol", "what came is not WebSocket: a text that is not UTF-8")
      if \sentClose then inbox~queue(.array~of(data, \isText))
  end

/* ---- the end ---- */

-- What came is wrong: it is said, and that is the end.
::method fail private
  expose urgent sentClose isOver closeCode closeReason failure drains
  use arg code, why, text
  if isOver then return ""
  if \sentClose then do
    urgent~queue(.array~of("88"x, d2c(code, 2)))
    failure = .WebSocketFailure~new(why, text, .nil, .nil)
    closeCode = code; closeReason = text
  end
  sentClose = .true; isOver = .true; drains = .true
  return ""                                    -- (for RETURN self~fail)

-- The connection is no more.
::method cut private
  expose s loop sentClose isOver closeCode failure
  use arg text, cause
  if isOver then return
  isOver = .true
  if closeCode == .nil then closeCode = 1006
  if \sentClose then failure = .WebSocketFailure~new("cut", text, .nil, cause)
  if loop \== .nil then do
    loop~remove(s)
    self~wakeIn(0)
  end
  s~abort

-- Said goodbye; .false: it had been said.
::method begun private
  expose urgent sentClose isOver closing inbox loop closeCode closeReason
  use arg code, reason
  if sentClose | isOver then return .false
  urgent~queue(.array~of("88"x, d2c(code, 2)reason))
  sentClose = .true; closing = time("F")
  closeCode = code; closeReason = reason
  inbox~empty
  if loop \== .nil then self~wakeIn(0)
  return .true

::method leaving private unguarded
  expose loop
  signal on halt name halted
  use arg code, reason
  me = .object~new
  do
    if \self~begun(code, reason) then return .false
    if loop \== .nil then do
      self~urgentNow
      return .true
    end
    self~tryUrgent
    if \self~tryReading(me) then return .true  -- the one in receive goes on with it
    do forever
      self~after
      if self~isGone then leave
      wait = self~pulse
      if wait \== .nil then self~readSome(wait)
    end
  catch c = syntax
    if c~code == 4.1 then raise halt
    throw propagate
  finally
    self~leaveReading(me)
  end
  return .true
halted:
  self~leaveReading(me)
  raise halt

-- Closes the connection, once all has been said. Where the other side may still
-- be sending, what comes is thrown away for a moment: closed at once, the
-- system would reset the connection, and the goodbye might be lost.
::method finish private unguarded
  expose s loop front drains server
  if \self~firstEnd then return
  if loop \== .nil then do
    if \drains then do
      loop~close(s)
      return
    end
    do
      kept = loop~send(s, "")
      if kept > 0 then loop~close(s)
      else do
        s~shutdownOutput
        loop~after(1, front, "finished")
      end
    catch notready
      loop~close(s)
    catch user SocketError
      loop~close(s)
    end
    return
  end
  me = .object~new
  do
    signal on halt name halted
    self~enterWriting(me)
    s~shutdownOutput
    deadline = time("F") + 1000000
    do while time("F") < deadline
      s~readTimeout = max(0.01, (deadline - time("F")) / 1000000)
      if s~read(65536) == "" then leave
    end
  catch notready
  catch user SocketError
  finally
    s~close
    self~leaveWriting(me)
  end
  return
halted:
  s~close
  self~leaveWriting(me)
  raise propagate
::method firstEnd private
  expose ended
  if var("ended") then return .false
  ended = .true
  return .true

-- At once, with a goodbye, and nobody waits for anything: httpserver.cls, as it
-- closes, when its loop may run no more. (Not for programs.)
::method dismiss unguarded
  expose s loop
  use strict arg code
  self~begun(code, "")
  self~urgentNow
  self~vanish
  loop~close(s)
::method vanish private
  expose isOver ended
  isOver = .true; ended = .true

/* ---- writing ---- */

::method sending private unguarded
  expose loop
  signal on halt name halted
  use arg first, data
  me = .object~new
  good = .false
  do
    data = data~string
    if first == "81"x then if \isUTF8(data) then
      raise syntax 88.917 array("text", "must be UTF-8 (a source saved in another code page?), or be sent with sendBinary; found" visible(data))
    frame = self~framed(first, data)
    if loop \== .nil then good = self~sendNow(frame)
    else if self~enterWriting(me, .true) then good = self~write(frame)
  catch c = syntax
    if c~code == 4.1 then raise halt
    throw propagate
  finally
    self~leaveWriting(me)
  end
  return good
halted:
  self~leaveWriting(me)
  raise halt

-- A frame, whole: messages are not sent in pieces.
::method framed private unguarded
  expose server
  use arg first, data
  n = data~length
  select
    when n < 126 then second = n
    when n < 65536 then second = 126
    otherwise second = 127
  end
  if \server then second += 128
  head = first || d2c(second, 1)
  if n >= 65536 then head ||= d2c(n, 8)
  else if n >= 126 then head ||= d2c(n, 2)
  if server then return head || data
  mask = .Network~randomBytes(4)
  return head || mask || masked(data, mask)

-- One writes at a time. unlessOver: .false, and not entered, after a goodbye.
::method enterWriting private
  expose writing sentClose isOver
  use arg me, unlessOver = .false
  guard on when writing == .nil
  if unlessOver, sentClose | isOver then return .false
  writing = me
  return .true
-- Out, if it was in, after what others have left to be sent.
::method leaveWriting private unguarded
  expose writing
  signal on halt name halted
  use arg me
  do forever
    u = self~nextUrgent(me)
    if u == .nil then return
    self~write(self~framed(u[1], u[2]))
  end
halted:
  if writing == me then writing = .nil
  raise propagate
-- The next; .nil: none, and then me is out.
::method nextUrgent private
  expose urgent writing
  signal on halt name halted
  use arg me
  if writing \== me then return .nil
  if \urgent~isEmpty then return urgent~pull
  writing = .nil
  return .nil
halted:
  raise propagate
::method tryUrgent private unguarded
  expose writing
  signal on halt name halted
  me = .object~new
  if self~tryWriting(me) then self~leaveWriting(me)
  return
halted:
  if writing == me then writing = .nil
  raise propagate
::method tryWriting private
  expose writing urgent
  use arg me
  if writing \== .nil | urgent~isEmpty then return .false
  writing = me
  return .true

-- In pieces: the time is for each one.
::method write private unguarded
  expose s
  signal on halt name halted
  use arg frame
  whole = .false
  do
    do at = 1 to frame~length by 262144
      if at == 1, frame~length <= 262144 then s~charOut(frame)
      else s~charOut(frame~substr(at, min(262144, frame~length - at + 1)))
    end
    whole = .true
  catch notready
    f = s~failure
    text = "the connection was lost"
    if f \== .nil then text ||= " ("f~text")"
    self~cut(text, f)
    return .false
  finally
    if \whole then self~cut("a HALT came as a message was being sent", .nil)
  end
  return .true
halted:
  if \whole then self~cut("a HALT came as a message was being sent", .nil)
  raise propagate

/* ---- with a loop ---- */

::method sendNow private
  expose s loop sentClose isOver
  use arg frame
  if sentClose | isOver then return .false
  return self~put(frame)
-- What the other side does not take, the loop keeps: not without end.
::method put private
  expose s loop isOver
  use arg frame
  kept = -1
  do
    kept = loop~send(s, frame)
  catch notready
  end
  if kept < 0 then self~cut("the connection was lost", s~failure)
  else if kept > 16777216 then self~cut("the other side takes too little of what it is sent", .nil)
  return \isOver
::method urgentNow private
  expose urgent
  do until urgent~isEmpty
    if urgent~isEmpty then leave
    u = urgent~pull
    self~put(self~framed(u[1], u[2]))
  end

-- The loop's messages, through WebSocketFront.
::method arrived package unguarded
  expose s isOver taking
  signal on halt name halted
  got = ""
  taking = .true
  do
    got = s~read(65536)
  catch notready
  catch c = syntax
    if c~code == 4.1 then signal halted
    throw propagate
  end
  if got == "" | isOver then do                -- (the end comes to connectionEnded)
    taking = .false
    return
  end
  self~parse(got)
  taking = .false
  self~after
  self~deliver
  return
halted:
  if taking then self~cut("a HALT came as a message was being read", .nil)
  raise propagate
::method connectionEnded package unguarded
  expose s isOver
  if isOver then s~close                       -- it was being drained
  else self~cut("the connection was closed without a goodbye", .nil)
  self~deliver
::method tick package unguarded
  expose isOver
  self~after
  do until wait \== .nil | isOver
    wait = self~pulse
    if wait == .nil, \isOver then self~urgentNow
  end
  if \isOver then self~wakeIn(max(wait, 0.1))
  self~deliver
::method finished package unguarded
  expose s loop
  loop~close(s)
-- The timer, in so many seconds; the one there was does not come.
::method wakeIn private
  expose loop front timer
  use arg seconds
  if timer \== .nil then loop~remove(timer)
  timer = loop~after(seconds, front, "tick")

-- To the handler: in the loop's activity only.
::method deliver private unguarded
  expose handler isOver told timer loop
  do forever
    m = self~next
    if m == .nil then leave
    handler~received(self, m[1], m[2])
  end
  if \isOver | told then return
  told = .true
  if timer \== .nil then loop~remove(timer)
  if handler~hasMethod("closed") then handler~closed(self)

/* Reads no more for now, and again: httpserver.cls, while a handler is behind.
   (Not for programs.) */
::method pause
  expose s loop paused isOver
  if paused | isOver then return
  paused = .true
  loop~remove(s, "Read")
::method resume
  expose s loop front paused heard pinged isOver
  if \paused then return
  paused = .false
  heard = time("F"); pinged = .nil
  if \isOver then loop~add(s, front, "arrived")

-- What the loop tells of a WebSocket: a loop's messages must be public, and these
-- are not for programs.
::class WebSocketFront
::method init
  expose ws
  use arg ws
::method arrived unguarded
  expose ws
  ws~arrived
::method connectionEnded unguarded
  expose ws
  ws~connectionEnded
::method tick unguarded
  expose ws
  ws~tick
::method finished unguarded
  expose ws
  ws~finished
-- For a handler with a method errorRaised, as SocketLoop's.
::class WebSocketFront2 subclass WebSocketFront
::method init
  expose ws handler
  use arg ws, handler
  self~init:super(ws)
::method errorRaised unguarded
  expose ws handler
  use arg socket, loop, c
  handler~errorRaised(ws, loop, c)

-- What httpserver.cls gives to over.
::class WebSocketStart
::method init
  expose socket rest protocol maxMessage
  use arg socket, rest, protocol, maxMessage
::attribute socket get
::attribute rest get
::attribute protocol get
::attribute maxMessage get

/*============================================================================*/
/* WebSocketFailure: why there is no connection                               */
/*============================================================================*/
/* The ADDITIONAL of USER WebSocketError. Its string is the condition's text. */
::class WebSocketFailure public
::method init
  expose kind text response cause
  use arg kind, text, response, cause
/** From new: "name", "connect", "proxy", "tls", "timeout", "cut", as
    HTTPFailure's; "status", the server answered something else; "protocol",
    it does not speak WebSocket. From receive: "timeout"; "cut", the connection
    was lost; "protocol"; "size", a message over maxMessage. */
::attribute kind get
::attribute text get
/** The HTTPResponse that came in the place of a WebSocket; or .nil. */
::attribute response get
/** The SocketFailure of oosockets.cls below this; or .nil. */
::attribute cause get
::method string
  expose text
  return text
::method makeString
  expose text
  return text

/*============================================================================*/
/* Routines                                                                   */
/*============================================================================*/
::routine throwWebSocket
  use arg kind, text, response, cause
  throw user WebSocketError description (text) -
    additional (.WebSocketFailure~new(kind, text, response, cause))

-- What a server answers to a client's key.
::routine acceptOf public
  use arg key
  return sha1(key"258EAFA5-E914-47DA-95CA-C5AB0DC85B11")~encodeBase64

-- The codes that a goodbye may have.
::routine mayClose
  use arg code
  return code >= 1000 & code <= 1003 | code >= 1007 & code <= 1014 | code >= 3000 & code <= 4999

-- The items of a header field that is a list.
::routine list
  use arg headers, name, lower = .false
  value = headers[name]
  if value == .nil then return .array~new
  if lower then value = value~lower
  return value~space(0)~makeArray(",")

::routine masked
  use arg data, mask
  return data~bitXor(mask~copies(data~length % 4 + 1)~left(data~length))

-- Whether text is UTF-8 (RFC 3629). Each byte as its kind, and then each
-- first byte with its second, which is where the rules are, as what is missing:
-- p, one more; q, two. (1 MB: 1 ms if it is ASCII, 10 if not.)
::routine isUTF8
  use arg text
  kinds = .context~package~local~utf8Kinds
  if kinds == .nil then do
    kinds = "A"~copies(128) || "C"~copies(16) || "D"~copies(16) || "E"~copies(32) || "XX" || "2"~copies(30) || -
            "3" || "4"~copies(12) || "5" || "44" || "6" || "777" || "8" || "X"~copies(11)
    .context~package~local~utf8Kinds = kinds
  end
  t = text~translate(kinds)
  if t~verify("A") == 0 then return .true
  do pair over "3E:p 4C:p 4D:p 4E:p 5C:p 5D:p 6D:q 6E:q 7C:q 7D:q 7E:q 8C:q"~makeArray(" ")
    if t~pos(pair~left(1)) > 0 then t = t~changeStr(pair~left(2), pair~right(1))
  end
  t = t~translate("cccp", "CDE2")
  if t~pos("q") > 0 then t = t~changeStr("qc", "p")
  return t~changeStr("pc", "A")~verify("A") == 0

-- SHA-1 (RFC 3174): no secret here, only the sign that a server speaks
-- WebSocket; so a connection without TLS needs no OpenSSL. 0.7 ms.
::routine sha1
  use arg text
  n = text~length
  text = text"80"x || "00"x~copies((55 - n) // 64 + ((55 - n) // 64 < 0) * 64) || d2c(n * 8, 8)
  h0 = "67452301"x; h1 = "EFCDAB89"x; h2 = "98BADCFE"x; h3 = "10325476"x; h4 = "C3D2E1F0"x
  M = 4294967296
  do at = 1 to text~length by 64
    do i = 0 to 15; w.i = text~substr(at + i * 4, 4); end
    do i = 16 to 79
      i3 = i - 3; i8 = i - 8; i14 = i - 14; i16 = i - 16
      d = w.i3~bitXor(w.i8)~bitXor(w.i14)~bitXor(w.i16)~c2d * 2
      w.i = d2c(d // M + d % M, 4)
    end
    a = h0; b = h1; c = h2; d = h3; e = h4
    do i = 0 to 79
      select
        when i < 20 then do; f = d~bitXor(b~bitAnd(c~bitXor(d))); k = 1518500249; end
        when i < 40 then do; f = b~bitXor(c)~bitXor(d); k = 1859775393; end
        when i < 60 then do; f = b~bitAnd(c)~bitOr(d~bitAnd(b~bitOr(c))); k = 2400959708; end
        otherwise f = b~bitXor(c)~bitXor(d); k = 3395469782
      end
      r = a~c2d * 32
      t = (r // M + r % M + f~c2d + e~c2d + k + w.i~c2d) // M
      e = d; d = c
      r = b~c2d * 1073741824
      c = d2c(r // M + r % M, 4)
      b = a; a = d2c(t, 4)
    end
    h0 = d2c((h0~c2d + a~c2d) // M, 4); h1 = d2c((h1~c2d + b~c2d) // M, 4)
    h2 = d2c((h2~c2d + c~c2d) // M, 4); h3 = d2c((h3~c2d + d~c2d) // M, 4)
    h4 = d2c((h4~c2d + e~c2d) // M, 4)
  end
  return h0 || h1 || h2 || h3 || h4

-- As http.cls's, which are its own.
::routine visible
  use arg text
  if text~length > 60 then text = text~left(60)"..."
  return text~translate("?"~copies(33), xrange("00"x, "1F"x) || "7F"x)
::routine shown
  use arg u
  u = u~copy
  u~user = .nil
  return u~string

::requires "http.cls"
::options digits 20
