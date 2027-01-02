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



/* oosmtp.cls: sending mail from ooRexx, on oosockets.cls.

   m = .SMTPMsg~new("Ann <ann@example.org>", "bob@example.org", "Hello", text)
   m~attach("report.pdf")
   server = .SMTP~new("smtp.example.org", "ann@example.org", password)
   server~send(m)
   server~close

   The connection uses TLS unless the program says otherwise, and a password
   never goes in clear. What keeps a message from being sent is the condition
   USER SMTPError, whose ADDITIONAL, an SMTPFailure, says why. SYNTAX
   conditions are the program's own mistakes, as in oosockets.cls.

   ooRexx's older smtp.cls has classes of the same names, with other methods: a
   program that requires both gives each a namespace.

   RFC 5321 (SMTP), 3207 (STARTTLS), 4954 (AUTH), 5322 and 2045 to 2047 (the
   message). Not here: reading mail, signing it (DKIM), a queue, delivery
   without a provider's server, addresses that are not ASCII before the @.   */

/*============================================================================*/
/* SMTP: the server that takes the mail                                       */
/*============================================================================*/
/* The connection is made when it is first needed, and stays for the next
   message until close. Several activities may share it: one message at a
   time.                                                                      */
::class SMTP public

/** new(host [, user, password]): the server, "smtp.example.org", or with a
    port, "smtp.example.org:465" ("[::1]:25" for an IPv6 address). Without a
    port, 587. Nothing is connected yet. */
::method init
  expose host port security user password token timeout tls proxy partial log clientName conn
  signal on halt name halted
  use strict arg where, user = .nil, password = .nil
  where = where~string
  host = where; port = 587
  select
    when where~left(1) == "[" then do
      parse var where "[" host "]" rest
      if where~pos("]") == 0 | rest \== "" & rest~left(1) \== ":" then host = ""
      if rest \== "" then port = rest~substr(2)
    end
    when where~countStr(":") == 1 then parse var where host ":" port
    otherwise nop
  end
  if host == "" | host~verify("00"x || "0A0D09"x' <>@/"', "M") > 0 then
    raise syntax 88.917 array("host", "must be a server's name or address, perhaps with :port; found" visible(where))
  if \port~datatype("W") | port~verify("0123456789") > 0 | port < 1 | port > 65535 then
    raise syntax 88.917 array("host", "must have a port between 1 and 65535; found" visible(where))
  port += 0
  security = "StartTLS"
  if port == 465 then security = "TLS"
  user = textOrNil("user", user); password = textOrNil("password", password)
  token = .nil
  timeout = 60
  tls = .TLSOptions~new
  tls~resumption = .true
  proxy = .nil
  partial = .false
  log = .nil
  clientName = .nil
  conn = .nil
  return
halted:
  raise propagate

/** send(message): sends an SMTPMsg, and returns an SMTPReceipt. */
::method send unguarded
  signal on halt name halted
  use strict arg message
  if \message~isA(.SMTPMsg) then raise syntax 88.914 array("message", "SMTPMsg")
  forward message("outer") array("deliver", message)
halted:
  raise propagate

/** check: connects and logs on, and sends nothing: to test the settings. */
::method check unguarded
  use strict arg
  forward message("outer") array("open")

-- HALT. What a program calls passes it on to its caller ("halted: raise
-- propagate", as in oosockets.cls). One that arrives in the conversation comes
-- here as Error 4.1: it is told as a HALT, to the program (the methods that
-- forward to this one are no longer there).
::method outer private unguarded
  signal on halt name halted
  use arg what, message = .nil
  do
    select case what
      when "open" then self~open
      when "close" then self~finish
      otherwise return self~deliver(message)
    end
    return
  catch c = syntax
    if c~code == 4.1 then do
      self~dropHalfway
      raise halt
    end
    throw propagate
  end
halted:
  self~dropHalfway
  raise propagate

/** close: says goodbye and closes the connection. The object may be used
    again. */
::method close unguarded
  use strict arg
  forward message("outer") array("close")

::method finish private
  expose conn
  c = conn; conn = .nil
  if c == .nil then return
  do
    c~quit
  finally
    c~drop                                     -- cut short; nothing, if it is closed
  end

/** The server, and its port. */
::attribute host get unguarded
::attribute port get unguarded

/** "StartTLS": TLS once connected, before anything else is said (the default);
    "TLS": from the start (the default for port 465); "None". A server that
    does not offer what this says is a failure: TLS is never left out in
    silence. */
::attribute security get unguarded
::attribute security set
  expose security
  signal on halt name halted
  use strict arg value
  p = wordPos(value~string~upper, "STARTTLS TLS NONE")
  if p == 0 then
    raise syntax 88.917 array("security", 'must be "StartTLS", "TLS" or "None"; found' visible(value~string))
  security = "StartTLS TLS None"~word(p)
  self~drop
  return
halted:
  raise propagate

/** Who logs on, and the password. .nil, no logon. */
::attribute user get unguarded
::attribute user set
  expose user
  signal on halt name halted
  use strict arg value
  user = textOrNil("user", value)
  self~drop
  return
halted:
  raise propagate
::attribute password get unguarded
::attribute password set
  expose password
  signal on halt name halted
  use strict arg value
  password = textOrNil("password", value)
  self~drop
  return
halted:
  raise propagate

/** An OAuth 2 access token, used in place of the password if it is not .nil. */
::attribute token get unguarded
::attribute token set
  expose token
  signal on halt name halted
  use strict arg value
  token = textOrNil("token", value)
  self~drop
  return
halted:
  raise propagate

/** The seconds that may pass without an answer, or connecting. 60; .nil, no
    limit. Once the whole message is there, 600 at least (RFC 5321, 4.5.3.2). */
::attribute timeout get unguarded
::attribute timeout set unguarded
  expose timeout
  signal on halt name halted
  use strict arg value
  if value \== .nil then
    if \value~datatype("N") | value <= 0 then
      raise syntax 88.917 array("timeout", "must be .nil or a number of seconds above 0; found" visible(value~string))
  timeout = value
  return
halted:
  raise propagate

/** The TLSOptions of the connection. */
::attribute tls get unguarded
::attribute tls set
  expose tls
  signal on halt name halted
  use strict arg value
  if \value~isA(.TLSOptions) then raise syntax 88.914 array("tls", "TLSOptions")
  tls = value
  self~drop
  return
halted:
  raise propagate

/** A proxy's URL, as TCPSocket~viaProxy takes it. .nil, none. */
::attribute proxy get unguarded
::attribute proxy set
  expose proxy
  signal on halt name halted
  use strict arg value
  if value \== .nil then value = .URL~new(value)
  proxy = value
  self~drop
  return
halted:
  raise propagate

/** If the server refuses some of the recipients: .false, nobody gets the
    message, and it is a failure; .true, the others get it, and the receipt
    says who did not. */
::attribute partial get unguarded
::attribute partial set unguarded
  expose partial
  signal on halt name halted
  use strict arg value
  if \value~datatype("O") then raise syntax 88.917 array("partial", "must be .true or .false; found" visible(value~string))
  partial = value
  return
halted:
  raise propagate

/** Where the conversation is written, for a person to read: .output, a stream,
    or any object with lineOut. Passwords and tokens are shown as ***. .nil, nowhere. */
::attribute log get unguarded
::attribute log set unguarded
  expose log
  signal on halt name halted
  use strict arg value
  if value \== .nil, \value~isA(.Monitor), \value~hasMethod("lineOut") then
    raise syntax 88.917 array("log", "must be .nil or have a method lineOut; found" visible(value~string))
  log = value
  return
halted:
  raise propagate

/** The name that this machine gives to the server. .nil: its address. */
::attribute clientName get unguarded
::attribute clientName set
  expose clientName
  signal on halt name halted
  use strict arg value
  if value \== .nil then
    if value~string == "" | value~string~verify(xrange("!", "~")) > 0 then
      raise syntax 88.917 array("clientName", "must be .nil or a name without blanks; found" visible(value~string))
  clientName = value
  self~drop
  return
halted:
  raise propagate

::method string unguarded
  expose host port
  return "an SMTP server," host":"port

-- The connection away, without a word to the server.
::method drop private
  expose conn
  c = conn; conn = .nil
  if c \== .nil then c~drop

-- The same, if a message or the logon was left halfway.
::method dropHalfway private
  expose conn
  if conn \== .nil then if \conn~sound then self~drop

-- A connection that has logged on. .true: a new one.
::method open private
  expose host port security user password token tls proxy clientName conn
  if conn \== .nil then do
    -- one that a HALT or a failure left halfway, or that the server closed
    if conn~sound, conn~quiet then return .false
    self~drop
  end
  if user \== .nil, password == .nil, token == .nil then
    raise syntax 88.917 array("password", "must be there when there is a user (or a token)")
  -- kept from the start: whatever stops this, the next one closes it
  conn = .SMTPConnection~new(self, host, port)
  do
    conn~connect(security, tls, proxy, clientName)
    if user \== .nil then conn~logon(user, password, token)
    conn~sound = .true
  finally
    if \conn~sound then self~drop
  end
  return .true

::method deliver private
  expose conn partial
  use arg message
  mail = message~ready                         -- its mistakes, before anything is sent
  again = .true
  do forever
    fresh = self~open
    do
      receipt = conn~deliver(mail, partial)
      message~delivered
    catch c = user SMTPError
      f = c~additional
      -- a connection that waited, and that the server closes now
      late = \fresh & again & \conn~begun & (f~kind == "cut" | f~code == 421)
      if late | \conn~sound then self~drop
      if late then do
        again = .false
        iterate
      end
      throw propagate
    end
    return receipt
  end

/*============================================================================*/
/* SMTPReceipt: what the server answered to a message that it took            */
/*============================================================================*/
::class SMTPReceipt public
::method init
  expose code status text messageID accepted refused
  use arg answer, messageID, accepted, refused
  code = answer~code; status = answer~status; text = answer~text
/** The answer: 250, "2.0.0" ("" if it has none) and its words, where many
    servers say the name that they gave to the message. */
::attribute code get
::attribute status get
::attribute text get
/** The message's Message-ID. */
::attribute messageID get
/** An Array, the addresses that were taken; and a StringTable, those that
    were not (only with SMTP~partial), each with the server's answer. */
::attribute accepted get
::attribute refused get
::method string
  expose code status text
  return joined(code, status, text)
::method makeString
  return self~string

/*============================================================================*/
/* SMTPFailure: why a message was not sent                                    */
/*============================================================================*/
/* The ADDITIONAL of USER SMTPError; its string is the message.               */
::class SMTPFailure public
::method init
  expose kind message code status text refused mayHaveActed cause
  use arg kind, message, answer, refused, mayHaveActed, cause
  code = .nil; status = ""; text = ""
  if answer \== .nil then do
    code = answer~code; status = answer~status; text = answer~text
  end
/** "name", the host is not known; "connect", or the server wants nobody now;
    "proxy"; "tls"; "timeout"; "cut", the connection ended; "protocol", it is
    not SMTP; "login"; "sender", "recipient", "message", what was refused;
    "size", the message is larger than the server takes. */
::attribute kind get
/** The server's answer: 550 (.nil, there was none), "5.1.1" ("" if it has
    none), and its words. */
::attribute code get
::attribute status get
::attribute text get
/** Whether the server said that it may be tried later (4xx). */
::method temporary
  expose code
  if code == .nil then return .false
  return code >= 400 & code < 500
/** A StringTable: the addresses that were refused, each with the answer. */
::attribute refused get
/** .true if the connection was lost with the whole message on its way: it may
    have been sent. */
::attribute mayHaveActed get
/** The SocketFailure of oosockets.cls below this; .nil if there is none. */
::attribute cause get
::method string
  expose message
  return message
::method makeString
  expose message
  return message

/*============================================================================*/
/* SMTPMsg: a message                                                         */
/*============================================================================*/
/* Strings are UTF-8.                                                         */
::class SMTPMsg public

/** new([from [, to [, subject [, text]]]]) */
::method init
  expose from sender to cc bcc replyTo subject text html headers parts id
  signal on halt name halted
  use strict arg from = .nil, to = (.array~new), subject = "", text = .nil
  sender = .nil; cc = .array~new; bcc = .array~new; replyTo = .array~new
  html = .nil; headers = .stringTable~new; parts = .array~new; id = .nil
  if from \== .nil then from = addressOf("from", from)~shown
  to = addressesOf("to", to)
  subject = textChecked("subject", subject)
  if text \== .nil then text = bodyChecked("text", text)
  return
halted:
  raise propagate

/** Who it is from: "ann@example.org", or "Ann <ann@example.org>". */
::attribute from get
::attribute from set
  expose from
  signal on halt name halted
  use strict arg value
  from = addressOf("from", value)~shown
  return
halted:
  raise propagate
/** Who gets it: an address, or an Array of them; they are returned as an
    Array, which may be added to. bcc's are in no header. */
::attribute to get
::attribute to set
  expose to
  signal on halt name halted
  use strict arg value
  to = addressesOf("to", value)
  return
halted:
  raise propagate
::attribute cc get
::attribute cc set
  expose cc
  signal on halt name halted
  use strict arg value
  cc = addressesOf("cc", value)
  return
halted:
  raise propagate
::attribute bcc get
::attribute bcc set
  expose bcc
  signal on halt name halted
  use strict arg value
  bcc = addressesOf("bcc", value)
  return
halted:
  raise propagate
/** Who gets the answers, if not from. */
::attribute replyTo get
::attribute replyTo set
  expose replyTo
  signal on halt name halted
  use strict arg value
  replyTo = addressesOf("replyTo", value)
  return
halted:
  raise propagate
/** The address where the mail that cannot be delivered comes back. .nil:
    from's; "": nowhere. */
::attribute sender get
::attribute sender set
  expose sender
  signal on halt name halted
  use strict arg value
  if value == .nil | value == "" then sender = value
  else sender = addressOf("sender", value)~address
  return
halted:
  raise propagate
::attribute subject get
::attribute subject set
  expose subject
  signal on halt name halted
  use strict arg value
  subject = textChecked("subject", value)
  return
halted:
  raise propagate
/** The message, as plain text, as HTML, or as both, for the reader's program
    to choose. .nil, none. */
::attribute text get
::attribute text set
  expose text
  signal on halt name halted
  use strict arg value
  if value \== .nil then value = bodyChecked("text", value)
  text = value
  return
halted:
  raise propagate
::attribute html get
::attribute html set
  expose html
  signal on halt name halted
  use strict arg value
  if value \== .nil then value = bodyChecked("html", value)
  html = value
  return
halted:
  raise propagate
/** Other header fields: a StringTable, by name (an Array as a value: the field
    once for each item). Date and Message-ID may be here too. */
::attribute headers get
::attribute headers set
  expose headers
  signal on halt name halted
  use strict arg value
  if value~isA(.String) | \value~hasMethod("supplier") then
    raise syntax 88.917 array("headers", "must be a collection with names as indexes; found" visible(value~string))
  headers = value
  return
halted:
  raise propagate

/** attach(file [, type]): adds a file, as it is now. type, its media type; by
    default, what the name's extension says. */
::method attach
  signal on halt name halted
  use strict arg file, type = .nil
  f = .File~new(file)
  s = .Stream~new(f~absolutePath)
  data = .nil
  do
    if f~isFile, s~open("read shared") == "READY:" then do
      size = s~chars
      data = ""
      if size > 0 then data = s~charIn(1, size)
    end
  catch notready
    data = .nil
  finally
    s~close
  end
  if data == .nil then
    raise syntax 88.917 array("file", "must be the name of a file that can be read; found" visible(file~string))
  self~attachData(f~name, data, type)
  return
halted:
  raise propagate

/** attachData(name, data [, type]): adds data as a file with that name. */
::method attachData
  expose parts
  signal on halt name halted
  use strict arg name, data, type = .nil
  name = textChecked("name", name)
  if name == "" | name~length > 255 then
    raise syntax 88.917 array("name", "must have between 1 and 255 bytes; found" visible(name))
  if type == .nil then type = typeOf(name)
  else if \isType(type~string) then
    raise syntax 88.917 array("type", "must be a media type, as text/csv; found" visible(type~string))
  parts~append(.array~of(name, data~string, type~string))
  return
halted:
  raise propagate

/** The message as it travels. */
::method string
  signal on halt name halted
  return self~render(.false)
halted:
  raise propagate

-- An SMTPMail, to send; its mistakes raise SYNTAX.
::method ready package
  expose from sender to cc bcc id
  signal on halt name halted
  if from == .nil then raise syntax 88.917 array("message", "must have a from")
  back = sender
  if back == .nil then back = addressOf("from", from)~address
  all = .array~new; seen = .set~new
  do list over .array~of(.array~of("to", to), .array~of("cc", cc), .array~of("bcc", bcc))
    do a over list[2]
      a = addressOf(list[1], a)~address
      if seen~hasItem(a) then iterate
      seen~put(a); all~append(a)
    end
  end
  if all~isEmpty then raise syntax 88.917 array("message", "must have someone in to, cc or bcc")
  data = self~render(.true)
  return .SMTPMail~new(back, all, data, id)
halted:
  raise propagate

-- It was sent: if it is sent again, it is another message.
::method delivered package
  expose id
  signal on halt name halted
  id = .nil
  return
halted:
  raise propagate

::method render private
  expose from to cc replyTo subject text html headers parts id
  signal on halt name halted
  use arg checked
  CRLF = "0D0A"x
  out = .mutableBuffer~new
  own = .set~of("FROM", "TO", "CC", "BCC", "REPLY-TO", "SUBJECT", "MIME-VERSION", "CONTENT-TYPE", -
                "CONTENT-TRANSFER-ENCODING", "CONTENT-DISPOSITION", "CONTENT-ID")
  others = .mutableBuffer~new; date = .nil; given = .nil
  do with index name item value over headers
    name = name~string; up = name~upper
    if name == "" | name~length > 60 | name~verify("!#$%&'*+-.^_`|~0123456789" || xrange("ALPHA")) > 0 then
      raise syntax 88.917 array("headers", "must have names of header fields as indexes; found" visible(name))
    if own~hasItem(up) then
      raise syntax 88.917 array("headers", "must not have" name", which SMTPMsg makes")
    if \value~isA(.Array) then value = .array~of(value)
    do v over value
      v = textChecked("headers", v)
      if v~verify(ascii(), "M") \== 0, v~verify(ascii()) == 0 | v == "" then nop
      else v = encodedWords(v)
      if v~pos("0D0A"x) == 0, v~length > 900 then
        raise syntax 88.917 array("headers", "must have values of 900 bytes at most; found" visible(v))
      select case up
        when "DATE" then date = v
        when "MESSAGE-ID" then given = v
        otherwise others~append(name, ": ", v, CRLF)
      end
    end
  end
  if date == .nil then date = now()
  if given \== .nil then id = given
  if id == .nil then do
    domain = "localhost"
    if from \== .nil then do
      a = addressOf("from", from)~address
      domain = a~substr(a~lastPos("@") + 1)
    end
    id = "<".Network~randomBytes(16)~c2x~lower"@"domain">"
  end
  out~append("Date: ", date, CRLF)
  if from \== .nil then out~append("From: ", addressOf("from", from)~encoded, CRLF)
  call addAddresses out, "Reply-To", "replyTo", replyTo
  call addAddresses out, "To", "to", to
  call addAddresses out, "Cc", "cc", cc
  out~append("Subject: ", folded(subject), CRLF, "Message-ID: ", id, CRLF)
  out~append(others~string, "MIME-Version: 1.0", CRLF)
  -- what is in it, from the inside out
  select
    when html == .nil then do
      body = text
      if body == .nil then body = ""
      content = textPart("plain", body)
    end
    when text == .nil then content = textPart("html", html)
    otherwise content = multipart("alternative", .array~of(textPart("plain", text), textPart("html", html)))
  end
  if \parts~isEmpty then do
    all = .array~of(content)
    do part over parts
      all~append(filePart(part[1], part[2], part[3]))
    end
    content = multipart("mixed", all)
  end
  out~append(content)
  return out~string
halted:
  raise propagate

/*============================================================================*/
/* SMTPMail: a message ready to go                                            */
/*============================================================================*/
::class SMTPMail
::method init
  expose sender recipients data id
  signal on halt name halted
  use arg sender, recipients, data, id
  return
halted:
  raise propagate
::attribute sender get
::attribute recipients get
::attribute data get
::attribute id get

/*============================================================================*/
/* SMTPAddress: an address, and the name with it                              */
/*============================================================================*/
::class SMTPAddress
::method init
  expose name address
  signal on halt name halted
  use arg name, address
  return
halted:
  raise propagate
::attribute name get
::attribute address get
-- For the program: "Ann <ann@example.org>".
::method shown
  expose name address
  signal on halt name halted
  select
    when name == "" then return address
    when name~verify('"\,;<>', "M") > 0 | name~strip \== name then return quoted(name) "<"address">"
    otherwise return name "<"address">"
  end
  return
halted:
  raise propagate
-- For the message.
::method encoded
  expose name address
  signal on halt name halted
  select
    when name == "" then return address
    when name~verify(ascii()) > 0 | name~pos("=?") > 0 | name~length > 60 then return encodedWords(name) "<"address">"
    when name~verify(xrange("ALNUM")"!#$%&'*+-/=?^_`{|}~ ") > 0 then return quoted(name) "<"address">"
    otherwise return name "<"address">"
  end
  return
halted:
  raise propagate

/*============================================================================*/
/* SMTPAnswer: an answer of the server                                        */
/*============================================================================*/
::class SMTPAnswer
::method init
  expose code status text lines
  use arg code, lines
  status = ""; text = .mutableBuffer~new
  do line over lines
    first = line~word(1)
    if first~length >= 5, first~verify("0123456789.") == 0, first~countStr(".") == 2, first~left(2) == code~left(1)"." then do
      if status == "" then status = first
      if status == first then line = line~subWord(2)
    end
    if line == "" then iterate
    if text~length > 0 then text~append(" ")
    text~append(line)
  end
  text = visible(text~string, 400)
::attribute code get
::attribute status get
::attribute text get
::attribute lines get
::method string
  expose code status text
  return joined(code, status, text)

/*============================================================================*/
/* SMTPConnection: the conversation with the server                           */
/*============================================================================*/
::class SMTPConnection
::method init
  expose owner host port s rest sound begun offers greeting over
  use arg owner, host, port
  s = .nil; rest = ""
  sound = .false                               -- between two messages, and known to be
  begun = .false                               -- a message: the server has taken its sender
  offers = .stringTable~new
  greeting = ""; over = .false
::attribute sound
::attribute begun get

::method drop
  expose s
  if s \== .nil then s~abort
::method quit
  expose s owner sound
  if s == .nil then return
  polite = .false
  do
    if sound, self~quiet then do
      self~write("QUIT" || "0D0A"x, 5)
      self~say("C: QUIT")
      self~answer(5)
      polite = .true
    end
  catch user SMTPError
  end
  if polite then s~close
  else s~abort
-- Nothing to read: a server that closed it, or that says that it will.
::method quiet
  expose s rest
  do
    return rest == "" & \s~readable(0)
  catch user SocketError
    return .false
  end

::method connect
  expose owner host port s rest offers greeting over
  use arg security, tls, proxy, clientName
  limit = owner~timeout
  do
    select
      when security == "TLS" & proxy == .nil then s = .TLSSocket~new(host, port, tls, limit)
      when security == "TLS" then s = .TLSSocket~viaProxy(proxy, host, port, tls, limit)
      when proxy == .nil then s = .TCPSocket~new(host, port, limit)
      otherwise s = .TCPSocket~viaProxy(proxy, host, port, limit)
    end
  catch c = user SocketError
    self~socketFailed(c~additional, "connect")
  end
  over = security == "TLS"
  self~say("-- connected to" host":"port)
  answer = self~answer(limit)
  if answer~code \== 220 then do
    if answer~code < 400 then self~fail("protocol", "what" host "says is not SMTP:" answer~string, answer)
    self~fail("connect", host "does not want to talk:" answer~string, answer)
  end
  if clientName == .nil then do
    a = s~localAddress
    parse var a a "%"
    if a~pos(":") > 0 then clientName = "[IPv6:"a"]"
    else clientName = "["a"]"
  end
  self~hello(clientName, security)
  if security == "StartTLS" then do
    if \offers~hasIndex("STARTTLS") then
      self~fail("tls", host "does not offer TLS (STARTTLS) at port" port)
    answer = self~ask("STARTTLS")
    if answer~code \== 220 then self~fail("tls", host "does not begin TLS:" answer~string, answer)
    -- something more, in clear, would be taken as said under TLS
    if rest \== "" then self~fail("tls", host "said more before TLS began")
    s~readTimeout = limit; s~writeTimeout = limit
    do
      s~startTLS(host, tls)
    catch c = user SocketError
      self~socketFailed(c~additional, "tls")
    end
    over = .true
    self~say("-- TLS")
    self~hello(clientName, security)
  end

-- EHLO, and what the server offers.
::method hello private
  expose host offers
  use arg name, security
  offers = .stringTable~new
  answer = self~ask("EHLO" name)
  if answer~code == 250 then do
    do i = 2 to answer~lines~items
      line = answer~lines[i]~translate(" ", "=")~upper
      if line \= "" then offers[line~word(1)] = line~subWord(2)
    end
    return
  end
  -- a server of before 1995; it has no TLS to offer
  if security == "None", wordPos(answer~code, "500 502") > 0 then answer = self~ask("HELO" name)
  if answer~code \== 250 then self~fail("connect", host "does not take the greeting:" answer~string, answer)

::method logon
  expose host offers over s owner
  use arg user, password, token
  near = owner~proxy == .nil & (s~remoteAddress~left(4) == "127." | s~remoteAddress == "::1" | s~remoteAddress~left(11) == "::ffff:127.")
  if \over, \near then
    self~fail("login", "the password is not sent to" host "without TLS")
  ways = ""
  if offers~hasIndex("AUTH") then ways = offers["AUTH"]
  select
    when token \== .nil then do
      if wordPos("XOAUTH2", ways) == 0 then self~noWay("a token (XOAUTH2)", ways)
      answer = self~ask("AUTH XOAUTH2" ("user="user"01"x"auth=Bearer" token"0101"x)~encodeBase64, "AUTH XOAUTH2 ***")
      if answer~code == 334 then answer = self~ask("")      -- what is wrong, in JSON
    end
    when wordPos("PLAIN", ways) > 0 then
      answer = self~ask("AUTH PLAIN" ("00"x || user"00"x || password)~encodeBase64, "AUTH PLAIN ***")
    when wordPos("LOGIN", ways) > 0 then do
      answer = self~ask("AUTH LOGIN")
      if answer~code == 334 then answer = self~ask(user~encodeBase64, "***")
      if answer~code == 334 then answer = self~ask(password~encodeBase64, "***")
    end
    otherwise self~noWay("a password (PLAIN or LOGIN)", ways)
  end
  if answer~code \== 235 then self~fail("login", host "does not let" user "in:" answer~string, answer)

::method noWay private
  expose host
  use arg wanted, ways
  if ways == "" then self~fail("login", host "has no logon")
  self~fail("login", host "has no logon with" wanted", only" ways)

-- One message. sound says, also after a failure, whether another may follow.
::method deliver
  expose host offers sound begun owner
  use arg mail, partial
  sound = .false; begun = .false
  size = mail~data~length
  more = ""
  if offers~hasIndex("SIZE") then do
    limit = offers["SIZE"]~word(1)
    if limit \== "", limit~verify("0123456789") == 0, limit > 0, size > limit then do
      sound = .true
      self~fail("size", "the message has" size "bytes;" host "takes" limit "at most")
    end
    more = " SIZE="size
  end
  answer = self~ask("MAIL FROM:<"mail~sender">"more)
  if answer~code~left(1) \== 2 then do
    kind = "sender"; who = "<"mail~sender">"
    if answer~code == 552 | answer~code == 452 then do; kind = "size"; who = "the message"; end
    self~refuse(kind, who "was refused:" answer~string, answer)
  end
  begun = .true
  accepted = .array~new; refused = .stringTable~new; first = .nil; worst = .nil
  do a over mail~recipients
    answer = self~ask("RCPT TO:<"a">")
    if answer~code~left(1) == 2 then accepted~append(a)
    else do
      refused[a] = answer~string
      if first == .nil then first = a
      -- one that is for good decides: trying later would not help
      if worst == .nil then worst = answer
      else if answer~code >= 500, worst~code < 500 then do; worst = answer; first = a; end
      if answer~code == 421 then leave
    end
  end
  if first \== .nil, \partial | accepted~isEmpty | worst~code == 421 then do
    text = first "was refused:" worst~string
    if refused~items > 1 then text ||= "; and" (refused~items - 1) "more"
    self~refuse("recipient", text, worst, refused)
  end
  answer = self~ask("DATA")
  if answer~code \== 354 then self~refuse("message", "the message was refused:" answer~string, answer)
  CRLF = "0D0A"x
  data = mail~data~changeStr(CRLF".", CRLF"..")
  if data~left(1) == "." then data = "."data
  -- the dot goes with the end of the message: alone, the system keeps it until
  -- the server acknowledges what came before, some 40 ms later
  data ||= "."CRLF
  written = .true; acted = .false
  do at = 1 to data~length by 262144 while written
    -- with the dot, it may have been sent, though no answer comes
    acted = at + 262144 > data~length
    written = self~write(data~substr(at, min(262144, data~length - at + 1)))
  end
  self~say("C: (the message," size "bytes)")
  limit = owner~timeout
  if limit \== .nil then limit = max(limit, 600)
  if \written then limit = 5                   -- did it say why it closed?
  answer = self~answer(limit, acted)
  if answer~code~left(1) \== 2 then do
    kind = "message"
    if answer~code == 552 then kind = "size"
    self~refuse(kind, "the message was refused:" answer~string, answer, , written)
  end
  sound = .true
  return .SMTPReceipt~new(answer, mail~id, accepted, refused)

-- A refusal: the connection is left ready for another message, if it can be.
::method refuse private
  expose sound
  use arg kind, text, answer, refused = (.stringTable~new), clean = .true
  if clean, answer~code \== 421 then do
    do
      sound = self~ask("RSET")~code == 250
    catch user SMTPError
      sound = .false
    end
  end
  self~fail(kind, text, answer, refused)

-- A command and its answer. shown: what the log says in its place.
::method ask private
  expose owner
  use arg command, shown = (command)
  self~write(command || "0D0A"x)
  self~say("C:" shown)
  return self~answer(owner~timeout)

-- .false: the connection is no longer there (what the server said before it
-- closed it may still be read).
::method write private
  expose s host owner
  use arg text, limit = (owner~timeout)
  s~writeTimeout = limit
  do
    s~charOut(text)
  catch notready
    if s~failure~kind == "TIMEOUT" then self~fail("timeout", host "takes nothing more in" limit "seconds", , , , s~failure)
    return .false
  end
  return .true

-- An answer: lines 250-text, and a last one 250 text. acted: what it answers
-- to may have been done, though the answer does not come.
::method answer private
  expose host rest
  use arg limit, acted = .false
  lines = .array~new; code = .nil
  left = 65536
  do until last
    line = self~line(limit, acted, left)
    left -= line~length + 1
    self~say("S:" visible(line, 400))
    now = line~left(3)
    sep = line~substr(4, 1)
    if now~verify("0123456789") > 0 | now < 200 | now > 599 | sep \== " " & sep \== "-" | code \== .nil & now \== code then
      self~fail("protocol", "what" host "says is not SMTP:" visible(line), , , acted)
    code = now
    lines~append(line~substr(5))
    last = sep == " "
  end
  return .SMTPAnswer~new(code, lines)

::method line private
  expose s host rest
  use arg limit, acted, left
  from = 1
  do forever
    p = rest~pos("0A"x, from)
    if p > 0 then leave
    from = rest~length + 1
    if from > left then self~fail("protocol", "what" host "says is not SMTP: it is too long", , , acted)
    s~readTimeout = limit
    got = ""; f = .nil
    do
      got = s~read(65536)
    catch notready
      if s~description~pos("EOF") == 0 then f = s~failure
    end
    if f \== .nil, f~kind == "TIMEOUT" then
      self~fail("timeout", "no answer from" host "in" limit "seconds", , , acted, f)
    if got == "" then do
      why = ""
      if f \== .nil then why = " ("f~text")"
      self~fail("cut", host "closed the connection without an answer"why, , , acted, f)
    end
    rest ||= got
  end
  text = rest~left(p - 1)
  rest = rest~substr(p + 1)
  return text~strip("T", "0D"x)

::method say private
  expose owner
  use arg text
  log = owner~log
  if log \== .nil then log~lineOut(text)

::method fail private
  use arg kind, text, answer = .nil, refused = (.stringTable~new), acted = .false, cause = .nil
  if acted then text ||= "; the message may have been sent"
  throw user SMTPError description (text) additional (.SMTPFailure~new(kind, text, answer, refused, acted, cause))

-- A SocketError; kind, if what failed does not say a better one.
::method socketFailed private
  use arg failure, kind
  select
    when failure~layer == "PROXY" then kind = "proxy"
    when failure~kind == "TIMEOUT" then kind = "timeout"
    when failure~layer == "TLS" then kind = "tls"
    when failure~kind == "NAME" then kind = "name"
    otherwise nop
  end
  self~fail(kind, failure~text, , , , failure)

/*============================================================================*/
/* Routines                                                                   */
/*============================================================================*/
::routine joined
  signal on halt name halted
  use arg code, status, text
  return space(code status) || (" "text)~strip("T")
halted:
  raise propagate

-- What came from outside, for a message.
::routine visible
  signal on halt name halted
  use arg text, size = 60
  if text~length > size then text = text~left(size)"..."
  return text~translate("?"~copies(33), xrange("00"x, "1F"x) || "7F"x)
halted:
  raise propagate

::routine ascii
  signal on halt name halted
  return xrange(" ", "~")
halted:
  raise propagate

::routine quoted
  signal on halt name halted
  use arg text
  return '"'text~changeStr("\", "\\")~changeStr('"', '\"')'"'
halted:
  raise propagate

::routine textOrNil
  signal on halt name halted
  use arg name, value
  if value == .nil then return value
  value = value~string
  if value == "" | value~verify("000A0D"x, "M") > 0 then
    raise syntax 88.917 array(name, "must be .nil or a text of one line")
  return value
halted:
  raise propagate

-- A text for a header: one line, in UTF-8.
::routine textChecked
  signal on halt name halted
  use arg name, value
  value = value~string
  if value~verify(xrange("00"x, "08"x) || xrange("0A"x, "1F"x) || "7F"x, "M") > 0 then
    raise syntax 88.917 array(name, "must have no line ends or other control characters; found" visible(value))
  if \isUTF8(value) then
    raise syntax 88.917 array(name, "must be UTF-8 (a source saved in another code page?); found" visible(value))
  return value
halted:
  raise propagate

::routine bodyChecked
  signal on halt name halted
  use arg name, value
  if value~isA(.Array) then value = value~makeString("L", "0A"x)
  value = value~string
  if \isUTF8(value) then
    raise syntax 88.917 array(name, "must be UTF-8 (a source saved in another code page?); found" visible(value))
  return value
halted:
  raise propagate

::routine addressesOf
  signal on halt name halted
  use arg name, value
  if \value~isA(.Array) then value = .array~of(value)
  all = .array~new
  do a over value
    all~append(addressOf(name, a)~shown)
  end
  return all
halted:
  raise propagate

-- "ann@example.org", "Ann <ann@example.org>" or '"Doe, Ann" <ann@example.org>'.
::routine addressOf
  signal on halt name halted
  use arg what, value
  text = textChecked(what, value)~strip
  name = ""; address = text
  p = text~lastPos("<")
  if text~right(1) == ">", p > 0 then do
    name = text~left(p - 1)~strip
    address = text~substr(p + 1, text~length - p - 1)
    if name~length > 1, name~left(1) == '"', name~right(1) == '"' then do
      name = name~substr(2, name~length - 2)~changeStr("\\", "0001"x)~changeStr('\"', "0002"x)
      if name~pos('"') > 0 then call badAddress what, text, ""
      name = name~changeStr("\", "")~changeStr("0001"x, "\")~changeStr("0002"x, '"')
    end
    else if name~verify(',;<>"', "M") > 0 then
      call badAddress what, text, " (several go in an Array; a name with , ; or quotes, between quotes)"
  end
  at = address~lastPos("@")
  local = address~left(max(at - 1, 0)); domain = address~substr(at + 1)
  if at < 2 | domain == "" then call badAddress what, text, ""
  if local~verify(ascii()) > 0 then
    call badAddress what, text, " (only ASCII can go before the @)"
  atom = xrange("ALNUM")"!#$%&'*+-/=?^_`{|}~."
  if local~left(1) == '"', local~right(1) == '"', local~length > 2 then do
    inner = local~substr(2, local~length - 2)~changeStr("\\", "")~changeStr('\"', "")
    if inner~verify('"\', "M") > 0 then call badAddress what, text, ""
  end
  else if local~verify(atom) > 0 then do
    hint = ""
    if local~verify(",;", "M") > 0 then hint = " (several go in an Array)"
    call badAddress what, text, hint
  end
  if domain~left(1) == "[", domain~right(1) == "]" then do
    if domain~length < 4 | domain~substr(2, domain~length - 2)~verify(xrange("ALNUM")":.-") > 0 then call badAddress what, text, ""
  end
  else do
    if domain~verify(ascii()) > 0 then do
      do
        domain = .Network~toASCII(domain)
      catch c = syntax
        if c~code == 4.1 then raise halt
        domain = ""
      end
    end
    if domain~verify(xrange("ALNUM")"-._") > 0 | ("."domain".")~pos("..") > 0 then call badAddress what, text, ""
  end
  if at + domain~length > 254 then call badAddress what, text, ", of 254 bytes at most"
  return .SMTPAddress~new(name, local"@"domain)
halted:
  raise propagate

::routine badAddress
  signal on halt name halted
  use arg what, text, hint
  raise syntax 88.917 array(what, "must be an address, as ann@example.org or Ann <ann@example.org>"hint"; found" visible(text))
halted:
  raise propagate

-- To: and the like, an address in each line.
::routine addAddresses
  signal on halt name halted
  use arg out, field, what, list
  if list~isEmpty then return
  out~append(field, ": ")
  do counter n a over list
    if n > 1 then out~append(",", "0D0A"x, " ")
    out~append(addressOf(what, a)~encoded)
  end
  out~append("0D0A"x)
  return
halted:
  raise propagate

-- Now, as RFC 5322 writes it.
::routine now
  signal on halt name halted
  day = .DateTime~new
  zone = time("O") % 60000000
  sign = "+"
  if zone < 0 then sign = "-"
  zone = zone~abs
  return day~dayName~left(3)"," right(day~day, 2, 0) day~monthName~left(3) right(day~year, 4, 0) day~normalTime -
         sign || right(zone % 60, 2, 0) || right(zone // 60, 2, 0)
halted:
  raise propagate

-- A subject: as it is, in several lines, or encoded (RFC 2047).
::routine folded
  signal on halt name halted
  use arg text
  if text~verify(ascii()) > 0 | text~pos("=?") > 0 then return encodedWords(text)
  if text~length <= 65 then return text
  if text~space \== text then return encodedWords(text)
  out = .mutableBuffer~new; room = 65
  do word over text~makeArray(" ")
    if word~length > 70 then return encodedWords(text)
    if room < word~length + 1 then do
      out~append("0D0A"x); room = 76
    end
    if out~length > 0 then out~append(" ")
    out~append(word)
    room -= word~length + 1
  end
  return out~string
halted:
  raise propagate

-- Encoded words, each of whole characters, one in each line.
::routine encodedWords
  signal on halt name halted
  use arg text
  out = .mutableBuffer~new
  at = 1
  do while at <= text~length
    n = min(39, text~length - at + 1)
    do while at + n <= text~length, text~subChar(at + n)~bitAnd("C0"x) == "80"x
      n -= 1
    end
    if out~length > 0 then out~append("0D0A"x, " ")
    out~append("=?UTF-8?B?", text~substr(at, n)~encodeBase64, "?=")
    at += n
  end
  return out~string
halted:
  raise propagate

-- text/plain or text/html, its header and its body: as it is if it can be,
-- or as quoted-printable, or base64, whichever is shorter.
::routine textPart
  signal on halt name halted
  use arg type, text
  LF = "0A"x; CRLF = "0D0A"x
  text = text~changeStr(CRLF, LF)~changeStr("0D"x, LF)
  if text \== "", text~right(1) \== LF then text ||= LF
  head = "Content-Type: text/"type"; charset=utf-8"CRLF"Content-Transfer-Encoding: "
  if text~verify(ascii() || "09"x || LF) == 0 then do
    long = .false
    do line over text~makeArray(LF) until long
      long = line~length > 900
    end
    if \long then return head"7bit"CRLF || CRLF || text~changeStr(LF, CRLF)
  end
  others = text~length - text~translate("", xrange("80"x, "FF"x), "00"x)~changeStr("00"x, "")~length
  if others * 6 > text~length then return head"base64"CRLF || CRLF || base64Lines(text~changeStr(LF, CRLF))
  return head"quoted-printable"CRLF || CRLF || quotedPrintable(text)
halted:
  raise propagate

::routine quotedPrintable
  signal on halt name halted
  use arg text
  LF = "0A"x
  text = text~changeStr("=", "=3D")
  do i = 0 to 255
    c = i~d2c
    if c == LF | c == "09"x | c >>= " " & c <<= "~" then iterate
    if text~pos(c) > 0 then text = text~changeStr(c, "="c~c2x)
  end
  text = text~changeStr(" "LF, "=20"LF)~changeStr("09"x || LF, "=09"LF)
  out = .mutableBuffer~new(, text~length * 1.1 % 1 + 100)
  do line over text~makeArray(LF)
    at = 1
    do while line~length - at + 1 > 76
      n = 75
      p = line~lastPos("=", at + n - 1)
      if p >= at, p > at + n - 3 then n = p - at
      out~append(line~substr(at, n), "=", "0D0A"x)
      at += n
    end
    out~append(line~substr(at), "0D0A"x)
  end
  return out~string
halted:
  raise propagate

::routine base64Lines
  signal on halt name halted
  use arg data
  data = data~encodeBase64
  out = .mutableBuffer~new(, data~length * 1.03 % 1 + 100)
  do at = 1 to data~length by 76
    out~append(data~substr(at, min(76, data~length - at + 1)), "0D0A"x)
  end
  return out~string
halted:
  raise propagate

::routine filePart
  signal on halt name halted
  use arg name, data, type
  CRLF = "0D0A"x
  if name~verify(ascii()) == 0 then given = "filename="quoted(name)
  else given = "filename*=UTF-8''".URL~encode(name)
  return "Content-Type:" type || CRLF"Content-Transfer-Encoding: base64"CRLF -
         || "Content-Disposition: attachment;"CRLF given || CRLF || CRLF || base64Lines(data)
halted:
  raise propagate

::routine multipart
  signal on halt name halted
  use arg type, parts
  CRLF = "0D0A"x
  mark = "=_" || .Network~randomBytes(16)~c2x~lower
  out = .mutableBuffer~new
  out~append("Content-Type: multipart/", type, ";", CRLF, ' boundary="', mark, '"', CRLF, CRLF)
  do part over parts
    out~append("--", mark, CRLF, part, CRLF)
  end
  out~append("--", mark, "--", CRLF)
  return out~string
halted:
  raise propagate

::routine isType
  signal on halt name halted
  use arg text
  parse var text main "/" sub ";" rest
  token = "!#$%&'*+-.^_`|~0123456789" || xrange("ALPHA")
  return main \== "" & sub \== "" & main~verify(token) == 0 & sub~strip("T")~verify(token) == 0 & -
         text~verify(ascii()) == 0 & text~length < 200 & text~pos("/") > 0
halted:
  raise propagate
::routine typeOf
  signal on halt name halted
  use arg name
  types = .context~package~local~smtpTypes
  if types == .nil then do
    types = .stringTable~new
    do line over .resources~types
      do extension over line~subWord(2)~makeArray(" ")
        types[extension] = line~word(1)
      end
    end
    .context~package~local~smtpTypes = types
  end
  extension = name~substr(name~lastPos(".") + 1)~lower
  if name~pos(".") > 0, types~hasIndex(extension) then return types[extension]
  return "application/octet-stream"
halted:
  raise propagate

-- Whether text is UTF-8 (RFC 3629). Each byte as its kind, and then each
-- first byte with its second, which is where the rules are, as what is missing:
-- p, one more; q, two. (1 MB: 1 ms if it is ASCII, 10 if not.)
::routine isUTF8
  signal on halt name halted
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
halted:
  raise propagate

::requires "oosockets.cls"
::options digits 18

::resource types
text/plain txt md rex cls log
text/csv csv
text/html html htm
text/calendar ics
application/json json
application/xml xml
application/pdf pdf
application/zip zip
application/gzip gz
application/rtf rtf
application/msword doc
application/vnd.ms-excel xls
application/vnd.ms-powerpoint ppt
application/vnd.openxmlformats-officedocument.wordprocessingml.document docx
application/vnd.openxmlformats-officedocument.spreadsheetml.sheet xlsx
application/vnd.openxmlformats-officedocument.presentationml.presentation pptx
application/vnd.oasis.opendocument.text odt
application/vnd.oasis.opendocument.spreadsheet ods
application/epub+zip epub
image/png png
image/jpeg jpg jpeg
image/gif gif
image/webp webp
image/svg+xml svg
audio/mpeg mp3
video/mp4 mp4
::END
