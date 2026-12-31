set -u; export MSYS_NO_PATHCONV=1
here=$(cd "$(dirname "$0")" && pwd); mk() { sed "s|^openssl|\"$O\"|; $2" "$1" > c.sh; bash c.sh >log 2>&1 || { echo "FAILED $1"; tail -3 log; }; }
"$O" version
EKU='s|-addext "basicConstraints=critical,CA:FALSE"|-addext "extendedKeyUsage=serverAuth" &|'
for k in as-is eku; do e=; [ $k = eku ] && e="$EKU"
 for w in self ca; do d=$k-$w; mkdir $d; cd $d; mk "$here/$w.txt" "$e"; a=server.pem; [ $w = ca ] && a=ca.pem
  "$O" x509 -in server.pem -out cert.pem; "$O" x509 -in $a -out anchor.pem
  echo "== $d: EKU: $("$O" x509 -in cert.pem -noout -ext extendedKeyUsage 2>/dev/null | tail -1)"
  if [ "$(uname)" = Darwin ]; then security verify-cert -c cert.pem -r anchor.pem -p ssl -s localhost -L 2>&1 | tail -3; echo "  rc=${PIPESTATUS[0]}"; fi
  "$O" verify -purpose sslserver -CAfile anchor.pem cert.pem
  cd ..; done; done
