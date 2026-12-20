#!/usr/bin/env bash
# Network~isReachable by port 7 on networks of this script's own (Linux, as
# root, with ip and iptables): a client, a router and a host (10.2.0.2,
# fd02::2), which refuses port 7. What changes is what the router does with
# the rest. $1: the build's directory; rexx on the PATH.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
export REXX_PATH="$1" LD_LIBRARY_PATH="$1:${LD_LIBRARY_PATH:-}"
for n in cl ro ho; do ip netns del $n 2>/dev/null; ip netns add $n; ip -n $n link set lo up; done
ip link add c0 netns cl type veth peer name r0 netns ro
ip link add h0 netns ho type veth peer name r1 netns ro
for x in "cl c0 1 2" "ro r0 1 1" "ro r1 2 1" "ho h0 2 2"; do
  set -- $x
  ip -n $1 addr add 10.$3.0.$4/24 dev $2; ip -n $1 addr add fd0$3::$4/64 dev $2 nodad; ip -n $1 link set $2 up
done
for x in "cl 1" "ho 2"; do set -- $x; ip -n $1 route add default via 10.$2.0.1; ip -n $1 -6 route add default via fd0$2::1; done
ip netns exec ro sysctl -qw net.ipv4.ip_forward=1 net.ipv6.conf.all.forwarding=1
sleep 1
router() { ip netns exec ro iptables -F FORWARD; ip netns exec ro ip6tables -F FORWARD; }
both() { ip netns exec ro iptables "$@"; ip netns exec ro ip6tables "$@"; }
ask() { ip netns exec cl rexx "$here/port7.rex" "$@"; }
echo "The router drops what is not the host's: .true, the control's silence later"
router; both -A FORWARD -i r0 ! -o r1 -j DROP
ip -n ro route add 203.0.113.0/24 via 10.1.0.77 2>/dev/null   # nobody there
ip -n ro route add blackhole 240.0.0.0/4 2>/dev/null; ip netns exec ro iptables -I INPUT -d 203.0.113.0/24 -j DROP
ip -n ro route replace default via 10.1.0.77; ip -n ro -6 route replace default via fd01::77
ask 4 10.2.0.2 fd02::2 10.1.0.2
echo "... and a time shorter than that"
ask 0.5 10.2.0.2
echo "The router rejects all the rest (port unreachable): nothing is believed"
router; both -A FORWARD -i r0 -j REJECT
ask 4 10.2.0.2 fd02::2 198.51.100.7 2001:db8::7
echo "... with a TCP reset"
router; both -A FORWARD -i r0 -p tcp -j REJECT --reject-with tcp-reset
ask 4 198.51.100.7 2001:db8::7
echo "... 0.4 s late (if this kernel has netem)"
ip netns exec ro tc qdisc add dev r0 root netem delay 400ms
ask 4 198.51.100.7 2001:db8::7
ip netns exec ro tc qdisc del dev r0 root
echo "... 25 times one after the other (Linux limits the ICMP errors it sends)"
router; both -A FORWARD -i r0 -j REJECT
ask 4 $(for i in $(seq 25); do echo 198.51.100.$i; done) | sed 's/^ *[^ ]* *[0-9.]*s //' | sed "s, ([0-9.]*) , ," | sort | uniq -c
echo "... and six programs at once, 10 each"
out="$(mktemp -d)"
for k in 1 2 3 4 5 6; do ask 4 $(for i in $(seq 10); do echo 198.51.10$k.$i; done) > "$out/$k" 2>&1 & done; wait
cat "$out"/* | sed 's/^ *[^ ]* *[0-9.]*s //' | sed "s, ([0-9.]*) , ," | sort | uniq -c; rm -r "$out"
echo "Nobody answers for the host: the condition"
router; both -A FORWARD -i r0 -j DROP
ask 2 10.2.0.2 fd02::2
echo "No way beyond the local network: the neighbour's answer is its own"
ip -n cl route del default; ip -n cl -6 route del default
ask 4 10.1.0.1 fd01::1 10.2.0.2
for n in cl ro ho; do ip netns del $n; done
