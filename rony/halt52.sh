#!/usr/bin/env bash
set -m   # else a program in the background would ignore SIGINT
n=${1:-40}; RANDOM=26
for w in signal call; do : > /tmp/c2.txt
  for ((i=0;i<n;i++)); do rexx halt52.rex $w > /tmp/c1.txt 2>&1 & p=$!; for k in $(seq 100); do grep -q ready /tmp/c1.txt && break; sleep 0.01; done; sleep 0.0$((RANDOM%9))$((RANDOM%10)); kill -INT $p; ( sleep 5; kill -9 $p 2>/dev/null ) & k=$!; wait $p 2>/dev/null; kill $k 2>/dev/null; wait $k 2>/dev/null; grep -v "^ready\|\*-\*" /tmp/c1.txt | tr '\n' '|' >> /tmp/c2.txt; echo >> /tmp/c2.txt; done
  echo "$w:"; sed 's/line [0-9]*.*running.*line [0-9]*/line/; s/HALT, line [0-9]*/HALT, line n/' /tmp/c2.txt | sort | uniq -c | sort -rn | head -4 | cut -c1-230; done
