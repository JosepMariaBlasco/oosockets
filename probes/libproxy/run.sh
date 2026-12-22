#!/usr/bin/env bash
# probes/libproxy/run.sh: what libproxy gives, on this system, for the
# desktops' proxy settings (GNOME's through gsettings, KDE's kioslaverc), a
# script (PAC), WPAD, a script that never comes, and the environment; and
# what it writes to stderr. Needs libproxy installed; GNOME's cases need
# gsettings, dconf and dbus-run-session; scripts need python3 (the server).
# v65, 22/12/2026: for v87's design (A, B or C, asked to Rony).
set -u
# where the BSDs' packages put it, for dlopen
export LD_LIBRARY_PATH="/usr/pkg/lib:/usr/local/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"; cd "$work"
# with threads, as ooRexx is (NetBSD's GLib cannot start one otherwise)
cc -O2 -pthread -o lp "$here/lp.c" -ldl 2>/dev/null || cc -O2 -pthread -o lp "$here/lp.c" || { echo "cannot build lp.c"; exit 1; }
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY no_proxy NO_PROXY all_proxy ALL_PROXY
unset XDG_CURRENT_DESKTOP KDE_FULL_SESSION DESKTOP_SESSION GNOME_DESKTOP_SESSION_ID
echo "== system: $(uname -srm)"
for f in /usr/lib*/libproxy.so* /usr/lib/*/libproxy.so* /usr/local/lib/libproxy.so* /usr/pkg/lib/libproxy.so*; do [ -e "$f" ] && echo "   $f"; done
# whether its backend can fetch a script (libcurl) and run one (duktape)
for b in /usr/lib*/libproxy/libpxbackend* /usr/lib/*/libproxy/libpxbackend* /usr/local/lib/libproxy/libpxbackend* /usr/pkg/lib/libproxy/libpxbackend* /usr/local/lib/libpxbackend* /usr/pkg/lib/libpxbackend*; do
  [ -e "$b" ] && echo "   $b: $( (ldd "$b" 2>/dev/null || true) | grep -o -E 'libcurl[^ ]*|libduktape[^ ]*|libmozjs[^ ]*' | sort -u | tr '\n' ' ')"
done
cp "$here/proxy.pac" .
if command -v python3 >/dev/null; then
  python3 -m http.server 18095 --bind 127.0.0.1 > /dev/null 2>&1 & pac=$!
  python3 -c '
import socket
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", 18096)); s.listen(5)
keep = []
while True: keep.append(s.accept()[0])' & hang=$!
  sleep 2
else
  echo "   no python3: no scripts"; pac=""; hang=""
fi
lp() { timeout "${T:-30}" ./lp "$@" 2> err.txt; rc=$?; [ $rc = 124 ] && echo "   (stopped after ${T:-30} s)"; [ -s err.txt ] && { echo "   stderr:"; head -4 err.txt | cut -c1-150 | sed 's/^/     /'; }; return 0; }
URLS="http://a.example/ https://a.example/ wss://a.example/ https://x.local/ https://plain/ https://two.example/ https://five.example/ https://tls.example/"

echo "== nothing"; lp https://a.example/
echo "== the environment"; https_proxy=http://e.example:9 no_proxy=plain lp https://a.example/ https://plain/

# KDE: a file, no daemon
export HOME="$work/home"; mkdir -p "$HOME/.config"
k() { printf '[Proxy Settings]\n%s\n' "$1" > "$HOME/.config/kioslaverc"; }
for desk in "XDG_CURRENT_DESKTOP=KDE" "XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=5"; do
  echo "== KDE ($desk): manual"
  k 'ProxyType=1
httpProxy=http://a.example 1
httpsProxy=http://b.example 2
socksProxy=socks://c.example 3
NoProxyFor=*.local,10.0.0.0/8,plain'
  env $desk ./lp $URLS 2>&1 | grep -v '^factory'
  if [ -n "$pac" ]; then
    echo "== KDE: a script"; k 'ProxyType=2
Proxy Config Script=http://127.0.0.1:18095/proxy.pac'; env $desk ./lp $URLS 2>&1 | grep -v '^factory' | cut -c1-200
  fi
  echo "== KDE: WPAD"; k 'ProxyType=3'; ( export $desk; lp https://a.example/ )
done

# GNOME: gsettings in a D-Bus session
if command -v gsettings >/dev/null && command -v dbus-run-session >/dev/null; then
  cat > gnome.sh <<'G'
g() { gsettings set org.gnome.system.proxy "$@"; }
echo "== GNOME ($DESK): manual"
g mode manual
gsettings set org.gnome.system.proxy.http host a.example; gsettings set org.gnome.system.proxy.http port 1
gsettings set org.gnome.system.proxy.https host b.example; gsettings set org.gnome.system.proxy.https port 2
gsettings set org.gnome.system.proxy.socks host c.example; gsettings set org.gnome.system.proxy.socks port 3
g ignore-hosts "['*.local', '10.0.0.0/8', 'plain']"
echo "   gsettings says mode $(gsettings get org.gnome.system.proxy mode)"
env $DESK ./lp $URLS 2>&1 | grep -v '^factory'
if [ -n "$PAC" ]; then
  echo "== GNOME: a script"; g mode auto; g autoconfig-url "http://127.0.0.1:18095/proxy.pac"
  env $DESK ./lp $URLS 2>&1 | grep -v '^factory' | cut -c1-200
  echo "== GNOME: a script that never comes (45 s)"; g autoconfig-url "http://127.0.0.1:18096/slow.pac"
  ( export $DESK; timeout 45 ./lp https://a.example/ 2>&1 | cut -c1-200; [ ${PIPESTATUS[0]} = 124 ] && echo "   (stopped after 45 s)" )
fi
echo "== GNOME: automatic, no script (WPAD)"; g mode auto; g autoconfig-url ''
env $DESK ./lp https://a.example/ 2>&1 | cut -c1-200
G
  for d in "XDG_CURRENT_DESKTOP=GNOME" "XDG_CURRENT_DESKTOP=GNOME DESKTOP_SESSION=gnome GNOME_DESKTOP_SESSION_ID=this-is-deprecated"; do
    DESK="$d" PAC="$pac" URLS="$URLS" dbus-run-session -- bash gnome.sh 2>&1 | grep -v 'dbus-daemon\['
  done
else
  echo "== no gsettings or dbus-run-session: no GNOME"
fi
[ -f /etc/sysconfig/proxy ] && { echo "== /etc/sysconfig/proxy:"; grep -v '^#' /etc/sysconfig/proxy | grep . | head; }
[ -n "$pac" ] && kill $pac $hang 2>/dev/null
exit 0
