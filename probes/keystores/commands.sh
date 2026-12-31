export MSYS_NO_PATHCONV=1   # Git Bash on Windows: /CN=... is no path
# --- openssl
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1" -addext "basicConstraints=critical,CA:FALSE" -keyout server.pem -out server.pem
openssl x509 -in server.pem -out server-cert.pem
openssl pkcs12 -export -in server.pem -name mysrv -out server.p12 -passout pass:123456
openssl pkcs12 -in server.p12 -nodes -passin pass:123456 -out server-again.pem
openssl x509 -in server-cert.pem -noout -text > text.txt
# --- keytool
keytool -genkeypair -alias mysrv -keyalg RSA -dname "CN=localhost" -ext "SAN=dns:localhost,ip:127.0.0.1,ip:::1" -ext EKU=serverAuth -validity 825 -keystore mySrvKeystore.p12 -storepass 123456
keytool -exportcert -rfc -alias mysrv -keystore mySrvKeystore.p12 -storepass 123456 -file mysrv-cert.pem
keytool -importcert -noprompt -alias mysrv -file mysrv-cert.pem -keystore myTruststore.p12 -storepass 123456
keytool -list -v -keystore mySrvKeystore.p12 -storepass 123456 > list.txt
# --- an old Java keystore
keytool -genkeypair -alias mysrv -keyalg RSA -dname "CN=localhost" -ext "SAN=dns:localhost,ip:127.0.0.1" -validity 825 -storetype JKS -keystore old.jks -storepass 123456 -keypass 123456
keytool -importkeystore -srckeystore old.jks -srcstorepass 123456 -destkeystore new.p12 -deststoretype PKCS12 -deststorepass 123456
keytool -exportcert -rfc -alias mysrv -keystore new.p12 -storepass 123456 -file new-cert.pem
# --- an authority of one's own (OpenSSL 3)
openssl req -x509 -newkey rsa:3072 -nodes -days 3650 -subj "/CN=My Test CA" -addext "keyUsage=critical,keyCertSign,cRLSign" -keyout ca-key.pem -out ca.pem
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -CA ca.pem -CAkey ca-key.pem -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1" -addext "basicConstraints=critical,CA:FALSE" -keyout srv.pem -out srv.pem
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -CA ca.pem -CAkey ca-key.pem -subj "/C=AT/O=Example/CN=Ada" -addext "extendedKeyUsage=clientAuth" -addext "basicConstraints=critical,CA:FALSE" -keyout ada.pem -out ada.pem
echo "=== what came out"
for f in server.pem server-cert.pem server.p12 server-again.pem mySrvKeystore.p12 mysrv-cert.pem myTruststore.p12 new.p12 new-cert.pem ca.pem srv.pem ada.pem; do [ -s $f ] && echo "$f: there" || echo "$f: MISSING"; done
for f in server-cert srv ada ca; do echo "$f: $(openssl x509 -in $f.pem -noout -text | grep -A1 -E 'Subject:|Issuer:|Basic Constraints|Alternative|Extended Key' | tr -s ' \n' ' ')"; done
echo "=== how server.p12 is encrypted"; openssl pkcs12 -in server.p12 -info -nokeys -passin pass:123456 2>&1 | grep -iE "PBE|MAC|PKCS7|AES|RC2|DES"
keytool -list -keystore server.p12 -storepass 123456 | tail -3
echo "=== with AES asked for"
openssl pkcs12 -export -in server.pem -name mysrv -out aes.p12 -passout pass:123456 -certpbe AES-256-CBC -keypbe AES-256-CBC -macalg sha256
openssl pkcs12 -in aes.p12 -info -nokeys -passin pass:123456 2>&1 | grep -iE "PBE|MAC|PKCS7|AES|RC2|DES"
keytool -list -keystore aes.p12 -storepass 123456 | tail -3
openssl verify -CAfile ca.pem srv.pem; openssl verify -CAfile ca.pem ada.pem
