#!/bin/sh
# See README.md. In: a C++ compiler; gsettings, dconf and the schemas for GNOME's part.
here=$(cd "$(dirname "$0")" && pwd)
if [ "$1" != inside ]; then
  PATH="$PATH:/usr/local/bin:/usr/pkg/bin:/usr/gcc/13/bin"; export PATH
  T=$(mktemp -d "${TMPDIR:-/tmp}/desk.XXXXXX"); export T
  mkdir -p "$T/home/.config" "$T/run"; chmod 700 "$T/run"
  HOME=$T/home XDG_RUNTIME_DIR=$T/run; export HOME XDG_RUNTIME_DIR
  unset XDG_CONFIG_HOME XDG_CONFIG_DIRS DBUS_SESSION_BUS_ADDRESS ftp_proxy FTP_PROXY http_proxy https_proxy all_proxy no_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY
  L="-lpthread"; case $(uname) in Linux|SunOS) L="$L -ldl";; esac
  for c in c++ g++ clang++; do command -v $c > /dev/null 2>&1 && { CXX=$c; break; }; done
  $CXX -std=c++11 -Wall -Wextra -o "$T/desk" "$here/desk.cpp" $L || exit 1
  echo "PROBE $(uname -srm)"
  # (Solaris 11.4 has it, without the daemon that it starts)
  if dbus-run-session -- true > /dev/null 2>&1; then dbus-run-session -- sh "$0" inside; rc=$?
  else sh "$0" inside; rc=$?; fi
  rm -rf "$T"
  exit $rc
fi
bad=0
check() {   # what, wanted
  got=$("$T/desk" 2> "$T/err")
  if [ "$got" = "$2" ] && [ ! -s "$T/err" ]; then echo "ok  $1: $got"
  else echo "BAD $1: $got (not $2)"; cat "$T/err"; bad=$((bad + 1)); fi
}
asked() {   # target, wanted: the whole way, with ooRexx, if it is here
  command -v rexx > /dev/null 2>&1 || return 0
  got=$(rexx "$here/../system-proxy/ask.rex" "$1" 5 1 2>&1)
  if [ "$got" = "$2" ]; then echo "ok  proxyFor $1: $got"; else echo "BAD proxyFor $1: $got (not $2)"; bad=$((bad + 1)); fi
}
s=org.gnome.system.proxy
discover=DISCOVER; case $(uname) in NetBSD|DragonFly) discover=NONE;; esac      # see sysproxy.h
if command -v gsettings > /dev/null 2>&1 && gsettings get $s mode > /dev/null 2>&1; then
  echo "glib $(gsettings --version)"
  XDG_CURRENT_DESKTOP=ubuntu:GNOME; export XDG_CURRENT_DESKTOP
  check "GNOME, nothing set" NONE
  gsettings set $s mode manual
  gsettings set $s ignore-hosts "['localhost', '127.0.0.0/8', '::1', '*.corp.example']"
  for k in http:a:1 https:b:2 ftp:f:4 socks:c:3; do
    n=${k%%:*}; v=${k#*:}
    gsettings set $s.$n host "${v%%:*}.example"; gsettings set $s.$n port "${v#*:}"
  done
  check "GNOME, manual" "DESKTOP|a.example 1|b.example 2|f.example 4|c.example 3|localhost,127.0.0.0/8,::1,*.corp.example|0"
  asked www.example http://b.example:2/; asked http://www.example http://a.example:1/; asked ftp://www.example http://f.example:4/; asked x.corp.example none
  gsettings set $s.http use-authentication true
  gsettings set $s.http authentication-user ana; gsettings set $s.http authentication-password 'p:|w'
  check "GNOME, a user" "DESKTOP|a.example 1|b.example 2|f.example 4|c.example 3|localhost,127.0.0.0/8,::1,*.corp.example|0|ana|p:|w"
  asked http://www.example 'http://ana:p:%7Cw@a.example:1/'
  gsettings set $s.http use-authentication false; gsettings set $s.http host ""; gsettings set $s.https host ""; gsettings set $s.ftp host ""; gsettings set $s ignore-hosts "[]"
  check "GNOME, only SOCKS" "DESKTOP||||c.example 3||0"
  asked www.example socks5h://c.example:3
  gsettings set $s mode auto; gsettings set $s autoconfig-url http://127.0.0.1:1/x.pac
  check "GNOME, a script" "SCRIPT|http://127.0.0.1:1/x.pac"
  gsettings set $s autoconfig-url ""
  check "GNOME, discovery" "$discover"
  XDG_CURRENT_DESKTOP=XFCE; gsettings set $s mode manual
  check "another desktop" NONE
else
  echo "(no gsettings, or no GNOME schema, here)"
  XDG_CURRENT_DESKTOP=GNOME; export XDG_CURRENT_DESKTOP
  check "GNOME without its library or schemas" NONE
fi
XDG_CURRENT_DESKTOP=KDE
check "KDE, no file" NONE
printf '[Proxy Settings]\nProxyType=1\nhttpProxy=http://a.example 1\nhttpsProxy=http://b.example 2\nftpProxy=http://f.example 4\nsocksProxy=socks://c.example 3\nNoProxyFor=.corp.example\n' > "$HOME/.config/kioslaverc"
check "KDE, manual" "DESKTOP|http://a.example 1|http://b.example 2|http://f.example 4|socks://c.example 3|.corp.example|0"
asked www.example http://b.example:2/; asked ftp://www.example http://f.example:4/; asked x.corp.example none
printf '[Proxy Settings]\nProxyType=2\nProxy Config Script=file:///a/x.pac\n' > "$HOME/.config/kioslaverc"
check "KDE, a script" "SCRIPT|file:///a/x.pac"
printf '[Proxy Settings]\nProxyType=3\nProxy Config Script=file:///a/x.pac\n' > "$HOME/.config/kioslaverc"
check "KDE, discovery" "$discover"
echo "bad: $bad"
[ $bad = 0 ]
