#!/usr/bin/env bash
# rony/proxies.sh: SOCKS5 proxies of others on 127.0.0.1 and [::1], started as each system has them, and ways.rex through each.
# lim: at most 150 seconds for a program (macOS has no timeout)
lim() { perl -e 'my $p = fork; if (!$p) { exec @ARGV } $SIG{ALRM} = sub { print "(ended after 150 s)\n"; kill 9, $p; exit 1 }; alarm 150; waitpid $p, 0' "$@"; }
cd "$(dirname "$0")"; W="$RUNNER_TEMP/proxies"; mkdir -p "$W"; urls=""
case "$RUNNER_OS" in Linux) a='*linux_amd64.tar.gz';; Windows) a='*windows_amd64.zip';; macOS) if [ "$(uname -m)" = arm64 ]; then a='*darwin_arm64.tar.gz'; else a='*darwin_amd64.tar.gz'; fi;; esac
(cd "$W" && gh release download -R go-gost/gost -p "$a" && for f in gost*; do case "$f" in *.zip) 7z x -y "$f" > /dev/null;; *.tar.gz) tar xzf "$f";; esac; done; ls)
"$W/gost" -V
"$W/gost" -L "socks5://127.0.0.1:19301?udp=true&bind=true" -L "socks5://[::1]:19306?udp=true&bind=true" > "$W/gost.log" 2>&1 &
urls="$urls socks5h://127.0.0.1:19301 socks5h://[::1]:19306"
if [ "$RUNNER_OS" = Linux ]; then
  sudo apt-get install -y -qq dante-server > /dev/null 2>&1; sudo systemctl stop danted 2>/dev/null; d="sudo $(command -v danted || command -v sockd)"; lo=lo
elif [ "$RUNNER_OS" = macOS ]; then
  brew install -q dante > "$W/brew.log" 2>&1 || tail -3 "$W/brew.log"; x="$(brew --prefix)/sbin/sockd"; [ -x "$x" ] || x="$(command -v sockd)"; d="${x:+sudo $x}"; lo=lo0
fi
if [ -n "$d" ]; then
  $d -v | head -1
  for p in "19101 127.0.0.1" "19106 ::1"; do set -- $p
    printf 'logoutput: %s\ninternal: %s port = %s\nexternal: %s\nclientmethod: none\nsocksmethod: none\nuser.privileged: root\nuser.unprivileged: nobody\nclient pass { from: 0/0 to: 0/0 }\nsocks pass { from: 0/0 to: 0/0\n command: bind connect udpassociate bindreply udpreply }\n' "$W/$1.log" $2 $1 $lo > "$W/$1.conf"
    $d -f "$W/$1.conf" -p "$W/$1.pid" > "$W/$1.out" 2>&1 &
  done
  urls="$urls socks5h://127.0.0.1:19101 socks5h://[::1]:19106"
fi
if [ "$RUNNER_OS" = Windows ]; then
  ls "/c/Program Files/Git/mingw64/bin/"lib{ssl,crypto}-3-x64.dll >&2; export OOSOCKETS_OPENSSL="C:\\Program Files\\Git\\mingw64\\bin"
  (cd "$W" && gh release view -R 3proxy/3proxy --json tagName -q '"3proxy " + .tagName'; mkdir -p 3 && cd 3 && gh release download -R 3proxy/3proxy -p '*x64*.zip' && for f in *.zip; do 7z x -y "$f" > /dev/null; done); x="$(find "$W/3" -iname 3proxy.exe | head -1)"; echo "3proxy: $x"
  if [ -n "$x" ]; then
    printf 'auth none\nallow *\nsocks -i127.0.0.1 -e127.0.0.1 -p19201\nsocks -64 -i::1 -e::1 -p19206\n' > "$W/3.cfg"; "$x" "$(cygpath -w "$W/3.cfg")" > "$W/3.out" 2>&1 &
    urls="$urls socks5h://127.0.0.1:19201 socks5h://[::1]:19206"
  fi
fi
sleep 4; echo "urls: $urls" >&2; a=""; for u in $urls; do v="${u#socks5h://}"; h="${v%:*}"; h="${h#[}"; h="${h%]}"; a="$a $h ${v##*:}"; done
py=python3; command -v python3 > /dev/null || py=python; $py plain.py $a > "$W/plain.txt" 2>&1 || true
echo "=== ooSockets as in trunk"; lim rexx ways.rex . $urls; six=""; for u in $urls; do case "$u" in *"["*) six="$six $u";; esac; done
echo "=== with ::, where the proxy is reached over IPv6"; (cd six; lim rexx ways.rex .. $six)
echo "=== a port where nobody listens"; for u in $urls; do case "$u" in *127*) echo "$u"; lim rexx dead.rex $u;; esac; done
cp "$W/plain.txt" ../plain.txt; sudo chmod a+r "$W"/*.log 2>/dev/null; for f in "$W"/*.out "$W"/gost.log "$W"/19101.log "$W"/19106.log; do [ -s "$f" ] && { echo "--- ${f##*/}"; tail -12 "$f" | cut -c1-300; } done >&2; exit 0
