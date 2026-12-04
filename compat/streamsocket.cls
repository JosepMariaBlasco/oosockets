/*----------------------------------------------------------------------------*/
/*                                                                            */
/* Copyright (c) 2007-2026 Rexx Language Association. All rights reserved.    */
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

/* streamsocket.cls on ooSockets -- DRAFT of 1 December 2026, for review

   The StreamSocket class with the methods and results rxsock.pdf (chapter
   7, "StreamSocket Class Reference") documents, built on socket.cls on
   ooSockets.  Reading and writing are ooSockets' own stream methods, so:
   - lineIn takes lines ending in CRLF or in LF (the original only CRLF);
   - lineOut, say and charOut return what the documentation says (0, or 1,
     or the characters not written), not the number of bytes written;
   - charIn returns what arrived when the connection ends before length
     characters (the original looped for ever then).
   Unchanged, because documented: chars and lines return 1 while the stream
   is open, also after the end of the connection.

   As the original, a NOTREADY state is kept: once a read or write has
   failed, every further one raises NOTREADY at once.                    */

::requires 'socket.cls'

::class 'StreamSocket' public subclass InputOutputStream

/** new(host, port [, bufsize]) for a connection made on first use (or with
    open); new(socket) for a connected Socket.  bufsize is accepted and not
    needed (ooSockets reads what has arrived, up to 64 KiB at a time).
*/
::method init
  expose s hostname port opened closed state description
  if arg() = 1 then do                         -- a connected Socket
    use strict arg s
    if \s~isA(.Socket) then ,
      raise syntax 93.914 array (1, 'a Socket class instance', s)
    inet = s~getPeerName()
    hostname = inet~address()
    port = inet~port()
    opened = .true
  end
  else do
    use strict arg hostname, port, bufsize = 4096
    s = .Socket~new('AF_INET', 'SOCK_STREAM', 0)
    opened = .false
  end
  closed = .false
  state = 'READY'
  description = ''
  return

/** Connects to the host and port given to new.
    @return READY:, or the description (e.g. "NOTREADY: ECONNREFUSED")
*/
::method open
  expose s hostname port opened state description
  use strict arg
  if \opened then do
    if s~connect(.InetAddress~new(hostname, port)) = -1 then do
      state = 'NOTREADY'
      description = s~errno
      return self~description
    end
    opened = .true
  end
  state = 'READY'
  description = ''
  return self~description

/** lineIn([line] [, count]): the next line, without its line end; count 0
    or 1, line ignored.  At the end of the connection "" and NOTREADY.
*/
::method lineIn
  expose s state description
  use strict arg line = 0, count = 1
  if \self~ready then return ''
  if count = 0 then return ''
  if count > 1 then raise syntax 93.908 array(2, 1)
  if state = 'NOTREADY' then raise notready array('Socket') return ''
  ended = .false
  call on notready name reachedEnd             -- so that what lineIn returns is kept
  text = s~ooSocket~lineIn
  call off notready
  if ended then do
    self~failed
    raise notready array('Socket') return (text)
  end
  state = 'READY'
  description = ''
  return text
reachedEnd:                                    -- CALL ON NOTREADY comes here, then back
  ended = .true
  return

/** charIn([start] [, length]): length characters (default 1), start
    ignored; fewer, and NOTREADY, when the connection ends first.
*/
::method charIn
  expose s state description
  use strict arg start = 0, len = 1
  if \self~ready then return ''
  if len < 0 then raise syntax 93.906 array (2, len)
  if state = 'NOTREADY' then raise notready array('Socket') return ''
  ended = .false
  call on notready name reachedEnd
  text = s~ooSocket~charIn(, len)
  call off notready
  if ended then do
    self~failed
    raise notready array('Socket') return (text)
  end
  state = 'READY'
  description = ''
  return text
reachedEnd:
  ended = .true
  return

/** lineOut([string] [, line]): writes string and CRLF; line ignored.
    @return 0, or 1 (and NOTREADY) when it could not be written
*/
::method lineOut
  expose writeFailed
  use strict arg str = '', line = 0
  if \self~ready then return 1
  left = self~write(str, 'L')
  -- NOTREADY must be raised here, in the caller's method: raised in the
  -- private write method it would reach only this method, and be lost
  if writeFailed then raise notready array('Socket') return (left)
  return left

/** say(string): as lineOut.
    @return 0 or 1
*/
::method say
  expose writeFailed
  use strict arg str = ''
  if \self~ready then return 1
  left = self~write(str, 'L')                  -- as lineOut (not via lineOut: see there)
  if writeFailed then raise notready array('Socket') return (left)
  return left

/** charOut(string [, start]): writes string; start ignored.
    @return 0, or the number of characters not written (and NOTREADY)
*/
::method charOut
  expose writeFailed
  use strict arg str = '', start = 0
  if \self~ready then return str~length
  left = self~write(str, 'C')
  if writeFailed then raise notready array('Socket') return (left)   -- see lineOut
  return left

/** 1 if the stream is open, else 0 (as documented: also after the end of
    the connection). */
::method chars
  expose opened closed
  return (opened & \closed) + 0

/** 1 if the stream is open, else 0 (as documented). */
::method lines
  expose opened closed
  use strict arg option = 'N'
  return (opened & \closed) + 0

/** Closes the stream.
    @return READY:, the description if closing failed, or "" for a stream
            that was never opened (as documented)
*/
::method close
  expose s opened closed state description
  if \opened | closed then return ''
  closed = .true
  if s~close() = -1 then do
    state = 'ERROR'
    description = s~errno
    return self~description
  end
  state = 'UNKNOWN'                            -- as rxsock.pdf 7.2.15: closed
  description = ''
  return 'READY:'

/** The state (READY, NOTREADY, ERROR or UNKNOWN) and what is known about it,
    e.g. "NOTREADY: ECONNRESET". */
::method description
  expose state description
  return (state || ':' description)~strip()

::method state
  expose state
  return state

::method string
  expose hostname port
  return hostname':'port

::method arrayIn
  raise syntax 93.963 array ()                 -- not supported, as before

::method arrayOut
  raise syntax 93.963 array ()

::method position
  raise syntax 93.963 array ()

/* ---- private ------------------------------------------------------------- */

-- .true when the stream can be used: opens it first if need be
::method ready private
  expose opened closed state
  if closed then do
    state = 'NOTREADY'
    return .true                               -- the read or write then fails
  end
  if opened then return .true
  return self~open == 'READY:'

-- writes text (how: "L" with a line end, "C" as it is)
::method write private
  expose s state description writeFailed
  use arg text, how
  writeFailed = .false                         -- the caller raises NOTREADY when .true
  if state = 'NOTREADY' then do
    writeFailed = .true
    if how == 'L' then return 1                -- lineOut: 1
    return text~length                         -- charOut: nothing was written
  end
  failed = .false
  call on notready name notWritten
  if how == 'L' then left = s~ooSocket~lineOut(text)
  else left = s~ooSocket~charOut(text)
  call off notready
  if failed then do
    self~failed
    writeFailed = .true
    return left
  end
  state = 'READY'
  description = ''
  return 0
notWritten:
  failed = .true
  return

-- the state after a read or write failed, from the ooSockets socket's description
::method failed private
  expose s state description
  stream = s~ooSocket
  if stream == .nil then text = 'NOTREADY:closed'
  else text = stream~description
  state = 'NOTREADY'
  parse var text kind ':' detail
  select
    when kind == 'ERROR' then description = detail~word(1)   -- e.g. ECONNRESET
    when text == 'NOTREADY:EOF' then description = '0'       -- as before: errno 0
    when text == 'NOTREADY:TIMEOUT' then description = 'EWOULDBLOCK'
    otherwise description = 'ENOTSOCK'
  end
