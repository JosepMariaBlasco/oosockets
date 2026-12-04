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

/* socket.cls on ooSockets -- DRAFT of 1 December 2026, for review

   The classes Socket, InetAddress and HostInfo of socket.cls, with the
   methods and results rxsock.pdf (chapter 6, "Socket Class Reference")
   documents, built on oosockets.cls instead of the RxSock functions. A
   program that requires socket.cls (or streamsocket.cls, or smtp.cls) runs
   unchanged.

   Rules this draft follows:
   - What the documentation says, and where it says nothing, what the
     original socket.cls did.  Where the original contradicts its own
     documentation, the documentation wins.
   - IPv4 only, as the original: names are resolved to IPv4 addresses, and
     INADDR_ANY means 0.0.0.0.
   - The number of a socket (Socket~string, .Socket~new(number)) is a
     number this package hands out, not a handle of the operating system.
   - Results as before: 0 or -1, a value or .nil; the reason of a failure
     in errno, with RxSock's names (ECONNREFUSED, EWOULDBLOCK, ...).

   Some methods need additions to ooSockets that are proposed but not yet
   made (P1, P2, P3, P4, P7, P8, P10, P11 in "ooRexx 5.3.0beta sockets:
   RxSock, socket.cls and ooSockets").  They test for them with hasMethod;
   until they exist, each method says at its comment what it does instead,
   or raises SYNTAX 98.900 naming the proposal it needs.

   New, not in the original: the method ooSocket returns the ooSockets
   object behind a Socket, for programs that move to ooSockets step by
   step (e.g. to start TLS on a connection made with socket.cls).        */

-- The original socket.cls loads the RxSock functions (::requires "rxsock"
-- LIBRARY), and programs that require it may call them directly (e.g.
-- SockGetHostByAddr). This class does not need them; it loads them, when
-- they are there, only so that such programs keep working.
.context~package~loadLibrary("rxsock")      -- .false, and nothing else, without RxSock
return

::requires "oosockets.cls" namespace oos


/*============================================================================*/
/* SocketOptions: the names and values the classes accept (not public)        */
/*============================================================================*/

::class SocketOptions

::method activate class
  expose optionNames domainNames domainTypes protocols families defaults
  optionNames = .set~of('SO_BROADCAST', 'SO_DEBUG', 'SO_DONTROUTE', 'SO_ERROR',,
                      'SO_KEEPALIVE', 'SO_LINGER', 'SO_OOBINLINE', 'SO_RCVBUF',,
                      'SO_RCVLOWAT', 'SO_RCVTIMEO', 'SO_REUSEADDR', 'SO_SNDBUF',,
                      'SO_SNDLOWAT', 'SO_SNDTIMEO', 'SO_TYPE', 'SO_USELOOPBACK')
  domainNames = .set~of('AF_INET')
  families = domainNames
  domainTypes = .set~of('SOCK_STREAM', 'SOCK_DGRAM', 'SOCK_RAW')
  protocols = .set~of(0, 'IPPROTO_UDP', 'IPPROTO_TCP')
  -- what getOption returns for an option that was not set, when there is
  -- no system socket yet to ask (the systems' own defaults)
  defaults = .directory~new
  defaults["SO_BROADCAST"] = 0
  defaults["SO_DEBUG"] = 0
  defaults["SO_DONTROUTE"] = 0
  defaults["SO_KEEPALIVE"] = 0
  defaults["SO_LINGER"] = "0 0"
  defaults["SO_OOBINLINE"] = 0
  defaults["SO_RCVLOWAT"] = 1
  defaults["SO_SNDLOWAT"] = 1
  defaults["SO_RCVTIMEO"] = 0
  defaults["SO_SNDTIMEO"] = 0
  defaults["SO_REUSEADDR"] = 0

::attribute optionNames GET CLASS
::attribute domainNames GET CLASS
::attribute domainTypes GET CLASS
::attribute protocols   GET CLASS
::attribute families    GET CLASS
::attribute defaults    GET CLASS


/*============================================================================*/
/* Socket                                                                     */
/*============================================================================*/

::class Socket public

/* ---- class methods: hosts ------------------------------------------------ */

/** Returns a HostInfo for an IPv4 address.
    @param hostaddr  a dotted decimal address
*/
::method getHostByAddr class
  use strict arg hostaddr
  return .HostInfo~new(hostaddr)

/** Returns a HostInfo for a host name.
    @param hostname  the name of a host
*/
::method getHostByName class
  use strict arg hostname
  return .HostInfo~new(hostname)

/** Returns this machine's IPv4 address, dotted decimal.  With ooSockets'
    localAddresses (P11) the first that is not a loopback address; without
    it the first IPv4 address of this machine's name; else 127.0.0.1.
*/
::method getHostId class
  use strict arg
  if oos:Socket~hasMethod("localAddresses") then do          -- P11
    do a over oos:Socket~localAddresses
      if isIPv4(a) then if \a~startsWith("127.") then return a
    end
  end
  addresses = ipv4Of(self~getHostName)
  if addresses~items > 0 then return addresses[1]
  return "127.0.0.1"

/** Returns this machine's name.  With ooSockets' localHostName (P11) from
    there, without it from the command hostname, which Windows, macOS and
    Linux have.
*/
::method getHostName class
  use strict arg
  if oos:Socket~hasMethod("localHostName") then return oos:Socket~localHostName   -- P11
  address path "hostname" with output stem out.
  if out.0 > 0 then return out.1~strip
  return ""

/* ---- making one ---------------------------------------------------------- */

/** new([domain [, type [, protocol]]]) makes a socket; new(number) gives
    another Socket object for a socket this package made.
    @param domain    AF_INET (the default)
    @param type      SOCK_STREAM (the default) or SOCK_DGRAM; SOCK_RAW is
                     accepted, but ooSockets has no raw sockets, so every
                     operation then fails with errno ESOCKTNOSUPPORT
    @param protocol  0 (the default), IPPROTO_TCP or IPPROTO_UDP
*/
::method init
  expose core errno
  errno = "0"
  if arg() = 1 then do                         -- an existing socket, by its number
    use strict arg number
    .validate~positiveWholeNumber('socket', number)
    core = .SocketCore~find(number)
    if core == .nil then do                    -- not one of this package's numbers
      core = .SocketCore~new("SOCK_STREAM", "UNKNOWN", "ENOTSOCK", number)
      errno = "ENOTSOCK"
    end
    return
  end
  use strict arg domain = 'AF_INET', type = 'SOCK_STREAM', protocol = 0
  domain = domain~upper()
  type = type~upper()
  protocol = protocol~upper()
  if .SocketOptions~domainNames~hasItem(domain) = .false then ,
    raise syntax 93.914 array ('domain', .SocketOptions~domainNames~makearray~toString, domain)
  if .SocketOptions~domainTypes~hasItem(type) = .false then ,
    raise syntax 93.914 array ('type', .SocketOptions~domainTypes~makearray~toString, type)
  if .SocketOptions~protocols~hasItem(protocol) = .false then ,
    raise syntax 93.914 array ('protocol', .SocketOptions~protocols~makearray~toString, protocol)
  select
    when type == "SOCK_RAW" then reason = "ESOCKTNOSUPPORT"
    when type == "SOCK_STREAM" & protocol == "IPPROTO_UDP" then reason = "EPROTONOSUPPORT"
    when type == "SOCK_DGRAM" & protocol == "IPPROTO_TCP" then reason = "EPROTONOSUPPORT"
    otherwise reason = ""
  end
  if reason == "" then core = .SocketCore~new(type, "NEW")
  else do
    core = .SocketCore~new(type, "INVALID", reason)
    errno = reason
  end

/** Closes the socket when the object is no longer used. */
::method uninit
  expose core
  if \var("core") then return                  -- init failed before
  if core~kind \== "CLOSED" & core~kind \== "UNKNOWN" & core~kind \== "INVALID" then self~close

/* ---- attributes ---------------------------------------------------------- */

/** The reason of the last failure, as RxSock names it ("0" after success). */
::attribute errno get

/** The socket's number (-1 once closed). */
::method string unguarded
  expose core
  if core~kind == "CLOSED" then return -1
  return core~number

/** New: the ooSockets object behind this socket (an oos:Socket,
    oos:ServerSocket or oos:UDPSocket), or .nil before bind, listen or connect.
*/
::method ooSocket unguarded
  expose core
  return core~ooSocket

/* ---- server -------------------------------------------------------------- */

/** bind(address): binds the socket to a local address and port.  A TCP
    socket listens from here on (ooSockets has no bound socket that does
    not listen), so the address is checked here, as bind() checks it, and
    getSockName works; connect afterwards turns it into a client leaving
    from that address and port (P7).
    @param address  an InetAddress (INADDR_ANY: every IPv4 address)
    @return 0, or -1 and errno
*/
::method bind
  expose core errno
  use strict arg address
  .validate~classType('hostaddr', address, .InetAddress)
  if self~unusable then return -1
  if core~ooSocket \== .nil | core~bindAddress \== .nil then do
    errno = "EINVAL"                           -- bound already
    return -1
  end
  host = anyToZero(address~address)
  do
    if core~type == "SOCK_DGRAM" then do
      core~ooSocket = oos:UDPSocket~new(address~port, host)
      core~kind = "DATAGRAM"
    end
    else do
      core~ooSocket = oos:ServerSocket~new(address~port, host)
      core~kind = "BOUND"
    end
    core~applyOptions
  catch c = syntax 48.900
    errno = errorName(c)
    return -1
  end
  core~bindAddress = address
  errno = "0"
  return 0

/** listen(backlog): turns the socket into a listening socket.  Without a
    bind before, it listens on every IPv4 address, on a port the system
    chooses (as listen() does).  After bind the socket listens already, and
    backlog is not applied again.
    @param backlog  how many connections may wait for accept
    @return 0, or -1 and errno
*/
::method listen
  expose core errno
  use strict arg backlog
  .validate~nonNegativeWholeNumber('backlog', backlog)
  if self~unusable then return -1
  if core~type \== "SOCK_STREAM" then do
    errno = "EOPNOTSUPP"
    return -1
  end
  select
    when core~kind == "BOUND" | core~kind == "LISTENING" then nop
    when core~kind == "NEW" then do
      do
        core~ooSocket = oos:ServerSocket~new(0, "0.0.0.0", backlog)
        core~applyOptions
      catch c = syntax 48.900
        errno = errorName(c)
        return -1
      end
    end
    otherwise                                  -- connected
      errno = "EINVAL"
      return -1
  end
  core~kind = "LISTENING"
  errno = "0"
  return 0

/** Waits for a client and returns a new Socket for it, or .nil (errno set):
    EWOULDBLOCK in non-blocking mode (ioctl FIONBIO) or after SO_RCVTIMEO.
    The new socket gets the options set on this one.
*/
::method accept unguarded
  expose core errno
  use strict arg
  if self~unusable then return .nil
  if core~kind \== "LISTENING" then do
    errno = "EINVAL"                           -- as accept() before listen()
    return .nil
  end
  server = core~ooSocket
  server~acceptTimeout = core~waitLimit
  do
    client = server~accept
  catch c = syntax 48.900
    errno = errorName(c)
    return .nil
  end
  if client == .nil then do
    errno = "EWOULDBLOCK"
    return .nil
  end
  accepted = .SocketCore~new("SOCK_STREAM", "CONNECTED")
  accepted~ooSocket = client
  do with index name item value over core~options      -- inherited, as on most systems
    accepted~options[name] = value
  end
  accepted~applyOptions
  errno = "0"
  return self~class~new(accepted~number)

/* ---- client -------------------------------------------------------------- */

/** connect(address): connects a TCP socket to a server, or sets the peer
    of a UDP socket (the null address 0.0.0.0, port 0, removes it: P8; as
    SockConnect documents, that returns -1 with errno EADDRNOTAVAIL).  In
    non-blocking mode the connection is made before connect returns, which
    is one of the results a non-blocking connect() may have.
    @param address  an InetAddress
    @return 0, or -1 and errno
*/
::method connect
  expose core errno
  use strict arg address
  .validate~classType('hostaddr', address, .InetAddress)
  if self~unusable then return -1
  if core~type == "SOCK_DGRAM" then return self~connectDatagram(address)
  if core~kind == "CONNECTED" then do
    errno = "EISCONN"
    return -1
  end
  if core~kind == "LISTENING" then do
    errno = "EINVAL"
    return -1
  end
  local = core~bindAddress                     -- .nil without bind
  if core~kind == "BOUND" then do              -- the listening socket bind made
    core~ooSocket~close
    core~ooSocket = .nil
    core~kind = "NEW"
  end
  do
    if local == .nil then core~ooSocket = oos:Socket~new(address~address, address~port)
    else core~ooSocket = connectFrom(address, local)
    core~kind = "CONNECTED"
    core~applyOptions
  catch c = syntax 48.900
    errno = errorName(c)
    return -1
  end
  errno = "0"
  return 0

-- connect for a UDP socket (see connect)
::method connectDatagram private
  expose core errno
  use arg address
  do
    if core~ooSocket == .nil then do                 -- IPv4, a port the system chooses
      core~ooSocket = oos:UDPSocket~new(0, "0.0.0.0")
      core~kind = "DATAGRAM"
      core~applyOptions
    end
    if anyToZero(address~address) == "0.0.0.0" & address~port = 0 then do
      if \core~ooSocket~hasMethod("disconnect") then ,                    -- P8
        raise syntax 98.900 array("socket.cls: connect to the null address needs ooSockets' UDPSocket~disconnect (proposal P8)")
      core~ooSocket~disconnect
      errno = "EADDRNOTAVAIL"
      return -1
    end
    core~ooSocket~connect(address~address, address~port)
  catch c = syntax 48.900
    errno = errorName(c)
    return -1
  end
  errno = "0"
  return 0

/* ---- data ---------------------------------------------------------------- */

/** send(data): sends data; on a UDP socket as one datagram to the peer set
    with connect.
    @return the number of bytes sent (all of them: ooSockets sends
            everything), or -1 and errno
*/
::method send unguarded
  expose core errno
  use strict arg data
  if self~unusable then return -1
  data = data~string
  select
    when core~kind == "CONNECTED" then do
      stream = core~ooSocket
      do
        stream~charOut(data)
      catch notready
        errno = streamError(stream~description)
        return -1
      end
    end
    when core~kind == "DATAGRAM" then do
      if \core~ooSocket~connected then do
        errno = "EDESTADDRREQ"
        return -1
      end
      do
        core~ooSocket~send(data)
      catch c = syntax 48.900
        errno = errorName(c)
        return -1
      end
    end
    otherwise
      errno = "ENOTCONN"
      return -1
  end
  errno = "0"
  return data~length

/** recv(length): what has arrived, up to length bytes; waits only if
    nothing has.  "" when the peer has closed the connection; .nil and
    errno on failure (EWOULDBLOCK: non-blocking mode, or SO_RCVTIMEO).  On
    a UDP socket the next datagram; bytes beyond length are lost, as with
    recv().
*/
::method recv unguarded
  expose core errno
  use strict arg len
  .validate~length('length', len)
  if self~unusable then return .nil
  select
    when core~kind == "CONNECTED" then return self~readStream(len)
    when core~kind == "DATAGRAM" then do
      datagram = self~receiveDatagram
      if datagram == .nil then return .nil
      return datagram~data~left(min(len, datagram~data~length))
    end
    otherwise
      errno = "ENOTCONN"
      return .nil
  end

/** recvFrom(length, address): as recv, and sets address (an InetAddress)
    to the sender's address and port.
*/
::method recvFrom unguarded
  expose core errno
  use strict arg len, address
  .validate~positiveWholeNumber('length', len)
  .validate~classType('address', address, .InetAddress)
  if self~unusable then return .nil
  select
    when core~kind == "DATAGRAM" then do
      datagram = self~receiveDatagram
      if datagram == .nil then return .nil
      data = datagram~data~left(min(len, datagram~data~length))
      sender = datagram~address
      senderPort = datagram~port
    end
    when core~kind == "CONNECTED" then do
      data = self~readStream(len)
      if data == .nil then return .nil
      sender = core~ooSocket~remoteAddress
      senderPort = core~ooSocket~remotePort
    end
    otherwise
      if core~type == "SOCK_DGRAM" then errno = "EINVAL"    -- not bound
      else errno = "ENOTCONN"
      return .nil
  end
  address~family = "AF_INET"
  address~address = sender
  address~port = senderPort
  return data

-- up to len bytes from a TCP socket (see recv)
::method readStream private unguarded
  expose core errno
  use arg len
  stream = core~ooSocket
  if len = 0 then do
    errno = "0"
    return ""
  end
  stream~readTimeout = core~waitLimit
  do
    data = stream~read(len)
  catch notready
    if stream~description == "NOTREADY:EOF" then do      -- the peer has closed
      errno = "0"
      return ""
    end
    errno = streamError(stream~description)
    return .nil
  end
  errno = "0"
  return data

-- the next datagram, or .nil and errno
::method receiveDatagram private unguarded
  expose core errno
  udp = core~ooSocket
  udp~receiveTimeout = core~waitLimit
  do
    datagram = udp~receive
  catch c = syntax 48.900
    errno = errorName(c)
    return .nil
  end
  if datagram == .nil then do
    errno = "EWOULDBLOCK"
    return .nil
  end
  errno = "0"
  return datagram

/* ---- the end ------------------------------------------------------------- */

/** Closes the socket.  With SO_LINGER "1 0" the connection is reset
    (ooSockets' abort, P2).
    @return 0, or -1 and errno (ENOTSOCK when closed already)
*/
::method close unguarded
  expose core errno
  use strict arg
  if core~kind == "CLOSED" | core~kind == "UNKNOWN" | core~kind == "INVALID" then do
    errno = "ENOTSOCK"
    return -1
  end
  stream = core~ooSocket
  if stream \== .nil then do
    do
      if core~abortsAtClose & stream~hasMethod("abort") then stream~abort    -- P2
      else stream~close
    catch notready, syntax 48.900
      nop                                      -- closed all the same
    end
  end
  core~close
  errno = "0"
  return 0

/* ---- options ------------------------------------------------------------- */

/** getOption(name): the value of a socket option (see rxsock.pdf 6.2.11):
    for options ooSockets knows, its value; else the value set with
    setOption, or the system's default.  SO_TYPE is STREAM, DGRAM or RAW,
    SO_LINGER two numbers ("0 0"), SO_RCVTIMEO and SO_SNDTIMEO milliseconds.
    @return the value, or .nil and errno (SO_USELOOPBACK: ENOPROTOOPT, as on
            Linux and Windows)
*/
::method getOption unguarded
  expose core errno
  use strict arg name
  name = name~upper()
  if .SocketOptions~optionNames~hasItem(name) = .false then ,
    raise syntax 93.914 array (1, .SocketOptions~optionNames~makeArray~toString, name)
  if self~unusable then return .nil
  if name == "SO_USELOOPBACK" then do
    errno = "ENOPROTOOPT"
    return .nil
  end
  do
    value = core~current(name)
  catch c = syntax 48.900
    errno = errorName(c)
    return .nil
  end
  if value == .nil then do                     -- e.g. SO_RCVBUF, not set, without P2
    errno = "ENOPROTOOPT"
    return .nil
  end
  errno = "0"
  return value

/** setOption(name, value): sets a socket option.  Before the socket is
    used (connect, bind, listen) the value is kept and applied then.
    SO_RCVTIMEO and SO_SNDTIMEO are milliseconds (0: no limit); SO_LINGER
    is "onoff seconds".  SO_KEEPALIVE, SO_LINGER, SO_RCVBUF and SO_SNDBUF
    reach the system through ooSockets' attributes (P2); SO_DEBUG,
    SO_DONTROUTE, SO_OOBINLINE, SO_RCVLOWAT and SO_SNDLOWAT through its
    option method (P3).  Until those exist, such values are kept (and
    getOption returns them) but not passed on.  SO_REUSEADDR needs nothing:
    ooSockets' servers allow it always.
    @return 0, or .nil (SO_ERROR and SO_TYPE cannot be set; SO_USELOOPBACK:
            errno ENOPROTOOPT)
*/
::method setOption unguarded
  expose core errno
  use strict arg name, val
  name = name~upper()
  if .SocketOptions~optionNames~hasItem(name) = .false then ,
    raise syntax 93.914 array (1, .SocketOptions~optionNames~makearray~toString, name)
  if val~datatype('W') <> 1 & name <> 'SO_LINGER' then raise syntax 93.907 array(2, val)
  if name == "SO_ERROR" | name == "SO_TYPE" then return .nil
  if self~unusable then return .nil
  if name == "SO_USELOOPBACK" then do
    errno = "ENOPROTOOPT"
    return .nil
  end
  core~options[name] = val
  do
    core~apply(name, val)
  catch c = syntax 48.900
    errno = errorName(c)
    return .nil
  end
  errno = "0"
  return 0

/** ioctl(cmd, data): FIONBIO with data 0 or 1 switches non-blocking mode
    (accept, recv and recvFrom then do not wait; send always completes);
    FIONREAD returns the number of bytes recv can return at once (with
    ooSockets' available, P4; without it 0, which is what the original
    returned too).  Other commands: .nil.
*/
::method ioctl unguarded
  expose core errno
  use strict arg cmd, data
  if self~unusable then return .nil
  select
    when cmd~upper == "FIONBIO" then do
      core~nonBlocking = (data \= 0)
      errno = "0"
      return 0
    end
    when cmd~upper == "FIONREAD" then do
      errno = "0"
      if core~kind == "CONNECTED" then
        if core~ooSocket~hasMethod("available") then return core~ooSocket~available     -- P4
      return 0
    end
    otherwise return .nil
  end

/* ---- names --------------------------------------------------------------- */

/** Returns an InetAddress with the peer's address and port, or .nil
    (errno ENOTCONN).
*/
::method getPeerName unguarded
  expose core errno
  use strict arg
  if self~unusable then return .nil
  peer = core~ooSocket
  connected = (core~kind == "CONNECTED")
  if core~kind == "DATAGRAM" then connected = peer~connected
  if \connected then do
    errno = "ENOTCONN"
    return .nil
  end
  errno = "0"
  return .InetAddress~new(peer~remoteAddress, peer~remotePort)

/** Returns an InetAddress with this socket's own address and port; the
    null address (0.0.0.0, port 0) before bind, listen or connect.
*/
::method getSockName unguarded
  expose core errno
  use strict arg
  if self~unusable then return .nil
  errno = "0"
  if core~ooSocket == .nil then return .InetAddress~new("0.0.0.0", 0)
  return .InetAddress~new(core~ooSocket~localAddress, core~ooSocket~localPort)

/* ---- waiting on several sockets ------------------------------------------ */

/** select(reads, writes, excepts, timeout): waits until one of the sockets
    in reads can be read (or accept a client), one in writes can take more
    data without waiting, or timeout seconds have passed ("" or .nil: no
    limit; fractions allowed).  Afterwards each array holds only the
    Socket objects that are ready, as rxsock.pdf 6.2.18 says.  Both are
    asked of ooSockets' Socket~select (P1: mode "R" for reads, "W" for
    writes); when both arrays have sockets and none can be written, the
    writes are looked at again every 0.1 seconds while the reads are
    waited for.  excepts (TCP urgent data) always comes back empty.
    @return the number of ready sockets, or -1 and errno
*/
::method select unguarded
  expose errno
  use strict arg reads, writes, excepts, timeout
  .validate~classType('reads', reads, .Array)
  .validate~classType('writes', writes, .Array)
  .validate~classType('excepts', excepts, .Array)
  if timeout == "" then timeout = .nil
  if reads~items + writes~items > 0, \oos:Socket~hasMethod("select") then ,   -- P1
    raise syntax 98.900 array("socket.cls: select needs ooSockets' Socket~select (proposal P1)")
  rWatched = .array~new                        -- the ooSockets objects, in order
  wWatched = .array~new
  socketOf = .identityTable~new                -- ooSockets object -> Socket
  do s over reads
    if s~isA(.Socket) then if s~ooSocket \== .nil then do
      rWatched~append(s~ooSocket)
      socketOf[s~ooSocket] = s
    end
  end
  do s over writes
    if s~isA(.Socket) then if s~writableNow then do
      wWatched~append(s~ooSocket)
      socketOf[s~ooSocket] = s
    end
  end
  readable = .array~new
  writable = .array~new
  if rWatched~items + wWatched~items == 0 then do     -- nothing to watch: a pause, as SockSelect(,,,x)
    if timeout \== .nil then call SysSleep timeout
  end
  else do
    start = .DateTime~new
    do
      loop
        left = .nil
        if timeout \== .nil then left = max(0, timeout - (.DateTime~new - start)~totalSeconds)
        if wWatched~items > 0 then do
          wait = 0
          if rWatched~items == 0 then wait = left      -- only writes: wait for them
          writable = oos:Socket~select(wWatched, wait, "W")
        end
        if rWatched~items > 0 then do
          wait = left
          if writable~items > 0 then wait = 0          -- some are ready already: only look
          else if wWatched~items > 0 then do           -- look at the writes again soon
            if wait == .nil then wait = 0.1
            else wait = min(wait, 0.1)
          end
          readable = oos:Socket~select(rWatched, wait)
        end
        if readable~items + writable~items > 0 then leave
        if left \== .nil then if left <= 0 then leave
      end
    catch c = syntax 48.900
      errno = errorName(c)
      return -1
    end
  end
  reads~empty
  do o over readable
    reads~append(socketOf[o])
  end
  writes~empty
  do o over writable
    writes~append(socketOf[o])
  end
  excepts~empty
  errno = "0"
  return reads~items + writes~items

-- .true for a socket whose writability can be asked: connected, or UDP (used by select)
::method writableNow package unguarded
  expose core
  return core~kind == "CONNECTED" | core~kind == "DATAGRAM"

/* ---- private ------------------------------------------------------------- */

-- .true, with errno set, for a socket that cannot be used
::method unusable private unguarded
  expose core errno
  select
    when core~kind == "CLOSED" | core~kind == "UNKNOWN" then errno = "ENOTSOCK"
    when core~kind == "INVALID" then errno = core~failure
    otherwise return .false
  end
  return .true


/*============================================================================*/
/* SocketCore: the state of one socket (not public)                           */
/*============================================================================*/

/* A socket made with socket.cls goes through these kinds:
     NEW        made, not used yet
     BOUND      a TCP socket after bind (ooSockets' ServerSocket, listening)
     LISTENING  after listen
     CONNECTED  a TCP connection (ooSockets' Socket)
     DATAGRAM   a UDP socket after bind or connect (ooSockets' UDPSocket)
     CLOSED     after close
   and two that cannot be used: INVALID (SOCK_RAW, or a wrong protocol) and
   UNKNOWN (new(number) with a number this package did not hand out).
   Every SocketCore is registered by its number, so that new(number) finds
   it, until it is closed.                                               */

::class SocketCore

::method activate class
  expose sockets lastNumber
  sockets = .table~new
  lastNumber = 100000                          -- far from the system's own handles

-- registers a SocketCore and returns its number
::method register class
  expose sockets lastNumber
  use strict arg core
  lastNumber += 1
  sockets[lastNumber] = core
  return lastNumber

-- the SocketCore with that number, or .nil
::method find class
  expose sockets
  use strict arg number
  return sockets[number + 0]

::method forget class
  expose sockets
  use strict arg number
  sockets~remove(number)

::attribute number get
::attribute type get                           -- SOCK_STREAM, SOCK_DGRAM, SOCK_RAW
::attribute kind                               -- see above
::attribute ooSocket                                 -- the ooSockets object, or .nil
::attribute options get                        -- name -> value, as set with setOption
::attribute nonBlocking                        -- .true after ioctl FIONBIO 1
::attribute bindAddress                        -- the InetAddress given to bind
::attribute failure get                        -- why an INVALID socket is unusable

::method init
  expose number type kind ooSocket options nonBlocking bindAddress failure
  use strict arg type, kind, failure = "", number = .nil
  ooSocket = .nil
  options = .directory~new
  nonBlocking = .false
  bindAddress = .nil
  select
    when number \== .nil then nop              -- UNKNOWN: the number as given
    when kind == "INVALID" then number = -1    -- as a socket() that failed
    otherwise number = self~class~register(self)
  end

::method close
  expose number kind ooSocket
  if kind \== "UNKNOWN" & kind \== "INVALID" then self~class~forget(number)
  kind = "CLOSED"
  ooSocket = .nil

-- seconds a wait may last: 0 in non-blocking mode, else SO_RCVTIMEO (.nil: no limit)
::method waitLimit
  expose nonBlocking options
  if nonBlocking then return 0
  return millisecondsToSeconds(options["SO_RCVTIMEO"])

-- .true when SO_LINGER asks for a reset at close ("1 0")
::method abortsAtClose
  expose options
  linger = options["SO_LINGER"]
  if linger == .nil then return .false
  parse var linger onOff seconds .
  return onOff~datatype("W") & onOff \= 0 & seconds = 0

-- passes every option set so far on to the ooSockets object
::method applyOptions
  expose options
  do with index name item value over options
    self~apply(name, value)
  end

-- passes one option on to the ooSockets object, where it has one for it
::method apply
  expose ooSocket
  use strict arg name, value
  if ooSocket == .nil then return                    -- kept: applied when the socket is made
  select
    when name == "SO_RCVTIMEO" | name == "SO_REUSEADDR" then nop  -- used at each wait / always on
    when name == "SO_SNDTIMEO" then
      if ooSocket~isA(oos:Socket) then ooSocket~writeTimeout = millisecondsToSeconds(value)
    when name == "SO_BROADCAST" then
      if ooSocket~isA(oos:UDPSocket) then ooSocket~broadcast = (value \= 0)
    when name == "SO_KEEPALIVE" then call setIfThere ooSocket, "keepAlive", (value \= 0)     -- P2
    when name == "SO_LINGER" then do                                                -- P2
      parse var value onOff seconds .
      if onOff = 0 | seconds = 0 then call setIfThere ooSocket, "linger", .nil  -- 0 seconds: abort at close
      else call setIfThere ooSocket, "linger", seconds
    end
    when name == "SO_RCVBUF" then call setIfThere ooSocket, "receiveBufferSize", value      -- P2
    when name == "SO_SNDBUF" then call setIfThere ooSocket, "sendBufferSize", value         -- P2
    otherwise                                                                       -- P3
      if ooSocket~hasMethod("option") then do
        -- ooSockets takes 1 or 0 for an on/off option; RxSock took any number
        if "SO_DEBUG SO_DONTROUTE SO_OOBINLINE"~wordPos(name) > 0 then value = (value \= 0)
        ooSocket~option(name, value)
      end
  end

-- an option's value: from ooSockets where it can tell, else as set, else the default
::method current
  expose ooSocket options type
  use strict arg name
  if name == "SO_TYPE" then return type~substr(6)        -- STREAM, DGRAM, RAW
  if name == "SO_ERROR" then return 0                    -- failures are reported at once
  if ooSocket \== .nil then do
    select
      when name == "SO_SNDTIMEO" then
        if ooSocket~isA(oos:Socket) then return secondsToMilliseconds(ooSocket~writeTimeout)
      when name == "SO_BROADCAST" then
        if ooSocket~isA(oos:UDPSocket) then return ooSocket~broadcast + 0
      when name == "SO_KEEPALIVE" then
        if ooSocket~hasMethod("keepAlive") then return (ooSocket~keepAlive \== .false) + 0      -- P2
      when name == "SO_LINGER" then
        if ooSocket~hasMethod("linger") then if ooSocket~linger \== .nil then return "1" ooSocket~linger
      when name == "SO_RCVBUF" then
        if ooSocket~hasMethod("receiveBufferSize") then return ooSocket~receiveBufferSize       -- P2
      when name == "SO_SNDBUF" then
        if ooSocket~hasMethod("sendBufferSize") then return ooSocket~sendBufferSize             -- P2
      when name == "SO_RCVTIMEO" | name == "SO_REUSEADDR" then nop
      otherwise
        if ooSocket~hasMethod("option") then return ooSocket~option(name)                       -- P3
    end
  end
  value = options[name]
  if value == .nil then value = .SocketOptions~defaults[name]
  return value


/*============================================================================*/
/* InetAddress                                                                */
/*============================================================================*/

::class InetAddress public

::attribute address get
::attribute family  get
::attribute port    get

/** new(hostname, port [, family]): an IPv4 address and a port.
    @param hostname  a dotted decimal address, a host name (resolved now to
                     its first IPv4 address) or INADDR_ANY
    @param port      0 to 65535
    @param family    AF_INET (the default)
*/
::method init
  use strict arg a, p, f = 'AF_INET'
  -- the setters check the values
  self~address = a
  self~port = p
  self~family = f
  return

/** Sets the address: a host name is resolved to its first IPv4 address. */
::method 'address='
  expose address
  use strict arg address
  if address~upper() \= 'INADDR_ANY' then do
    if \isIPv4(address) then do
      found = ipv4Of(address)
      if found~items > 0 then address = found[1]
    end
    if address~verify('0123456789.') <> 0 then ,
      raise syntax 93.953 array(1, 'dotted decimal internet address')
  end
  return

::method 'family='
  expose family
  use strict arg family
  family = family~upper()
  if .SocketOptions~families~hasItem(family) = .false then ,
    raise syntax 93.914 array ("family", .SocketOptions~families~makearray~toString, family)
  return

::method 'port='
  expose port
  use strict arg port
  .Validate~wholeNumberRange('port', port, 0, 65535)
  return

/** A stem with the tails !ADDR, !FAMILY and !PORT. */
::method makeStem
  expose address family port
  use strict arg
  stem.!addr = address
  stem.!family = family
  stem.!port = port
  return stem.


/*============================================================================*/
/* HostInfo                                                                   */
/*============================================================================*/

::class HostInfo public

::attribute address get                        -- the main IPv4 address ('' if unknown)
::attribute name    get                        -- the host's name
::attribute addr    get                        -- an array of its IPv4 addresses
::attribute alias   get                        -- an array of aliases (always empty)

/** new(hostname): looks up a host by name or by IPv4 address.  The name
    is the host's canonical name with ooSockets' canonicalName, and the
    name found by a reverse lookup of an address with its hostName (both
    P10); without them, the string given, as in the original code.
    Aliases are not reported any more (getaddrinfo does not give them).
*/
::method init
  expose address alias addr name
  use strict arg name
  address = ''
  alias = .array~new
  addr = .array~new
  if isIPv4(name) then self~lookUpAddress
  else self~lookUpName
  return

-- a host name: its IPv4 addresses and canonical name
::method lookUpName private
  expose address addr name
  addr = ipv4Of(name)
  if addr~items = 0 then return                -- unknown: address stays ''
  address = addr[1]
  if oos:Socket~hasMethod("canonicalName") then do                     -- P10
    do
      name = oos:Socket~canonicalName(name)
    catch syntax 48.900
      nop
    end
  end

-- an IPv4 address: the name it has (reverse lookup)
::method lookUpAddress private
  expose address addr name
  address = name
  addr = .array~of(name)
  if oos:Socket~hasMethod("hostName") then do                          -- P10
    do
      name = oos:Socket~hostName(address)
    catch syntax 48.900
      nop
    end
  end

/** A stem with the tails !NAME, !ADDR, !ADDRTYPE, !ADDR.n and !ALIAS.n. */
::method makeStem
  expose address alias addr name
  use strict arg
  stem.!name = name
  stem.!addr = address
  stem.!addrtype = 'AF_INET'
  stem.!addr.0 = addr~items()
  do i = 1 to addr~items()
    stem.!addr.i = addr[i]
  end
  stem.!alias.0 = alias~items()
  do i = 1 to alias~items()
    stem.!alias.i = alias[i]
  end
  return stem.


/*============================================================================*/
/* Routines (not public)                                                      */
/*============================================================================*/

-- .true for a dotted decimal IPv4 address
::routine isIPv4
  use arg text
  if text~verify("0123456789.") \= 0 then return .false
  return text~countStr(".") = 3

-- the IPv4 addresses of a host name or address (an empty array if none)
::routine ipv4Of
  use arg host
  found = .array~new
  do
    do a over oos:Socket~resolve(host)
      if isIPv4(a) then found~append(a)
    end
  catch syntax 48.900
    nop                                        -- unknown host: none
  end
  return found

-- INADDR_ANY as an address ooSockets takes
::routine anyToZero
  use arg host
  if host~upper == "INADDR_ANY" then return "0.0.0.0"
  return host

-- connects to address leaving from local (InetAddresses); see Socket~connect
::routine connectFrom
  use arg address, local
  host = anyToZero(local~address)
  if host == "0.0.0.0" & local~port = 0 then ,          -- nothing to choose
    return oos:Socket~new(address~address, address~port)
  do
    return oos:Socket~new(address~address, address~port, .nil, host, local~port)   -- P7
  catch syntax 93.902                                    -- too many arguments: no P7 yet
    raise syntax 98.900 array("socket.cls: connect after bind needs ooSockets' local address and port (proposal P7)")
  end

-- sets an attribute that only an extended ooSockets has (P2)
::routine setIfThere
  use arg object, attribute, value
  if object~hasMethod(attribute"=") then object~send(attribute"=", value)

-- RxSock's name for the failure an ooSockets SYNTAX 48.900 reports
::routine errorName
  use arg condition
  info = condition~additional                  -- message, name, number, system's text, layer
  name = info[2]
  if name == .nil | name == "" then name = info[3]
  if name == .nil | name == "" | name == 0 then name = "EIO"
  return name

-- RxSock's name for what an ooSockets stream's description says after NOTREADY
::routine streamError
  use arg description
  parse var description state ":" detail
  select
    when state == "ERROR" then do
      name = detail~word(1)
      if name~left(1) == "E" then return name
      return "EIO"
    end
    when description == "NOTREADY:EOF" then return "EPIPE"   -- writing after the peer closed
    when description == "NOTREADY:closed" | state == "UNKNOWN" then return "ENOTSOCK"
    otherwise return "EWOULDBLOCK"             -- a timeout (also: F6, a 0 timeout)
  end

-- milliseconds (0: no limit) as ooSockets' seconds (.nil: no limit)
::routine millisecondsToSeconds
  use arg ms
  if ms == .nil then return .nil
  if ms = 0 then return .nil
  return ms / 1000

-- ooSockets' seconds (.nil: no limit) as milliseconds (0: no limit)
::routine secondsToMilliseconds
  use arg seconds
  if seconds == .nil then return 0
  return (seconds * 1000)~format(, 0)
