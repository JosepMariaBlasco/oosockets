#!/bin/bash
# In MSYS2 on Windows: a Heimdal Kerberos server on port 88 with accounts that are
# locked or expired, then accounts.exe. Test accounts only. After JM's win-kdc.sh.
W=/tmp/realm; mkdir -p $W/db; H=$PWD; cd $W
cat > krb5.conf <<C
[libdefaults]
 default_realm = EXAMPLE.TEST
[realms]
 EXAMPLE.TEST = {
  kdc = 127.0.0.1
 }
[kdc]
 database = {
  dbname = $W/db/heimdal
  mkey_file = $W/db/mkey
  acl_file = $W/db/acl
  log_file = $W/db/log
 }
[logging]
 kdc = FILE:$W/kdc.txt
C
export KRB5_CONFIG=$W/krb5.conf PATH=/usr/bin:/usr/sbin:/usr/libexec:/usr/lib/heimdal:$PATH
{ kstash --random-key --key-file=$W/db/mkey
kadmin -l init --realm-max-ticket-life=1day --realm-max-renewable-life=1day EXAMPLE.TEST
for u in ana lena olga paul; do kadmin -l add --password=secret-test --use-defaults $u; done
kadmin -l add --random-key --use-defaults HTTP/proxy.example.test
kadmin -l modify --attributes=+locked-out lena || kadmin -l modify --attributes=+disallow-all-tix lena
kadmin -l modify --expiration-time=2020-01-01 olga
kadmin -l modify --pw-expiration-time=2020-01-01 paul
kadmin -l get lena olga paul | grep -iE 'principal:|attributes|expires'; } > setup.txt 2>&1
KDC=$(command -v kdc); [ -n "$KDC" ] || KDC=$(pacman -Qql heimdal | grep '/kdc\(.exe\)\?$' | head -1)
"$KDC" --config-file=$W/krb5.conf > out.txt 2>&1 &
sleep 3; "$H/accounts.exe"; echo "-- setup"; grep -iE 'principal:|attr|expires|error|unknown' setup.txt | head -20
echo "-- the KDC"; grep -iE 'lena|olga|paul|nobody|failed|locked|expired' kdc.txt | cut -c1-140 | tail -14
