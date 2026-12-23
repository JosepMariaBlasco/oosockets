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
exit $rc
