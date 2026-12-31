export MSYS_NO_PATHCONV=1
set -e
echo "== exaSocketsOpenssl"
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1" -addext "basicConstraints=critical,CA:FALSE" -keyout server.pem -out server.pem
openssl x509 -in server.pem -out server-cert.pem
openssl x509 -in server-cert.pem -noout -text
echo "== exaSocketsOpensslKeystore"
openssl pkcs12 -export -in server.pem -name mysrv -out server.p12 -passout pass:123456
openssl pkcs12 -in server.p12 -passin pass:123456 -nodes -out server.pem
echo "== exaSocketsKeytool"
keytool -genkeypair -alias mysrv -keyalg RSA -dname "CN=localhost" -ext "SAN=dns:localhost,ip:127.0.0.1,ip:::1" -ext EKU=serverAuth -validity 825 -keystore mySrvKeystore.p12 -storepass 123456
echo "== exaSocketsKeytoolExport"
keytool -list -v -keystore mySrvKeystore.p12 -storepass 123456
keytool -exportcert -rfc -alias mysrv -keystore mySrvKeystore.p12 -storepass 123456 -file mysrv-cert.pem
keytool -importcert -noprompt -alias mysrv -file mysrv-cert.pem -keystore myTruststore.p12 -storepass 123456
openssl req -x509 -newkey rsa:3072 -nodes -days 3650 -subj "/CN=My Test CA" -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -keyout ca-key.pem -out ca.pem
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj "/CN=localhost" -CA ca.pem -CAkey ca-key.pem -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1" -addext "basicConstraints=critical,CA:FALSE" -keyout server.pem -out server.pem
openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj "/C=AT/O=Example/CN=Ada" -CA ca.pem -CAkey ca-key.pem -addext "extendedKeyUsage=clientAuth" -addext "basicConstraints=critical,CA:FALSE" -keyout ada.pem -out ada.pem
openssl verify -CAfile ca.pem server.pem ada.pem; ls
openssl pkcs12 -in server.p12 -info -nokeys -passin pass:123456 2>&1 | grep -iE "PBE"
