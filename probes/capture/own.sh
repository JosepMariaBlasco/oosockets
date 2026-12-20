#!/bin/sh
# own.sh [own2]: compiles and runs own.c (or own2.c) as root (v82), with an IPv6 address on the
# interface if there is a way.
cd "$(dirname "$0")" || exit 1
p=${1:-own}
uname -a
cc=cc; command -v cc >/dev/null 2>&1 || cc=gcc
libs=; [ "$(uname -s)" = SunOS ] && libs="-lsocket -lnsl -ldlpi"
$cc -O1 -w -o "/tmp/$p" "$p.c" $libs || exit 1
s=; [ "$(id -u)" = 0 ] || s=sudo
case "$(uname -s)" in
  SunOS) i=$(ipadm show-if -p -o ifname 2>/dev/null | grep -v lo0 | head -1)
         $s ipadm create-addr -T addrconf "$i/v6" ;;
  Linux) i=$(ip route show default | awk '{print $5; exit}')
         $s ip -6 addr add fd01::1/64 dev "$i" ;;
  *) i=$(route -n get default | awk '/interface:/ {print $2}')
     [ "$(uname -s)" = FreeBSD ] && $s ifconfig "$i" inet6 -ifdisabled
     $s ifconfig "$i" inet6 fd01::1 prefixlen 64 ;;
esac
echo "the interface: $i"; sleep 3
$s "/tmp/$p"
