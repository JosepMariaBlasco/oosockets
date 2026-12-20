#!/bin/sh
# Does BPF see a packet that pf refuses?  As root, macOS or FreeBSD.
L=$1; kldload pf 2>/dev/null
echo "== no rule"; tcpdump -n -i $L -c 1 udp port 9999 > /tmp/a 2>&1 & sleep 2; echo x | nc -u -w 1 127.0.0.1 9999; sleep 2; pkill tcpdump; cat /tmp/a
printf 'block drop in quick on %s proto udp to port 9999\npass all\n' $L > /tmp/pf.conf
pfctl -f /tmp/pf.conf; pfctl -e; pfctl -sr
echo "== blocked in"; (nc -u -l 9999 > /tmp/r & echo $! > /tmp/pid); tcpdump -n -i $L -c 1 udp port 9999 > /tmp/b 2>&1 & sleep 2; echo blocked | nc -u -w 1 127.0.0.1 9999; sleep 2; pkill tcpdump; kill $(cat /tmp/pid); echo "tcpdump:"; cat /tmp/b; echo "the receiver got: $(cat /tmp/r)"; pfctl -vsr | head; pfctl -d; true
