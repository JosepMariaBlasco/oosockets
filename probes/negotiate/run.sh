#!/bin/sh
# usage: run.sh [the KDC's address]; "gateway": this machine's default route
cd "$(dirname "$0")"
K=${1:-127.0.0.1}
if [ "$K" = gateway ]; then
  K=$(netstat -rn | awk '$1 == "default" || $1 == "0.0.0.0" { print $2; exit }')
fi
uname -a; echo "KDC at $K"
CC=${CC:-cc}; command -v $CC > /dev/null 2>&1 || CC=gcc
L=; case $(uname -s) in Linux) L=-ldl;; esac
$CC $CFLAGS -w -o gss gss.c $L || exit 1
chmod 600 realm/cc realm/http.keytab; chown "$(id -u)" realm/cc 2>/dev/null
sed "s/@KDC@/$K/" krb5.conf.in > here.conf
KRB5_CONFIG=$PWD/here.conf KRB5_KTNAME=FILE:$PWD/realm/http.keytab KRB5CCNAME=FILE:$PWD/realm/cc
export KRB5_CONFIG KRB5_KTNAME KRB5CCNAME
echo "== libraries"; ./gss libs
find /usr/lib /lib /usr/local/lib /usr/pkg/lib /usr/local/heimdal -name 'libgss*' 2>/dev/null | head -30
./gss libs | sed -n 's/^  loads: //p' > found
while read -r LIB; do
  echo "== $LIB"
  for t in cc-spnego cc-krb5 pw-krb5 pw-spnego pw-mixed pw-any pw-wrong unknown address bind bind-wrong cc-princ-krb5 pw-princ-krb5 no-princ-krb5 bind-krb5 bind-wrong-krb5; do
    case $t in pw-*) c=FILE:$PWD/none;; *) c=$KRB5CCNAME;; esac
    KRB5CCNAME=$c ./gss "$LIB" $t < /dev/null || { r=$?; [ $r -gt 1 ] && echo "  exit $r"; }
  done
  echo "  -- no ticket"; KRB5CCNAME=FILE:$PWD/none ./gss "$LIB" cc-spnego < /dev/null
  echo "  -- no ticket, no configuration"; KRB5_CONFIG=$PWD/none.conf KRB5CCNAME=FILE:$PWD/none ./gss "$LIB" pw-krb5 < /dev/null
done < found
exit 0
