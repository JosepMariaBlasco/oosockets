#!/bin/sh
# usage: units.sh [the KDC's address]; "gateway": this machine's default route.
# auth.cpp against kdc.sh's Kerberos server, with a ticket and without one.
cd "$(dirname "$0")" || exit 1
K=${1:-127.0.0.1}
if [ "$K" = gateway ]; then
  K=$(netstat -rn | awk '$1 == "default" || $1 == "0.0.0.0" { print $2; exit }')
fi
uname -a; echo "KDC at $K"
CXX=${CXX:-c++}; command -v $CXX > /dev/null 2>&1 || CXX=g++
L=-pthread; case $(uname -s) in Linux) L="-ldl -pthread";; esac   # FreeBSD: the library brings the threads in, while a mutex is held
$CXX $CXXFLAGS -std=c++11 -Wall -Wextra -o auth auth.cpp $L || exit 1
chmod 600 realm/cc; chown "$(id -u)" realm/cc 2>/dev/null
sed "s/@KDC@/$K/" krb5.conf.in > here.conf
chmod 600 realm/http.keytab
KRB5_CONFIG=$PWD/here.conf KRB5_KTNAME=FILE:$PWD/realm/http.keytab; export KRB5_CONFIG KRB5_KTNAME
rc=0
KRB5CCNAME=FILE:$PWD/realm/cc ./auth kerberos ticket || rc=1
KRB5CCNAME=FILE:$PWD/none ./auth kerberos none || rc=1
# macOS keeps the tickets of every program of the session in one place, whatever KRB5CCNAME says
if [ "$(uname -s)" = Darwin ]; then
  /usr/bin/klist -l 2>&1 | grep 'ana@.*API:' && { echo "BAD a ticket was left in the user's cache"; rc=1; }
  # and with the user logged on there, by Apple's own kinit
  unset KRB5CCNAME
  echo secret-test > pw; /usr/bin/kinit --password-file=pw ana@EXAMPLE.TEST; rm pw
  before=$(/usr/bin/klist -l 2>&1); ./auth kerberos ticket || rc=1
  [ "$before" = "$(/usr/bin/klist -l 2>&1)" ] || { echo "BAD the user's cache changed"; /usr/bin/klist -l; rc=1; }
fi
exit $rc
