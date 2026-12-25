ps -H -o lwp,state,time,wchan,%cpu -p $1; procstat -kk $1; netstat -an -p tcp | grep 127.0.0.1 | head; netstat -xn -p tcp | grep 127.0.0.1 | head -4
truss -f -p $1 -o /tmp/truss.out & t=$!; sleep 1; kill $t; wait $t 2>/dev/null; wc -l /tmp/truss.out; tail -40 /tmp/truss.out
