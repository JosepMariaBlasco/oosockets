#!/usr/bin/env rexx
/* Says which OpenSSL ooSockets takes here (any from 3.0 on, the newest
   found), or that it finds none. Needs oosockets.cls and its library on
   REXX_PATH and the library path.                                       */
  v = .TLSOptions~openSSLVersion
  if v == .nil then say "ooSockets' OpenSSL: none found"
  else say "ooSockets' OpenSSL:" v
  exit 0

::requires "oosockets.cls"
