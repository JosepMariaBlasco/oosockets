#!/usr/bin/env python3
# Makes the certificates, lists and responses the tests of online checking
# and of missing intermediates use (revocation, step 3), in
# tests/certs/online/ (in git, keys included: they protect nothing; run this
# only to remake them). Called by make-test-certs.sh online. Needs Python's
# cryptography (pip install cryptography). A hierarchy of its own, apart
# from rev/'s: its addresses are those of the HTTP server in Rexx that
# Online.testGroup runs, http://127.0.0.1:39847/.
#
#   root.pem         the authority the tests trust (CN=ooSockets online root)
#   inter.pem        its intermediate (CN=ooSockets online intermediate):
#                    OCSP /ocsp/inter, list /root.crl
#   four more intermediates of root's, which no server sends (list
#                    /root.crl), one for each test, since Windows keeps one
#                    it has fetched (in CurrentUser\CA, for every process):
#                    fetched.cer (CN=ooSockets online fetched intermediate),
#                    fetchedp7.p7c (... fetched as PKCS 7 ..., certs-only
#                    PKCS #7), unfetched.cer (... not fetched ...),
#                    fetchedocsp.cer (... fetched for OCSP ..., aiaocsp.pem's
#                    issuer); and "missing", which is nowhere
# Servers (localhost, 127.0.0.1, ::1), each with its key, and with inter.pem
# after them unless said:
#   ok.pem           OCSP /ocsp/ok (good), list /inter.crl (not on it)
#   revoked.pem      OCSP /ocsp/revoked (revoked), list /inter.crl (on it)
#   crlgood.pem      list /inter.crl only (not on it)
#   crlrevoked.pem   list /inter.crl only (on it: keyCompromise, 2026-12-01)
#   fallback.pem     OCSP /ocsp/broken (HTTP 500), then list /inter.crl
#   redirect.pem     OCSP /redirect/redirect (302 to /ocsp/redirect: good)
#   chunked.pem      list /chunked/inter.crl (sent in chunks)
#   slow.pem         OCSP /slow/slow (never answers)
#   unreachable.pem  OCSP http://127.0.0.1:1/ only (nobody there)
#   nosource.pem     no OCSP, no list
#   ldap.pem         a list at an ldap:// address only
#   short.pem        no source; valid 2026-12-12 to 2026-12-18 (6 days and a
#                    second: short-lived, the CA/Browser Forum's 7 days)
#   long8.pem        no source; valid 2026-12-12 to 2026-12-20 (8 days)
#   aia.pem          issued by fetched; caIssuers /fetched.cer; alone (no
#                    intermediate after it)
#   aiap7.pem        the same with fetchedp7, /fetchedp7.p7c
#   aiaoff.pem       the same with unfetched, /unfetched.cer
#   aiamissing.pem   the same with missing, /missing.cer (HTTP 404)
#   aiaocsp.pem      issued by fetchedocsp; caIssuers /fetchedocsp.cer, OCSP
#                    /ocsp/aiaocsp (good, signed by fetchedocsp); alone: a
#                    server with "fetch" fetches its issuer first (Rony's (d)
#                    of step 4, 15/12/2026)
#   printable.pem    OCSP /ocsp/printable (good), list /inter.crl; its issuer
#                    field a PrintableString (inter's subject is a
#                    UTF8String): the request's name hash is over the field
#                    (RFC 6960 4.1.1; Rony's S4, 15/12/2026)
#   crlf.pem         issued by an authority of its own, whose key is thrown
#                    away; caIssuers with CR LF in it, which would write a
#                    second request (Rony's F2, 13/12/2026); alone
#   twoaddr.pem      one distribution point with two addresses: http://127.0.0.1:1/
#                    (nobody there), then /inter.crl (not on it; Rony's (d))
#   deltagood.pem, deltarevoked.pem  list /deltabase.crl, whose freshestCRL
#                    is /inter-delta.crl, which names deltarevoked (Rony's (d))
#   postonly.pem     OCSP /postonly/postonly: GET gets HTTP 405, POST the
#                    response (Rony's (g))
# Clients (Rony's (a): a server checks its client's certificate online),
# extended key usage clientAuth, with inter.pem after them unless said:
#   clientok.pem     OCSP /ocsp/clientok (good), list /inter.crl (not on it)
#   clientrevoked.pem OCSP /ocsp/clientrevoked (revoked), list /inter.crl (on it)
#   clientnosource.pem no OCSP, no list
#   clientaia.pem    issued by the intermediate fetchedclient.cer (CN=ooSockets
#                    online fetched client intermediate), caIssuers
#                    /fetchedclient.cer; alone
# Delegated responders of inter's (id-kp-OCSPSigning; Rony's (e) of step 2,
# 13/12/2026: a responder's certificate is checked as the chain's), and a
# server whose OCSP responder answers with a response each of them signed
# (carrying it), list /inter.crl (not on it):
#   respok           list /inter.crl (not on it); server byrespok.pem
#   resprevoked      list /inter.crl (on it); server byresprevoked.pem
#   respnosource     no OCSP, no list; server byrespnosource.pem
#   respnocheck      id-pkix-ocsp-nocheck, list /inter.crl (on it: not to be
#                    asked); server byrespnocheck.pem
# Lists (DER) and responses (DER):
#   inter.crl        inter's: revoked.pem, crlrevoked.pem, clientrevoked.pem
#   deltabase.crl    inter's, number 2, empty, freshestCRL /inter-delta.crl
#   inter-delta.crl  inter's delta of base 2, number 3: deltarevoked.pem
#   root.crl         root's, empty
#   ok.ocsp, revoked.ocsp, redirect.ocsp, inter.ocsp (inter, signed by root),
#   postonly.ocsp, clientok.ocsp, clientrevoked.ocsp, byrespok.ocsp,
#   byresprevoked.ocsp, byrespnosource.ocsp, byrespnocheck.ocsp (each signed
#   by its responder)
#   aiaocsp.ocsp, printable.ocsp (its name hash over the issuer field)
#   forged.ocsp      "good" for ok.pem, its CertID right, valid ten years,
#                    signed by a key of its own: what anyone on the plain HTTP
#                    path to a responder can send (Rony's S1, 15/12/2026)
#   ok.req, printable.req  the OCSP requests for ok.pem and printable.pem as
#                    cryptography makes them (SHA-1, no nonce, the name hash
#                    over the certificate's issuer field): the server checks
#                    ooSockets' against them
import datetime, ipaddress, os, sys
from cryptography import x509
from cryptography.x509 import ocsp
from cryptography.x509.oid import NameOID, ExtendedKeyUsageOID, AuthorityInformationAccessOID
from cryptography.x509.name import _ASN1Type
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs7

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tests", "certs", "online")
# With file names as arguments, only those files are written (the others,
# made again with new keys, are not): to add one without remaking the rest.
only = set(sys.argv[1:])
os.makedirs(out, exist_ok=True)
UTC = datetime.timezone.utc
NOW = datetime.datetime(2026, 12, 13, 0, 0, 0, tzinfo=UTC)
LATER = datetime.datetime(2126, 1, 1, tzinfo=UTC)
URL = "http://127.0.0.1:39847/"

def key():
    return rsa.generate_private_key(public_exponent=65537, key_size=2048)

def name(cn):
    return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, cn)])

def pem(c):
    return c.public_bytes(serialization.Encoding.PEM)

def der(c):
    return c.public_bytes(serialization.Encoding.DER)

def keypem(k):
    return k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                           serialization.NoEncryption())

def cert(cn, k, issuer, ikey, ca=False, ocsp_urls=(), ca_issuers=(), crls=(), start=None, end=None,
         client=False, dp_uris=None, responder=False, nocheck=False, issuer_name=None):
    b = (x509.CertificateBuilder().subject_name(name(cn))
         .issuer_name(issuer_name or (issuer.subject if issuer else name(cn)))
         .public_key(k.public_key()).serial_number(x509.random_serial_number())
         .not_valid_before(start or NOW - datetime.timedelta(days=1)).not_valid_after(end or LATER))
    b = b.add_extension(x509.BasicConstraints(ca=ca, path_length=None), critical=True)
    b = b.add_extension(x509.KeyUsage(digital_signature=not ca, content_commitment=False,
                                      key_encipherment=not ca, data_encipherment=False, key_agreement=False,
                                      key_cert_sign=ca, crl_sign=ca, encipher_only=False, decipher_only=False),
                        critical=True)
    if responder:
        b = b.add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.OCSP_SIGNING]), critical=False)
        if nocheck:
            b = b.add_extension(x509.OCSPNoCheck(), critical=False)
    elif not ca:
        b = b.add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.CLIENT_AUTH if client
                                                   else ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
        b = b.add_extension(x509.SubjectAlternativeName([
            x509.DNSName("localhost"), x509.IPAddress(ipaddress.ip_address("127.0.0.1")),
            x509.IPAddress(ipaddress.ip_address("::1"))]), critical=False)
    aia = [x509.AccessDescription(AuthorityInformationAccessOID.OCSP, x509.UniformResourceIdentifier(u))
           for u in ocsp_urls]
    aia += [x509.AccessDescription(AuthorityInformationAccessOID.CA_ISSUERS, x509.UniformResourceIdentifier(u))
            for u in ca_issuers]
    if aia:
        b = b.add_extension(x509.AuthorityInformationAccess(aia), critical=False)
    if dp_uris:                                       # one point, several addresses
        b = b.add_extension(x509.CRLDistributionPoints([
            x509.DistributionPoint(full_name=[x509.UniformResourceIdentifier(u) for u in dp_uris],
                                   relative_name=None, reasons=None, crl_issuer=None)]), critical=False)
    if crls:
        b = b.add_extension(x509.CRLDistributionPoints([
            x509.DistributionPoint(full_name=[x509.UniformResourceIdentifier(u)], relative_name=None,
                                   reasons=None, crl_issuer=None) for u in crls]), critical=False)
    b = b.add_extension(x509.SubjectKeyIdentifier.from_public_key(k.public_key()), critical=False)
    b = b.add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key((ikey if issuer else k).public_key()),
                        critical=False)
    return b.sign(ikey if issuer else k, hashes.SHA256())

def write(f, data):
    if only and f not in only:
        return
    with open(os.path.join(out, f), "wb") as h:
        h.write(data)

rootk = key(); root = cert("ooSockets online root", rootk, None, None, ca=True)
interk = key(); inter = cert("ooSockets online intermediate", interk, root, rootk, ca=True,
                             ocsp_urls=[URL + "ocsp/inter"], crls=[URL + "root.crl"])
# The intermediates to be fetched: one for each test, since Windows keeps
# one it has fetched, in CurrentUser\CA, for every process (measured:
# branch online-engine-probe, 14/12/2026), where a test of fetching that
# comes after another would find it.
fetchers = {}
for n, cn in [("fetched", "fetched"), ("fetchedp7", "fetched as PKCS 7"), ("unfetched", "not fetched"),
              ("missing", "missing"), ("fetchedclient", "fetched client"), ("fetchedocsp", "fetched for OCSP")]:
    k = key()
    fetchers[n] = (cert("ooSockets online " + cn + " intermediate", k, root, rootk, ca=True,
                        crls=[URL + "root.crl"]), k)
write("root.pem", pem(root)); write("inter.pem", pem(inter))
write("fetched.cer", der(fetchers["fetched"][0]))
write("fetchedp7.p7c", pkcs7.serialize_certificates([fetchers["fetchedp7"][0]], serialization.Encoding.DER))
write("unfetched.cer", der(fetchers["unfetched"][0]))
write("fetchedclient.cer", der(fetchers["fetchedclient"][0]))
write("fetchedocsp.cer", der(fetchers["fetchedocsp"][0]))

D = datetime.datetime
servers = {
    "ok":          dict(ocsp_urls=[URL + "ocsp/ok"], crls=[URL + "inter.crl"]),
    "revoked":     dict(ocsp_urls=[URL + "ocsp/revoked"], crls=[URL + "inter.crl"]),
    "crlgood":     dict(crls=[URL + "inter.crl"]),
    "crlrevoked":  dict(crls=[URL + "inter.crl"]),
    "fallback":    dict(ocsp_urls=[URL + "ocsp/broken"], crls=[URL + "inter.crl"]),
    "redirect":    dict(ocsp_urls=[URL + "redirect/redirect"]),
    "chunked":     dict(crls=[URL + "chunked/inter.crl"]),
    "slow":        dict(ocsp_urls=[URL + "slow/slow"]),
    "unreachable": dict(ocsp_urls=["http://127.0.0.1:1/"]),
    "nosource":    dict(),
    "ldap":        dict(crls=["ldap://ldap.ootest.example/CN=ooSockets%20online%20intermediate?certificateRevocationList"]),
    "short":       dict(start=D(2026, 12, 12, tzinfo=UTC), end=D(2026, 12, 18, tzinfo=UTC)),
    "long8":       dict(start=D(2026, 12, 12, tzinfo=UTC), end=D(2026, 12, 20, tzinfo=UTC)),
    "twoaddr":     dict(dp_uris=["http://127.0.0.1:1/inter.crl", URL + "inter.crl"]),
    "deltagood":   dict(crls=[URL + "deltabase.crl"]),
    "deltarevoked": dict(crls=[URL + "deltabase.crl"]),
    "postonly":    dict(ocsp_urls=[URL + "postonly/postonly"]),
    "clientok":    dict(ocsp_urls=[URL + "ocsp/clientok"], crls=[URL + "inter.crl"], client=True),
    "clientrevoked": dict(ocsp_urls=[URL + "ocsp/clientrevoked"], crls=[URL + "inter.crl"], client=True),
    "clientnosource": dict(client=True),
    "byrespok":       dict(ocsp_urls=[URL + "ocsp/byrespok"], crls=[URL + "inter.crl"]),
    "byresprevoked":  dict(ocsp_urls=[URL + "ocsp/byresprevoked"], crls=[URL + "inter.crl"]),
    "byrespnosource": dict(ocsp_urls=[URL + "ocsp/byrespnosource"], crls=[URL + "inter.crl"]),
    "byrespnocheck":  dict(ocsp_urls=[URL + "ocsp/byrespnocheck"], crls=[URL + "inter.crl"]),
}
responders = {}
for n, extra in [("respok", dict(crls=[URL + "inter.crl"])), ("resprevoked", dict(crls=[URL + "inter.crl"])),
                 ("respnosource", dict()), ("respnocheck", dict(crls=[URL + "inter.crl"], nocheck=True))]:
    k = key()
    responders[n] = (cert("ooSockets online responder " + n, k, inter, interk, responder=True, **extra), k)
made = {}
for n, extra in servers.items():
    k = key()
    c = cert("localhost", k, inter, interk, **extra)
    made[n] = c
    write(n + ".pem", pem(c) + keypem(k) + pem(inter))
for n, by, url in [("aia", "fetched", URL + "fetched.cer"), ("aiap7", "fetchedp7", URL + "fetchedp7.p7c"),
                   ("aiaoff", "unfetched", URL + "unfetched.cer"), ("aiamissing", "missing", URL + "missing.cer")]:
    k = key()
    c = cert("localhost", k, fetchers[by][0], fetchers[by][1], ca_issuers=[url])
    write(n + ".pem", pem(c) + keypem(k))             # alone: the intermediate is to be fetched
k = key()
aiaocsp = cert("localhost", k, fetchers["fetchedocsp"][0], fetchers["fetchedocsp"][1],
               ca_issuers=[URL + "fetchedocsp.cer"], ocsp_urls=[URL + "ocsp/aiaocsp"])
write("aiaocsp.pem", pem(aiaocsp) + keypem(k))        # alone: its issuer is to be fetched
k = key()
printable = cert("localhost", k, inter, interk, ocsp_urls=[URL + "ocsp/printable"], crls=[URL + "inter.crl"],
                 issuer_name=x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "ooSockets online intermediate",
                                                           _type=_ASN1Type.PrintableString)]))
write("printable.pem", pem(printable) + keypem(k) + pem(inter))
k = key()
c = cert("ooSockets client", k, fetchers["fetchedclient"][0], fetchers["fetchedclient"][1],
         ca_issuers=[URL + "fetchedclient.cer"], client=True)
write("clientaia.pem", pem(c) + keypem(k))

# A certificate whose caIssuers address has CR LF in it, and a request of
# its own after it (Rony's F2): a client must not fetch it.
nowherek = key(); nowhere = cert("ooSockets online nowhere intermediate", nowherek, root, rootk, ca=True)
k = key()
c = cert("localhost", k, nowhere, nowherek,
         ca_issuers=[URL + "a.cer\r\nPOST /admin/delete-everything HTTP/1.1\r\nHost: intranet\r\n\r\n"])
write("crlf.pem", pem(c) + keypem(k))

def crl(issuer, ikey, revoked, number=1, freshest=None, delta_of=None):
    b = (x509.CertificateRevocationListBuilder().issuer_name(issuer.subject)
         .last_update(NOW - datetime.timedelta(hours=1)).next_update(LATER)
         .add_extension(x509.CRLNumber(number), critical=False)
         .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(ikey.public_key()), critical=False))
    if freshest:
        b = b.add_extension(x509.FreshestCRL([x509.DistributionPoint(
            full_name=[x509.UniformResourceIdentifier(freshest)], relative_name=None, reasons=None,
            crl_issuer=None)]), critical=False)
    if delta_of is not None:
        b = b.add_extension(x509.DeltaCRLIndicator(delta_of), critical=True)
    for c in revoked:
        b = b.add_revoked_certificate(x509.RevokedCertificateBuilder().serial_number(c.serial_number)
                                      .revocation_date(D(2026, 12, 1, 10, 0, 0, tzinfo=UTC))
                                      .add_extension(x509.CRLReason(x509.ReasonFlags.key_compromise), critical=False)
                                      .build())
    return b.sign(ikey, hashes.SHA256()).public_bytes(serialization.Encoding.DER)

write("inter.crl", crl(inter, interk, [made["revoked"], made["crlrevoked"], made["clientrevoked"],
                                      responders["resprevoked"][0], responders["respnocheck"][0]]))
write("deltabase.crl", crl(inter, interk, [], number=2, freshest=URL + "inter-delta.crl"))
write("inter-delta.crl", crl(inter, interk, [made["deltarevoked"]], number=3, delta_of=2))
write("root.crl", crl(root, rootk, []))

def naive(d):
    return d.astimezone(UTC).replace(tzinfo=None)

def answer(c, issuer, ikey, status="good", signer=None):
    st = {"good": ocsp.OCSPCertStatus.GOOD, "revoked": ocsp.OCSPCertStatus.REVOKED}[status]
    b = ocsp.OCSPResponseBuilder().add_response(
        cert=c, issuer=issuer, algorithm=hashes.SHA1(), cert_status=st,
        this_update=naive(NOW - datetime.timedelta(hours=1)), next_update=naive(LATER),
        revocation_time=naive(D(2026, 12, 1, 10, 0, 0, tzinfo=UTC)) if status == "revoked" else None,
        revocation_reason=x509.ReasonFlags.key_compromise if status == "revoked" else None)
    if signer is None:
        b = b.responder_id(ocsp.OCSPResponderEncoding.NAME, issuer)
        return b.sign(ikey, hashes.SHA256()).public_bytes(serialization.Encoding.DER)
    b = b.responder_id(ocsp.OCSPResponderEncoding.NAME, signer[0]).certificates([signer[0]])
    return b.sign(signer[1], hashes.SHA256()).public_bytes(serialization.Encoding.DER)

write("ok.ocsp", answer(made["ok"], inter, interk))
write("revoked.ocsp", answer(made["revoked"], inter, interk, "revoked"))
write("redirect.ocsp", answer(made["redirect"], inter, interk))
write("inter.ocsp", answer(inter, root, rootk))
write("postonly.ocsp", answer(made["postonly"], inter, interk))
write("clientok.ocsp", answer(made["clientok"], inter, interk))
write("clientrevoked.ocsp", answer(made["clientrevoked"], inter, interk, "revoked"))
for n in ("respok", "resprevoked", "respnosource", "respnocheck"):
    write("by" + n + ".ocsp", answer(made["by" + n], inter, interk, signer=responders[n]))
write("aiaocsp.ocsp", answer(aiaocsp, fetchers["fetchedocsp"][0], fetchers["fetchedocsp"][1]))
write("printable.ocsp", answer(printable, inter, interk))
write("ok.req", ocsp.OCSPRequestBuilder().add_certificate(made["ok"], inter, hashes.SHA1()).build()
      .public_bytes(serialization.Encoding.DER))
printable_req = ocsp.OCSPRequestBuilder().add_certificate(printable, inter, hashes.SHA1()).build()
write("printable.req", printable_req.public_bytes(serialization.Encoding.DER))
# the test is of S4 only if the field's hash differs from the subject's
h = hashes.Hash(hashes.SHA1()); h.update(inter.subject.public_bytes()); subj = h.finalize()
if printable_req.issuer_name_hash == subj:
    sys.exit("printable.req: its name hash is not over printable.pem's issuer field alone")
# forged.ocsp: ok.pem's CertID, signed by a key of its own (Rony's S1)
fk = key()
fake = cert("ooSockets online forger", fk, None, None, ca=True)
okreq = ocsp.OCSPRequestBuilder().add_certificate(made["ok"], inter, hashes.SHA1()).build()
fb = (ocsp.OCSPResponseBuilder()
      .add_response_by_hash(okreq.issuer_name_hash, okreq.issuer_key_hash, made["ok"].serial_number, hashes.SHA1(),
                            ocsp.OCSPCertStatus.GOOD, naive(NOW - datetime.timedelta(hours=1)),
                            naive(NOW + datetime.timedelta(days=3650)), None, None)
      .responder_id(ocsp.OCSPResponderEncoding.NAME, fake))
write("forged.ocsp", fb.sign(fk, hashes.SHA256()).public_bytes(serialization.Encoding.DER))
print("made", len(only) if only else len(os.listdir(out)), "files in", os.path.normpath(out))
sys.exit(0)
