import datetime as dt
from cryptography import x509
from cryptography.x509.oid import NameOID as N, ExtendedKeyUsageOID as U, AuthorityInformationAccessOID as A
from cryptography.hazmat.primitives import hashes, serialization as S
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509 import ocsp
now=dt.datetime.now(dt.timezone.utc).replace(microsecond=0); d=dt.timedelta(days=1)
def name(cn): return x509.Name([x509.NameAttribute(N.COUNTRY_NAME,'AT'),x509.NameAttribute(N.ORGANIZATION_NAME,'Example'),x509.NameAttribute(N.COMMON_NAME,cn)])
def key(): return rsa.generate_private_key(65537,2048)
def cert(cn,k,icn,ik,ca=False,names=(),eku=None,serial=None):
    b=x509.CertificateBuilder().subject_name(name(cn)).issuer_name(name(icn)).public_key(k.public_key()).serial_number(serial or x509.random_serial_number()).not_valid_before(now-d).not_valid_after(now+300*d).add_extension(x509.BasicConstraints(ca,None),True)
    b=b.add_extension(x509.SubjectKeyIdentifier.from_public_key(k.public_key()),False).add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(ik.public_key()),False)
    if names:
        b=b.add_extension(x509.SubjectAlternativeName([x509.DNSName(n) for n in names]),False)
        b=b.add_extension(x509.AuthorityInformationAccess([x509.AccessDescription(A.OCSP,x509.UniformResourceIdentifier('http://127.0.0.1:8099/'))]),False)
    if eku: b=b.add_extension(x509.ExtendedKeyUsage([eku]),False)
    if ca: b=b.add_extension(x509.KeyUsage(True,False,False,False,False,True,True,False,False),True)
    return b.sign(ik,hashes.SHA256())
P=S.Encoding.PEM; D=S.Encoding.DER
pk=lambda k:k.private_bytes(P,S.PrivateFormat.PKCS8,S.NoEncryption())
def w(f,b): open(f,'wb').write(b)
ck=key(); ca=cert('Example CA',ck,'Example CA',ck,True); w('ca.pem',ca.public_bytes(P)); w('server-ca.pem',ca.public_bytes(P))
lk=key(); cl=cert('Example Clients CA',lk,'Example Clients CA',lk,True); w('clients-ca.pem',cl.public_bytes(P))
def p12(f,k,c,chain): w(f,pkcs12.serialize_key_and_certificates(b'x',k,c,chain,S.BestAvailableEncryption(b'secret')))
hosts=['www.example.org','www.example.com','server.example.org','mail.example.org','smtp.example.com','localhost']
sk=key(); sc=cert('www.example.org',sk,'Example CA',ck,False,hosts,U.SERVER_AUTH,0x0A1B2C+1)
p12('server.p12',sk,sc,[ca]); p12('www.example.org.p12',sk,sc,[ca]); p12('mail.example.org.p12',sk,sc,[ca]); w('www.pem',pk(sk)+sc.public_bytes(P)+ca.public_bytes(P))
w('old.pem',pk(sk)+sc.public_bytes(P))
ok=key(); oc=cert('Company CA',ok,'Company CA',ok,True); w('company-ca.pem',oc.public_bytes(P))
xk=key(); xc=cert('proxy.example',xk,'Company CA',ok,False,['proxy.example'],U.SERVER_AUTH); w('proxy.pem',pk(xk)+xc.public_bytes(P))
ak=key(); ac=cert('Ada',ak,'Example Clients CA',lk,False,(),U.CLIENT_AUTH); p12('ada.p12',ak,ac,[cl])
r=x509.RevokedCertificateBuilder().serial_number(0x0A1B2C).revocation_date(now-d).add_extension(x509.CRLReason(x509.ReasonFlags.key_compromise),False).build()
def crl(cn,k,f): w(f,x509.CertificateRevocationListBuilder().issuer_name(name(cn)).last_update(now).next_update(now+7*d).add_extension(x509.CRLNumber(1),False).add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(k.public_key()),False).add_revoked_certificate(r).sign(k,hashes.SHA256()).public_bytes(D))
crl('Example CA',ck,'ca.crl'); crl('Example Clients CA',lk,'intermediate.crl')
o=ocsp.OCSPResponseBuilder().add_response(sc,ca,hashes.SHA1(),ocsp.OCSPCertStatus.GOOD,now,now+3*d,None,None).responder_id(ocsp.OCSPResponderEncoding.NAME,ca).sign(ck,hashes.SHA256())
w('server.ocsp',o.public_bytes(D))
