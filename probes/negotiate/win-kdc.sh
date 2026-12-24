#!/bin/bash
# In MSYS2: a Kerberos server (Heimdal) on this Windows machine, port 88, for
# auth.exe; its realm told to Windows with ksetup. Test accounts only.
set -x
W=/tmp/realm; mkdir -p $W/db; cd $W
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
 kdc = FILE:$W/kdc.log
C
export KRB5_CONFIG=$W/krb5.conf
which -a kdc kadmin kstash; pacman -Ql heimdal | grep -E 'kdc|kadmin|kstash|libgssapi' | head
P=/usr/bin:/usr/sbin:/usr/libexec:/usr/lib/heimdal; export PATH=$P:$PATH
kstash --random-key --key-file=$W/db/mkey
kadmin -l init --realm-max-ticket-life=1day --realm-max-renewable-life=1day EXAMPLE.TEST
kadmin -l add --password=secret-test --use-defaults ana
for u in lena olga paul; do kadmin -l add --password=secret-test --use-defaults $u; done
kadmin -l modify --attributes=+disallow-all-tix lena
kadmin -l modify --expiration-time=2020-01-01 olga
kadmin -l modify --pw-expiration-time=2020-01-01 paul
kadmin -l add --random-key --use-defaults HTTP/proxy.example.test
KDC=$(command -v kdc); [ -n "$KDC" ] || KDC=$(pacman -Qql heimdal | grep '/kdc\(.exe\)\?$' | head -1)
"$KDC" --config-file=$W/krb5.conf > $W/out.log 2>&1 &
sleep 3; umask 077; echo secret-test > pw; kinit --password-file=pw ana && klist
cd - > /dev/null; ./auth.exe windows-kerberos; rc=$?; klist.exe 2>/dev/null; /c/Windows/System32/klist.exe
echo "== the KDC"; tail -n 40 $W/kdc.log; tail -n 20 $W/out.log; netstat -ano | grep -E ":88 "
exit $rc
