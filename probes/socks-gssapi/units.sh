#!/bin/sh
# messages.cpp on this system against host.sh's. usage: units.sh [address | gateway]
cd "$(dirname "$0")" || exit 1
K=${1:-127.0.0.1}
[ "$K" = gateway ] && K=$(netstat -rn | awk '$1 == "default" || $1 == "0.0.0.0" { print $2; exit }')
uname -a; echo "server at $K"
CXX=${CXX:-c++}; command -v $CXX > /dev/null 2>&1 || CXX=g++
L=-pthread; case $(uname -s) in Linux) L="-ldl -pthread";; SunOS) L="-pthread -lsocket -lnsl";; esac
$CXX $CXXFLAGS -std=c++11 -Wall -Wextra -o messages messages.cpp $L || exit 1
R=$PWD/../negotiate; chmod 600 $R/realm/cc; chown "$(id -u)" $R/realm/cc 2>/dev/null
sed "s/@KDC@/$K/" $R/krb5.conf.in > here.conf
KRB5_CONFIG=$PWD/here.conf; export KRB5_CONFIG; rc=0
KRB5CCNAME=FILE:$R/realm/cc ./messages "$K" 18889 || rc=1
KRB5CCNAME=FILE:$PWD/none ./messages "$K" 18889 ana secret-test || rc=1
exit $rc
