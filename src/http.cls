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


/* http.cls: an HTTP client for ooRexx, on oosockets.cls.

   r = .HTTP~get("https://www.rexxla.org/")
   if r~status == 200 then say r                -- the page

   r = .HTTP~post(url, .HTTP~json(order))       -- JSON, sent
   say r~json["id"]                             -- and received

   http = .HTTP~new                             -- with settings of its own, and
   http~timeout = 10                            -- connections that stay open
   http~headers["Authorization"] = "Bearer" token
   r = http~get(url)

   An answer is never an error, whatever its status. That there is none, or
   not a whole one, is: the condition USER HTTPError is thrown, and its
   ADDITIONAL, an HTTPFailure, says why. SYNTAX conditions are the program's
   own mistakes, as in oosockets.cls.

   HTTP/1.1 (RFC 9110 and RFC 9112), over TCP and TLS, directly or through a
   proxy. Not here: cookies kept between requests, compression, multipart
   forms, HTTP/2.                                                            */

/*============================================================================*/
/* HTTP: the client                                                           */
/*============================================================================*/
/* Its class methods make one request each, with the settings by default. An
   instance has settings, and keeps its connections to use them again; several
   activities may share it.                                                   */
::class HTTP public

/** get(url [, headers]) and the others: a request, an HTTPResponse. url is
    http:// or https://, a string or a URL; headers, an HTTPHeaders or any
    collection with names as indexes (an Array as a value: the field once for
    each item); body, a string, sent byte for byte, or an HTTPBody. */
::method get class unguarded
  use strict arg url, headers = .nil
  forward message("once") array("GET", url, .nil, headers)
::method head class unguarded
  use strict arg url, headers = .nil
  forward message("once") array("HEAD", url, .nil, headers)
::method post class unguarded
  use strict arg url, body, headers = .nil
  forward message("once") array("POST", url, body, headers)
::method put class unguarded
  use strict arg url, body, headers = .nil
  forward message("once") array("PUT", url, body, headers)
::method patch class unguarded
  use strict arg url, body, headers = .nil
  forward message("once") array("PATCH", url, body, headers)
-- (hides Class~delete, which takes a method away from a class)
::method delete class unguarded
  use strict arg url, headers = .nil
  forward message("once") array("DELETE", url, .nil, headers)
/** fetch(method, url [, body [, headers]]): any other method. (Not request:
    every object has one, which the interpreter itself uses.) */
::method fetch class unguarded
  use strict arg method, url, body = .nil, headers = .nil
  forward message("once") array(method, url, body, headers)
/** download(url, file [, headers]): get, with the body written to a file as
    it comes; the file is there only once all of it has come, with a 2xx
    status. With another the body is in the response, as get's. */
::method download class unguarded
  use strict arg url, file, headers = .nil
  forward message("once") array("GET", url, .nil, headers, file)

/** upgrade(url, protocol [, headers [, more]]): asks for the connection to
    change to another protocol (Upgrade), for what is built on this class, as
    websocket.cls. An Array: the HTTPResponse; if its status is 101, the
    socket, which is the caller's from now on, and the bytes that came after
    the answer; and the header fields that were sent. more: header fields that
    headers must not have. Redirects are not followed. */
::method upgrade unguarded
  use strict arg url, protocol, headers = .nil, more = .nil
  forward message("changing") array(url, protocol, headers, more)

::method once class private unguarded
  use arg method, url, body, headers, file = .nil
  http = self~new
  do
    r = http~perform(method, url, body, headers, file)
  catch c = syntax
    if c~code == 4.1 then raise halt
    throw propagate
  finally
    http~close
  end
  return r

/** json(object): an HTTPBody, application/json, made with json.cls. */
::method json class unguarded
  use strict arg object
  return .HTTPBody~new(jsonClass()~toJSON(object), "application/json")

/** form(collection): an HTTPBody, application/x-www-form-urlencoded, of a
    collection with names as indexes (an Array as a value: the name once for
    each item). Its string is also a URL's query: url"?".HTTP~form(t). */
::method form class unguarded
  use strict arg fields
  if \fields~hasMethod("supplier") then
    raise syntax 88.917 array("fields", "must be a collection with names as indexes; found" fields~string)
  text = .mutableBuffer~new
  do with index name item value over fields
    if \value~isA(.Array) then value = .array~of(value)
    do v over value
      if text~length > 0 then text~append("&")
      text~append(formEncoded(name), "=", formEncoded(v))
    end
  end
  return .HTTPBody~new(text~string, "application/x-www-form-urlencoded")

/** encodeHTML(text): text to put into a page, where <, >, &, " and ' mean
    themselves. */
::method encodeHTML class unguarded
  use strict arg text
  return text~string~changeStr("&", "&amp;")~changeStr("<", "&lt;")~changeStr(">", "&gt;") -
             ~changeStr('"', "&quot;")~changeStr("'", "&#39;")

/** new: a client with the settings by default. */
::method init
  expose headers timeout totalTimeout maxSize maxRedirects proxy tls idle tunnels
  use strict arg
  headers = .HTTPHeaders~new
  headers["User-Agent"] = "ooRexx/".RexxInfo~version
  timeout = 60
  totalTimeout = .nil
  maxSize = 104857600
  maxRedirects = 10
  proxy = "System"
  tls = .TLSOptions~new
  tls~resumption = .true
  idle = .array~new                            -- the connections that wait for more
  tunnels = .set~new                           -- proxies that want another logon than Basic

::method get unguarded
  use strict arg url, headers = .nil
  forward message("outer") array("GET", url, .nil, headers)
::method head unguarded
  use strict arg url, headers = .nil
  forward message("outer") array("HEAD", url, .nil, headers)
::method post unguarded
  use strict arg url, body, headers = .nil
  forward message("outer") array("POST", url, body, headers)
::method put unguarded
  use strict arg url, body, headers = .nil
  forward message("outer") array("PUT", url, body, headers)
::method patch unguarded
  use strict arg url, body, headers = .nil
  forward message("outer") array("PATCH", url, body, headers)
::method delete unguarded
  use strict arg url, headers = .nil
  forward message("outer") array("DELETE", url, .nil, headers)
::method fetch unguarded
  use strict arg method, url, body = .nil, headers = .nil
  forward message("outer") array(method, url, body, headers)
::method download unguarded
  use strict arg url, file, headers = .nil
  forward message("outer") array("GET", url, .nil, headers, file)

-- A HALT that arrives below comes here as Error 4.1: it is told as a HALT, to
-- the program (the methods above forward to this one, and are no longer there).
::method outer private unguarded
  use arg method, url, body, headers, file = .nil
  do
    r = self~perform(method, url, body, headers, file)
  catch c = syntax
    if c~code == 4.1 then raise halt
    throw propagate
  end
  return r

::method changing private unguarded
  expose headers timeout totalTimeout maxSize
  use arg url, protocol, extra, more
  u = .URL~new(url)
  fields = headers~copy
  extra = headersOf(extra); more = headersOf(more)
  do name over more~allIndexes~~appendAll(.array~of("Upgrade", "Connection", "Content-Length", "Transfer-Encoding"))
    if extra~hasIndex(name) then
      raise syntax 88.917 array("headers", "must not have" name", which is the client's to say")
  end
  fields~override(extra); fields~override(more)
  fields["Upgrade"] = protocol; fields["Connection"] = "Upgrade"
  run = .HTTPRun~new("GET", timeout, totalTimeout, maxSize, .nil)
  run~at("GET", u)
  conn = .nil; kept = .false
  do
    conn = self~connection(run, u, .false, .true)
    conn~upgrading = .true
    r = conn~ask(run, "GET", u, .nil, fields)
    kept = r~status == 101
  catch c = syntax
    if c~code == 4.1 then raise halt
    throw propagate
  finally
    if \kept, conn \== .nil then conn~drop
  end
  if kept then return .array~of(r, conn~socket, conn~rest, fields)
  return .array~of(r, .nil, "", fields)

/** close: closes the connections that wait for another request. The object
    may be used again. */
::method close
  expose idle
  use strict arg
  do conn over idle
    conn~drop
  end
  idle~empty

/** The header fields of every request, an HTTPHeaders; those of a request
    take their place, by name. */
::attribute headers get unguarded
::attribute headers set
  expose headers
  use strict arg value
  headers = headersOf(value)

/** The seconds that may pass without anything arriving, or being taken; also
    those that connecting may take. 60; .nil, no limit. */
::attribute timeout get unguarded
::attribute timeout set
  expose timeout
  use strict arg value
  timeout = secondsOf("timeout", value)

/** The seconds for a whole request, its redirects too. .nil, no limit. */
::attribute totalTimeout get unguarded
::attribute totalTimeout set
  expose totalTimeout
  use strict arg value
  totalTimeout = secondsOf("totalTimeout", value)

/** The bytes that a body in memory may have: 100 MB. Not for download. */
::attribute maxSize get unguarded
::attribute maxSize set
  expose maxSize
  use strict arg value
  maxSize = wholeOf("maxSize", value)

/** How many redirects are followed: 10. With 0 a redirect is returned. */
::attribute maxRedirects get unguarded
::attribute maxRedirects set
  expose maxRedirects
  use strict arg value
  maxRedirects = wholeOf("maxRedirects", value)

/** "System": what Network~proxiesFor says for each URL; or a proxy's URL, as
    TCPSocket~viaProxy takes it; or .nil, none. */
::attribute proxy get unguarded
::attribute proxy set
  expose proxy
  use strict arg value
  if value \== .nil then do
    if value~string~caselessEquals("System") then value = "System"
    else value = .URL~new(value)
  end
  proxy = value
  self~close

/** The TLSOptions of https:// (set them before the first request). */
::attribute tls get unguarded
::attribute tls set
  expose tls
  use strict arg value
  if \value~isA(.TLSOptions) then
    raise syntax 88.914 array("tls", "TLSOptions")
  tls = value
  self~close

-- A request and its redirects.
::method perform package unguarded
  expose headers timeout totalTimeout maxSize maxRedirects
  use arg method, url, body, extra, file
  method = method~string~upper
  if \isToken(method) | method == "CONNECT" then
    raise syntax 88.917 array("method", "must be the name of an HTTP method, and not CONNECT; found" visible(method))
  u = .URL~new(url)
  if wordPos(u~scheme, "http https") == 0 then
    raise syntax 88.917 array("url", 'must begin with "http://" or "https://"; found' shown(u))
  fields = headers~copy
  fields~override(headersOf(extra))
  do name over .array~of("Content-Length", "Transfer-Encoding")
    if fields~hasIndex(name) then
      raise syntax 88.917 array("headers", "must not have" name", which is the client's to say")
  end
  if body \== .nil then do
    if \body~isA(.String), \body~isA(.MutableBuffer), \body~hasMethod("makeString") then
      raise syntax 88.917 array("body", "must have a string value; found" body~string)
    type = "application/octet-stream"
    if body~isA(.HTTPBody) then type = body~type
    if \fields~hasIndex("Content-Type") then fields["Content-Type"] = type
    body = body~makeString
  end
  else if wordPos(method, "POST PUT PATCH") > 0 then body = ""
  run = .HTTPRun~new(method, timeout, totalTimeout, maxSize, file)
  passed = .array~new
  do forever
    r = self~exchange(run, method, u, body, fields)
    r~passed(passed)
    if wordPos(r~status, "301 302 303 307 308") == 0 | maxRedirects == 0 then return r
    place = r~headers["Location"]
    if place == .nil then return r
    if passed~items >= maxRedirects then run~fail("redirect", "more than" maxRedirects "redirects", r)
    do
      to = u~resolve(place)
    catch c = syntax
      if c~code == 4.1 then raise halt
      run~fail("redirect", "a redirect to what is no URL:" visible(place), r)
    end
    if wordPos(to~scheme, "http https") == 0 then
      run~fail("redirect", "a redirect to another protocol:" shown(to), r)
    if u~scheme == "https", to~scheme == "http" then
      run~fail("redirect", "a redirect from https:// to http://:" shown(to), r)
    if to~fragment == .nil then to~fragment = u~fragment
    if originOf(to) \== originOf(u) then do
      fields~remove("Authorization"); fields~remove("Cookie"); fields~remove("Host")
    end
    if r~status == 303 & method \== "HEAD" | wordPos(r~status, "301 302") > 0 & method == "POST" then do
      method = "GET"; body = .nil
      do name over fields~allIndexes
        if name~caselessStartsWith("Content-") then fields~remove(name)
      end
    end
    passed~append(shown(u))
    u = to
  end

-- One request and its answer, over a connection that waited or a new one.
::method exchange private unguarded
  use arg run, method, u, body, fields
  run~at(method, u)
  again = .true
  do forever
    conn = self~connection(run, u, again)
    kept = .false; r = .nil
    do
      r = conn~ask(run, method, u, body, fields)
      if conn~direct, r~status == 407, \basicAlone(r~headers) then do
        self~tunnel(conn~proxy)                -- its way is viaProxy's
        iterate
      end
      kept = conn~reusable
    catch c = user HTTPError
      -- a connection that waited may have been closed by the server meanwhile
      if again, conn~uses > 1, \conn~answered, c~additional~kind == "cut", -
         wordPos(method, "GET HEAD PUT DELETE OPTIONS TRACE") > 0 then do
        again = .false
        iterate
      end
      throw propagate
    finally
      if kept then self~keep(conn)
      else conn~drop
    end
    return r
  end

::method tunnel private
  expose tunnels
  use arg proxy
  tunnels~put(proxy)

-- A connection for u: one that waits, if waiting may be used, or a new one.
::method connection private unguarded
  expose proxy tls tunnels
  use arg run, u, waiting, tunnel = .false        -- tunnel: no proxy takes the request itself
  do
    select
      when proxy == .nil then proxies = .array~of(.nil)
      when proxy == "System" then proxies = .Network~proxiesFor(u~string, run~left)
      otherwise proxies = .array~of(proxy)
    end
  catch c = user SocketError
    run~socketFailed(c~additional, "proxy")
  end
  origin = originOf(u)
  if u~scheme == "https" then do
    key = origin
    do p over proxies; key ||= " "p~string; end
    conn = .nil
    if waiting then conn = self~waiting(key)
    if conn \== .nil then return conn
    do
      if proxies~items == 1, proxies[1] == .nil then s = .TLSSocket~new(u~host, u~port, tls, run~left)
      else s = .TLSSocket~viaProxy(proxies, u~host, u~port, tls, run~left)
    catch c = user SocketError
      run~socketFailed(c~additional, "connect")
    end
    return .HTTPConnection~new(s, key)
  end
  -- http://: an HTTP proxy takes the request itself, as from a browser; many
  -- do not open a tunnel to port 80
  do i = 1 to proxies~items
    p = proxies[i]; direct = .false
    if p \== .nil then do
      p = .URL~new(p)
      direct = \tunnel & wordPos(p~scheme, "http https") > 0 & \tunnels~hasItem(p~string)
    end
    if direct then key = "to" p~string
    else key = origin p~string
    conn = .nil
    if waiting then conn = self~waiting(key)
    if conn \== .nil then return conn
    do
      select
        when p == .nil then s = .TCPSocket~new(u~host, u~port, run~left)
        when \direct then s = .TCPSocket~viaProxy(p, u~host, u~port, run~left)
        when p~scheme == "https" then s = .TLSSocket~new(p~host, p~port, .TLSOptions~new, run~left)
        otherwise s = .TCPSocket~new(p~host, p~port, run~left)
      end
    catch c = user SocketError
      if i < proxies~items then iterate i
      if direct then run~socketFailed(c~additional, "proxy")
      run~socketFailed(c~additional, "connect")
    end
    conn = .HTTPConnection~new(s, key)
    if direct then conn~proxy = p
    return conn
  end

-- The newest connection that waits with this key; those that waited too long,
-- or that have something to read (their end, most often), are closed.
::method waiting private
  expose idle
  use arg key
  do i = idle~items to 1 by -1
    conn = idle[i]
    old = conn~age > 15
    if \old, conn~key \== key then iterate
    idle~delete(i)
    if \old, conn~quiet then return conn
    conn~drop
  end
  return .nil

-- At most 6 wait with the same key.
::method keep private
  expose idle
  use arg conn
  n = 0
  do i = idle~items to 1 by -1
    if idle[i]~age > 15 then do
      idle[i]~drop; idle~delete(i)
    end
    else if idle[i]~key == conn~key then n += 1
  end
  if n >= 6 then conn~drop
  else idle~append(conn)

/*============================================================================*/
/* HTTPResponse: what the server answered                                     */
/*============================================================================*/
/* What .HTTP returns; and what a handler of httpserver.cls returns, which
   makes it itself.                                                           */
::class HTTPResponse public
/** new(status [, body [, headers]]): a server's answer. status: 200 to 599;
    body: a string or an HTTPBody; headers, as in HTTP~get. */
::method init
  expose status reason version headers url body redirects
  use strict arg status, body = "", headers = .nil
  if \status~datatype("W") | status < 200 | status > 599 then
    raise syntax 88.917 array("status", "must be a whole number from 200 to 599; found" status~string)
  status += 0
  reason = reasonOf(status)
  headers = headersOf(headers)
  if body~isA(.HTTPBody), \headers~hasIndex("Content-Type") then headers["Content-Type"] = body~type
  if \body~isA(.String), \body~isA(.MutableBuffer), \body~hasMethod("makeString") then
    raise syntax 88.917 array("body", "must have a string value; found" body~string)
  body = body~makeString
  version = "1.1"; url = ""
  redirects = .array~new
/** redirect(url [, status]): an answer that sends the client to another URL,
    by default with 303: a GET, also after a POST. */
::method redirect class
  use strict arg url, status = 303
  if wordPos(status, "301 302 303 307 308") == 0 then
    raise syntax 88.917 array("status", "must be 301, 302, 303, 307 or 308; found" status~string)
  r = self~new(status)
  r~headers["Location"] = url~string
  return r
-- What a server answered.
::method came package
  expose status reason version headers url
  use arg status, reason, version, headers, url
/** The status, 200, and its text, "OK", which may be empty. */
::attribute status get
::attribute reason get
/** "1.1" or "1.0". */
::attribute version get
/** The header fields, an HTTPHeaders. */
::attribute headers get
/** The URL that answered, a string, after the redirects; without a user. */
::attribute url get
/** The URLs that redirected to it, an Array. */
::attribute redirects get
/** The bytes, never converted (see charset). Also the response's string. */
::attribute body get
::attribute body set package
::method passed package
  expose redirects
  use arg passed
  redirects = passed~copy
::method string
  expose body
  return body
::method makeString
  expose body
  return body
/** .true for a status from 200 to 299. */
::method ok
  expose status
  return status % 100 == 2
/** check: this response if ok is .true; if not, USER HTTPError, "status". */
::method check
  expose status reason url
  use strict arg
  if self~ok then return self
  call throwHTTP "status", (status reason)~strip "("url")", .nil, url, self, .true, .nil
/** json: the body, read with json.cls. Not JSON: USER HTTPError, "json". */
::method json
  expose body url
  use strict arg
  text = body
  if text~startsWith("EFBBBF"x) then text = text~substr(4)
  do
    value = jsonClass()~fromJSON(text)
  catch c = syntax
    if c~code == 4.1 then raise halt
    call throwHTTP "json", "the body is not JSON ("url")", .nil, url, self, .true, .nil
  end
  return value
/** The media type and the character set that Content-Type says, in
    lowercase; "" if it says none. */
::method contentType
  expose headers
  use strict arg
  type = headers["Content-Type"]
  if type == .nil then return ""
  parse var type type ";"
  return type~strip~lower
::method charset
  expose headers
  use strict arg
  type = headers["Content-Type"]
  if type == .nil then return ""
  parse var type ";" rest
  do while rest \== ""
    parse var rest name "=" rest
    name = name~strip~lower
    rest = rest~strip("L")
    if rest~left(1) == '"' then parse var rest '"' value '"' ";" rest
    else parse var rest value ";" rest
    if name == "charset" then return value~strip~lower
  end
  return ""

/*============================================================================*/
/* HTTPHeaders: header fields, in order, their names in any case              */
/*============================================================================*/
::class HTTPHeaders public
::method init
  expose fields
  use strict arg
  fields = .array~new
/** h[name]: the value; of a field that is there more than once, all of them
    with ", " between; .nil if it is not there. */
::method "[]"
  use strict arg name
  values = self~all(name)
  if values~isEmpty then return .nil
  return values~toString("L", ", ")
/** h[name] = value: the only one with this name. An Array: one for each. */
::method "[]="
  use strict arg value, name
  if \value~isA(.Array) then value = .array~of(value)
  do v over value
    call fieldChecked name, v
  end
  self~remove(name)
  do v over value
    self~add(name, v)
  end
/** add(name, value): one more, after those there are. */
::method add
  expose fields
  use strict arg name, value
  call fieldChecked name, value
  fields~append(.array~of(name~string, value~string~strip("B", "2009"x)))
/** all(name): an Array of each value, as Set-Cookie needs. */
::method all
  expose fields
  use strict arg name
  values = .array~new
  do f over fields
    if f[1]~caselessEquals(name) then values~append(f[2])
  end
  return values
::method remove
  expose fields
  use strict arg name
  do i = fields~items to 1 by -1
    if fields[i][1]~caselessEquals(name) then fields~delete(i)
  end
::method hasIndex
  use strict arg name
  return \self~all(name)~isEmpty
/** The names, each once, as first written. */
::method allIndexes
  expose fields
  use strict arg
  names = .array~new; seen = .set~new
  do f over fields
    if seen~hasItem(f[1]~lower) then iterate
    seen~put(f[1]~lower)
    names~append(f[1])
  end
  return names
::method makeArray
  use strict arg
  return self~allIndexes
/** How many fields there are, and a supplier of them all, in order. */
::method items
  expose fields
  use strict arg
  return fields~items
::method supplier
  expose fields
  use strict arg
  names = .array~new; values = .array~new
  do f over fields
    names~append(f[1]); values~append(f[2])
  end
  return .supplier~new(values, names)
::method copy
  use strict arg
  new = self~copy:super
  new~own
  return new
::method own private
  expose fields
  fields = fields~copy
/** The fields, one in each line. */
::method string
  expose fields
  use strict arg
  lines = .array~new
  do f over fields
    lines~append(f[1]":" f[2])
  end
  return lines~toString
-- other's fields take the place of those with the same name.
::method override package
  use arg other
  do name over other~allIndexes
    self[name] = other~all(name)
  end

/*============================================================================*/
/* HTTPBody: a body and its media type                                        */
/*============================================================================*/
::class HTTPBody public
/** new(text, type): HTTP~json and HTTP~form make them too. */
::method init
  expose text type
  use strict arg text, type
  text = text~string; type = type~string
  call fieldChecked "Content-Type", type
::attribute type get
::method string
  expose text
  return text
::method makeString
  expose text
  return text

/*============================================================================*/
/* HTTPFailure: why there is no answer                                        */
/*============================================================================*/
/* The ADDITIONAL of USER HTTPError. Its string is the condition's text.      */
::class HTTPFailure public
::method init
  expose kind text method url response mayHaveActed cause
  use arg kind, text, method, url, response, mayHaveActed, cause
/** "name", the host is not known; "connect"; "proxy"; "tls"; "timeout";
    "cut", the answer ended early; "protocol", it is not HTTP; "size", it is
    larger than maxSize; "redirect"; "file", download's could not be written;
    and, from HTTPResponse, "status" (check) and "json". */
::attribute kind get
::attribute text get
/** The request: its method (.nil from HTTPResponse), and its URL, without a
    user. */
::attribute method get
::attribute url get
/** The HTTPResponse, as far as it came; .nil if nothing did. */
::attribute response get
/** .false if the server cannot have received the request: then it may be
    made again, a POST too. */
::attribute mayHaveActed get
/** The SocketFailure of oosockets.cls below this; .nil if there is none. */
::attribute cause get
::method string
  expose text
  return text
::method makeString
  expose text
  return text

/*============================================================================*/
/* HTTPRun: a request under way (its limits, and what its failures say)       */
/*============================================================================*/
::class HTTPRun
::method init
  expose method timeout totalTimeout maxSize file sent started host url
  use arg method, timeout, totalTimeout, maxSize, file
  sent = .false
  started = time("F")
::attribute maxSize get
::attribute file get
::attribute sent
::attribute host get
::attribute url get
::method at
  expose method host url sent
  use arg method, u
  host = u~host
  url = shown(u)
  sent = .false
-- The seconds that the next step may take; .nil, no limit.
::method left
  expose timeout totalTimeout started host
  if totalTimeout == .nil then return timeout
  left = totalTimeout - (time("F") - started) / 1000000
  if left <= 0 then self~late
  if timeout == .nil then return left
  return min(left, timeout)
-- Too late: which of the two limits it was.
::method late
  expose timeout totalTimeout started host
  use arg response = .nil, cause = .nil
  if totalTimeout \== .nil, (time("F") - started) / 1000000 >= totalTimeout - 0.01 then
    self~fail("timeout", "no whole answer from" host "in" totalTimeout "seconds", response, cause)
  if response == .nil then self~fail("timeout", "no answer from" host "in" timeout "seconds", response, cause)
  self~fail("timeout", "nothing more from" host "in" timeout "seconds", response, cause)
::method fail
  expose method url sent
  use arg kind, text, response = .nil, cause = .nil
  call throwHTTP kind, text, method, url, response, sent, cause
-- A SocketError of a connection that could not be made; kind, if what failed
-- does not say a better one.
::method socketFailed
  use arg failure, kind
  select
    when failure~layer == "PROXY" then kind = "proxy"
    when failure~kind == "TIMEOUT" then kind = "timeout"
    when kind == "proxy" then nop
    when failure~layer == "TLS" then kind = "tls"
    when failure~kind == "NAME" then kind = "name"
    otherwise nop
  end
  self~fail(kind, failure~text, .nil, failure)

/*============================================================================*/
/* HTTPConnection: a connection, and a request and its answer over it         */
/*============================================================================*/
::class HTTPConnection
::method init
  expose s key rest proxy uses reusable answered since upgrading
  upgrading = .false
  use arg s, key
  rest = ""
  proxy = .nil                                 -- an HTTP proxy that takes requests itself
  uses = 0
  reusable = .false; answered = .false
  since = time("F")
::attribute upgrading set
::attribute rest get
::method socket
  expose s
  return s
::attribute key get
::attribute uses get
::attribute reusable get
::attribute answered get
::method "proxy="
  expose proxy
  use arg proxy
::method proxy
  expose proxy
  return proxy~string
::method direct
  expose proxy
  return proxy \== .nil
-- The seconds since the last answer.
::method age
  expose since
  return (time("F") - since) / 1000000
-- Nothing to read: a server that closed it, or that says what nobody asked.
::method quiet
  expose s
  do
    return \s~readable(0)
  catch user SocketError
    return .false
  end
::method drop
  expose s
  s~abort

::method ask
  expose s rest proxy uses reusable answered since
  use arg run, method, u, body, fields
  uses += 1
  reusable = .false; answered = .false
  target = u~path
  if u~query \== .nil then target ||= "?"u~query
  host = authorityOf(u)
  if proxy \== .nil then target = "http://"host || target
  CRLF = "0D0A"x
  head = .mutableBuffer~new(method target "HTTP/1.1" || CRLF)
  -- (Host first, as RFC 9110 asks)
  if \fields~hasIndex("Host") then head~append("Host: ", host, CRLF)
  else head~append("Host: ", fields["Host"], CRLF)
  do with index name item value over fields
    if \name~caselessEquals("Host") then head~append(name, ": ", value, CRLF)
  end
  if \fields~hasIndex("Accept") then head~append("Accept: */*", CRLF)
  if \fields~hasIndex("Accept-Encoding") then head~append("Accept-Encoding: identity", CRLF)
  if u~user \== .nil, \fields~hasIndex("Authorization") then
    head~append("Authorization: ", basic(u), CRLF)
  if proxy \== .nil, proxy~user \== .nil, \fields~hasIndex("Proxy-Authorization") then
    head~append("Proxy-Authorization: ", basic(proxy), CRLF)
  if body \== .nil then head~append("Content-Length: ", body~length, CRLF)
  head~append(CRLF)
  run~sent = .true
  -- in pieces: the time is for each one
  if body == .nil then body = ""
  written = self~write(run, head~string || body~left(min(body~length, 65536)))
  do at = 65537 to body~length by 262144 while written
    written = self~write(run, body~substr(at, min(262144, body~length - at + 1)))
  end
  -- a server may answer, and close, before it has taken it all: still its answer
  r = self~readAnswer(run, method, \written)
  reusable = reusable & written & rest == "" & \closes(fields)
  since = time("F")
  return r

::method write private
  expose s
  use arg run, text
  s~writeTimeout = run~left
  do
    s~charOut(text)
  catch notready
    if s~failure~kind == "TIMEOUT" then run~late(.nil, s~failure)
    return .false
  end
  return .true

-- Something more in rest; .false at the end of the connection. r, the answer
-- as far as it came.
::method more private
  expose s rest answered
  use arg run, r = .nil
  s~readTimeout = run~left
  got = ""
  do
    got = s~read(65536)
  catch notready
    f = s~failure
    if s~description~pos("EOF") == 0, f \== .nil then do
      if f~kind == "TIMEOUT" then run~late(r, f)
      if r == .nil, \answered then run~fail("cut", run~host "closed the connection without an answer ("f~text")", r, f)
      run~fail("cut", "the answer of" run~host "was cut short ("f~text")", r, f)
    end
  end
  if got == "" then return .false
  answered = .true
  rest ||= got
  return .true

-- A line of the head, without its end. left, the bytes that the head, or the
-- sizes of the chunks, may still have.
::method line private
  expose rest left answered
  use arg run, r = .nil
  from = 1
  do forever
    p = rest~pos("0A"x, from)
    if p > 0 then leave
    from = rest~length + 1
    if from > left then run~fail("protocol", "the head of the answer of" run~host "is too long", r)
    if \self~more(run, r) then do
      if \answered then run~fail("cut", run~host "closed the connection without an answer", r)
      run~fail("cut", "the answer of" run~host "was cut short", r)
    end
  end
  if p > left then run~fail("protocol", "the head of the answer of" run~host "is too long", r)
  left -= p
  text = rest~left(p - 1)
  rest = rest~substr(p + 1)
  if text~right(1) == "0D"x then text = text~left(text~length - 1)
  return text

::method readAnswer private
  expose s rest left reusable upgrading
  use arg run, method, broken
  left = 65536
  do until status >= 200
    line = self~line(run)
    parse var line protocol 9 blank 10 status 13 reason
    if protocol~left(7) \== "HTTP/1." | protocol~right(1)~verify("0123456789") > 0 | blank \== " " | -
       status~length \== 3 | status~verify("0123456789") > 0 | status < 100 | reason~left(1) \== " " & reason \== "" then
      run~fail("protocol", "what" run~host "answered is not HTTP/1.1:" visible(line))
    status += 0
    if status == 101 then
      if upgrading then do
        r = .HTTPResponse~new(200)
        r~came(status, reason~strip, "1.1", self~readFields(run), run~url)
        return r
      end
      else run~fail("protocol", run~host "changed to another protocol, which nobody asked for")
    headers = self~readFields(run)
  end
  version = "1."protocol~right(1)
  if version \== "1.0" then version = "1.1"
  r = .HTTPResponse~new(min(status, 599))
  r~came(status, reason~strip, version, headers, run~url)
  -- how long the body is (RFC 9112, 6.3)
  size = .nil; chunked = .false
  if method == "HEAD" | status == 204 | status == 304 then size = 0
  else do
    coding = headers["Transfer-Encoding"]
    lengths = headers["Content-Length"]
    if coding \== .nil then do
      if lengths \== .nil then
        run~fail("protocol", "the answer of" run~host "has both Content-Length and Transfer-Encoding", r)
      if \coding~caselessEquals("chunked") | version == "1.0" then
        run~fail("protocol", "the answer of" run~host "has a Transfer-Encoding that was not asked for:" visible(coding), r)
      chunked = .true
    end
    else if lengths \== .nil then do
      do n over lengths~makeArray(",")
        n = n~strip
        if n == "" | n~verify("0123456789") > 0 | n~length > 17 then
          run~fail("protocol", "the answer of" run~host "has a Content-Length that is no length:" visible(lengths), r)
        n += 0
        if size \== .nil, n \== size then
          run~fail("protocol", "the answer of" run~host "has two lengths:" visible(lengths), r)
        size = n
      end
    end
  end
  sink = .HTTPSink~new(run, r)
  do
    select
      when chunked then self~readChunks(run, r, sink)
      when size == .nil then do
        do until \self~more(run, r)
          sink~take(rest); rest = ""
        end
      end
      otherwise
        sink~expect(size)
        self~readBytes(run, r, sink, size)
    end
    sink~done
  finally
    sink~give
  end
  again = headers["Connection"]
  if again == .nil then again = ""
  again = ","again~space(0)~lower","
  reusable = (size \== .nil | chunked) & again~pos(",close,") == 0 & -
             (version == "1.1" | again~pos(",keep-alive,") > 0)
  return r

::method readBytes private
  expose rest
  use arg run, r, sink, n
  do while n > 0
    if rest == "", \self~more(run, r) then run~fail("cut", "the answer of" run~host "was cut short:" n "bytes did not come", r)
    k = min(n, rest~length)
    sink~take(rest~left(k))
    rest = rest~substr(k + 1)
    n -= k
  end

::method readChunks private
  expose rest left
  use arg run, r, sink
  do forever
    left = 4096
    line = self~line(run, r)
    parse var line n ";"
    n = n~strip("T", "2009"x)
    if n == "" | n~verify("0123456789abcdefABCDEF") > 0 | n~strip("L", "0")~length > 13 then
      run~fail("protocol", "the answer of" run~host "has a chunk without a length:" visible(line), r)
    n = n~x2d
    if n == 0 then leave
    self~readBytes(run, r, sink, n)
    if self~line(run, r) \== "" then
      run~fail("protocol", "the answer of" run~host "has a chunk longer than it says", r)
  end
  left = 65536
  do until self~line(run, r) == ""             -- the trailer, if any
  end

-- The header fields, to the empty line.
::method readFields private
  use arg run
  headers = .HTTPHeaders~new
  name = .nil
  do forever
    line = self~line(run)
    if line == "" | line~left(1) \== " " & line~left(1) \== "09"x then do
      if name \== .nil then headers~add(name, value)
      if line == "" then return headers
      parse var line name ":" value
      if line~pos(":") == 0 | \isToken(name) then
        run~fail("protocol", "the answer of" run~host "has a header field that is none:" visible(line))
    end
    else do                                     -- it goes on in this line (obsolete)
      if name == .nil then run~fail("protocol", "the answer of" run~host "has a header field that is none:" visible(line))
      value = value~strip("T") line~strip
    end
    if \isValue(value) then
      run~fail("protocol", "the answer of" run~host "has a control character in a header field:" visible(name))
  end

/* Where a body goes: to memory, or to download's file.                       */
::class HTTPSink
::method init
  expose run r data file partial size
  use arg run, r
  data = .mutableBuffer~new; size = 0
  file = .nil; partial = .nil
  if run~file \== .nil, r~ok then do
    do i = 1 to 100 until \SysFileExists(partial)
      partial = run~file"."random(100000, 999999)".part"
    end
    file = .stream~new(partial)
    if file~open("write replace") \== "READY:" then do
      why = file~description
      file = .nil
      run~fail("file", "the file cannot be written:" partial "("why")", r)
    end
  end
-- A length said before: too long is known already.
::method expect
  expose run r file
  use arg n
  if file == .nil, n > run~maxSize then
    run~fail("size", "the answer of" run~host "is larger than" run~maxSize "bytes ("n")", r)
::method take
  expose run r data file partial size
  use arg bytes
  if file \== .nil then do
    wrong = 1
    do
      wrong = file~charOut(bytes)
    catch notready
      nop
    end
    if wrong \== 0 then run~fail("file", "the file cannot be written:" partial "("file~description")", r)
    return
  end
  size += bytes~length
  if size > run~maxSize then
    run~fail("size", "the answer of" run~host "is larger than" run~maxSize "bytes", r)
  data~append(bytes)
::method done
  expose run r file partial
  if file == .nil then return
  file~close
  file = .nil
  target = run~file~string
  if SysFileMove(partial, target) \== 0 then do
    call SysFileDelete target
    if SysFileMove(partial, target) \== 0 then run~fail("file", "the file cannot be written:" target, r)
  end
  partial = .nil
-- At the end, whatever it was: what came, and no file by halves.
::method give
  expose r data file partial
  r~body = data~string
  if file \== .nil then file~close
  if partial \== .nil then call SysFileDelete partial

/*============================================================================*/
/* Routines                                                                   */
/*============================================================================*/
::routine throwHTTP
  use arg kind, text, method, url, response, mayHaveActed, cause
  throw user HTTPError description (text) -
    additional (.HTTPFailure~new(kind, text, method, url, response, mayHaveActed, cause))

-- json.cls, from the first time it is needed.
::routine jsonClass
  return .context~package~loadPackage("json.cls")~findClass("JSON")

-- What RFC 9110 and its companions call a status; "" for the others.
::routine reasonOf
  use arg status
  names = .context~package~local~httpReasons
  if names == .nil then do
    names = .stringTable~new
    do line over .resources~reasons
      names[line~word(1)] = line~subWord(2)
    end
    .context~package~local~httpReasons = names
  end
  if names~hasIndex(status) then return names[status]
  return ""

::routine headersOf
  use arg value
  if value == .nil then return .HTTPHeaders~new
  if value~isA(.HTTPHeaders) then return value~copy
  if value~isA(.String) | \value~hasMethod("supplier") then
    raise syntax 88.917 array("headers", "must be an HTTPHeaders, or a collection with names as indexes; found" value~string)
  new = .HTTPHeaders~new
  do with index name item v over value
    new[name] = v
  end
  return new

::routine fieldChecked
  use arg name, value
  if \isToken(name~string) then
    raise syntax 88.917 array("name", "must be the name of a header field; found" visible(name~string))
  if \isValue(value~string) then
    raise syntax 88.917 array("value", "must have no control characters; found" visible(value~string))

-- RFC 9110's token: a method, a header field's name.
::routine isToken
  use arg text
  return text \== "" & text~verify("!#$%&'*+-.^_`|~0123456789" || xrange("ALPHA")) == 0
::routine isValue
  use arg text
  return text~verify(xrange("00"x, "08"x) || xrange("0A"x, "1F"x) || "7F"x, "M") == 0

::routine secondsOf
  use arg name, value
  if value == .nil then return value
  if \value~datatype("N") | value <= 0 then
    raise syntax 88.917 array(name, "must be .nil or a number of seconds above 0; found" value~string)
  return value + 0
::routine wholeOf
  use arg name, value
  if \value~datatype("W") | value < 0 then
    raise syntax 88.917 array(name, "must be 0 or a positive whole number; found" value~string)
  return value + 0

-- What came from outside, for a message.
::routine visible
  use arg text
  if text~length > 60 then text = text~left(60)"..."
  return text~translate("?"~copies(33), xrange("00"x, "1F"x) || "7F"x)

-- A URL for a message: never with its user and password.
::routine shown
  use arg u
  u = u~copy
  u~user = .nil
  return u~string

-- host[:port], as the Host field has them.
::routine authorityOf
  use arg u
  parse value u~host with host "%"             -- a zone is only this machine's
  if host~pos(":") > 0 then host = "["host"]"
  if u~port == 80 & u~scheme == "http" | u~port == 443 & u~scheme == "https" then return host
  return host":"u~port
::routine originOf
  use arg u
  return u~scheme"://"u~host":"u~port

::routine basic
  use arg u
  password = u~password
  if password == .nil then password = ""
  return "Basic" (u~user":"password)~encodeBase64

-- Whether the program asked for the connection to be closed.
::routine closes
  use arg fields
  value = fields["Connection"]
  return value \== .nil & (","value~string~space(0)~lower",")~pos(",close,") > 0

-- Whether Basic is the only logon that a proxy's 407 offers.
::routine basicAlone
  use arg headers
  offers = headers~all("Proxy-Authenticate")
  do offer over offers
    if \offer~word(1)~caselessEquals("Basic") then return .false
  end
  return .true

-- A name or a value of a form: a blank is "+".
::routine formEncoded
  use arg text
  return .URL~encode(text~string, "*")~changeStr("%20", "+")

::requires "oosockets.cls"
::options digits 18

::resource reasons
200 OK
201 Created
202 Accepted
203 Non-Authoritative Information
204 No Content
205 Reset Content
206 Partial Content
300 Multiple Choices
301 Moved Permanently
302 Found
303 See Other
304 Not Modified
307 Temporary Redirect
308 Permanent Redirect
400 Bad Request
401 Unauthorized
402 Payment Required
403 Forbidden
404 Not Found
405 Method Not Allowed
406 Not Acceptable
408 Request Timeout
409 Conflict
410 Gone
411 Length Required
412 Precondition Failed
413 Content Too Large
414 URI Too Long
415 Unsupported Media Type
416 Range Not Satisfiable
417 Expectation Failed
421 Misdirected Request
422 Unprocessable Content
426 Upgrade Required
428 Precondition Required
429 Too Many Requests
431 Request Header Fields Too Large
451 Unavailable For Legal Reasons
500 Internal Server Error
501 Not Implemented
502 Bad Gateway
503 Service Unavailable
504 Gateway Timeout
505 HTTP Version Not Supported
::END

