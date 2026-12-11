#!/usr/bin/env bash
# RFC 8305's resolution delay on each system: how long a connect to
# "localhost" takes with IPv6's lookup 3 s slow (fresh processes, and ten in
# one process), with the RFC's 50 ms and with 1 ms; and how late a timer is.
d="$(dirname "$0")"
export OOSOCKETS_TEST_LOOKUP_DELAY_IPV6=3000
echo "== fresh processes, 50 ms"; for i in $(seq 10); do rexx "$d/rd.rex"; done
echo "== fresh processes, 1 ms";  for i in $(seq 10); do OOSOCKETS_TEST_RESOLUTION_DELAY=1 rexx "$d/rd.rex"; done
echo "== one process, 50 ms"; rexx "$d/inone.rex"
echo "== one process, 1 ms";  OOSOCKETS_TEST_RESOLUTION_DELAY=1 rexx "$d/inone.rex"
unset OOSOCKETS_TEST_LOOKUP_DELAY_IPV6
echo "== nothing slow, fresh"; for i in $(seq 5); do rexx "$d/rd.rex"; done
echo "== timers"; rexx "$d/sleep.rex"
