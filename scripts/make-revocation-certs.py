#!/usr/bin/env python3
# Makes the certificates and revocation lists the revocation tests use, in
# tests/certs/rev/ (in git, keys included: they protect nothing; run this
# only to remake them). Called by make-test-certs.sh revocation. Needs
# Python's cryptography (pip install cryptography), which can make every
# kind of list RFC 5280 has (delta, partitioned, indirect, removeFromCRL);
# then checks each case with "openssl verify -crl_check", so that what the
# tests expect of ooSockets is what OpenSSL says too.
#
#   root.pem          the authority the tests trust (CN=ooSockets test root)
#   inter.pem         an intermediate of root's (CN=ooSockets test intermediate)
#   inter2.pem        another one of root's, revoked by root.crl
#   crlissuer.pem     root's certificate for signing indirect lists only
#                     (CN=ooSockets test CRL issuer; keyUsage cRLSign)
# Servers (localhost, 127.0.0.1, ::1; each with its key and inter.pem, the
# chain it sends), issued by inter:
#   good.pem          revoked by no list
#   revoked.pem       revoked by inter.crl (keyCompromise, 2026-12-01)
#   held.pem          on hold in inter.crl, taken off by inter-delta.crl
#   delta.pem         revoked by inter-delta.crl only
#   part.pem          its distribution point is inter-part2's: named by
#                     inter-part1.crl (which does not cover it) and by
#                     inter-part2.crl (which does)
#   indirect.pem      its distribution point names the CRL issuer: revoked
#                     by indirect-list.pem
#   under2.pem        issued by inter2 (its chain: inter2.pem)
# Clients (clientAuth), issued by inter, with their keys and inter.pem:
#   client.pem        revoked by inter.crl
#   clientgood.pem    revoked by none
# Lists (all until 2126 unless said):
#   root.crl          root's, DER: inter2 (cACompromise)
#   inter.crl         inter's, PEM, number 1: revoked.pem, held.pem
#                     (certificateHold), client.pem; an entry with no reason
#                     and an invalidity date (serial 0FEDCBA9); its freshest
#                     CRL names the delta (RFC 5280 uses a delta only then)
#   inter2.crl        inter2's, empty
#   inter-delta.crl   a delta of 1, number 2: held.pem removeFromCRL,
#                     delta.pem keyCompromise
#   inter-orphan.crl  a delta of 9 (no such complete list): good.pem
#   inter-part1.crl   inter's partition 1: part.pem's serial
#   inter-part2.crl   inter's partition 2: part.pem's serial
#   indirect-list.pem the CRL issuer's indirect list (indirect.pem's serial,
#                     certificateIssuer inter), and the CRL issuer's
#                     certificate after it
#   inter-expired.crl inter's, nextUpdate 2020-01-01
#   inter-badsig.crl  inter's name, signed by another key
#   inter-new.crl     inter's, number 3: as inter.crl, and good.pem too
#   lists.pem         root.crl and inter.crl in one file (PEM)
# Names written otherwise than the certificates write them (Rony's (e),
# 13/12/2026: RFC 5280 7.1 and OpenSSL compare them in a canonical form,
# string type, case and spaces aside):
#   inter-printable.crl  as inter.crl, its issuer a PrintableString (the
#                     certificates' names are UTF8Strings)
#   inter-case.crl    as inter.crl, its issuer "  OOSOCKETS test
#                     Intermediate " (case, and spaces before, inside, after)
#   indirect-names.pem as indirect-list.pem, the CRL issuer's name a
#                     PrintableString in upper case, the entry's
#                     certificateIssuer in lower case; the CRL issuer's
#                     certificate after it
# Rony's (c) and (d), 13/12/2026:
#   inter-nofresh.crl as inter.crl, without freshestCRL: a delta given with
#                     it counts all the same (OpenSSL does not use it)
#   inter-badsig-issuer.pem inter-badsig.crl and inter.pem: refused when
#                     given, its issuer's certificate being there
# OCSP (revocation, step 2: stapling; DER, as "openssl ocsp -respout"):
#   muststaple.pem    a server (as good.pem) that demands stapling (RFC 7633)
#   responder.pem     inter's responder (id-kp-OCSPSigning)
#   good.ocsp         good.pem: good, signed by inter (SHA-1 CertID, by name)
#   good-sha256.ocsp  good.pem: good, signed by responder.pem, which it
#                     carries (SHA-256 CertID, the responder by its key)
#   revoked.ocsp      revoked.pem: revoked (keyCompromise, 2026-12-01)
#   unknown.ocsp      good.pem: unknown
#   good-expired.ocsp good.pem: good, nextUpdate 2020-01-01
#   good-nonext.ocsp  good.pem: good, thisUpdate 2026-12-01, no nextUpdate
#   good-badsig.ocsp  good.pem: good, inter's name, another key
#   good-notresponder.ocsp good.pem: good, signed by a certificate of
#                     inter's that is not for OCSP (it carries it)
#   trylater.ocsp     an answer that is not successful (tryLater)
#   muststaple.ocsp   muststaple.pem: good
#   inter-good.ocsp   inter.pem: good, signed by root (TLS 1.3's chain)
#   inter-revoked.ocsp inter.pem: revoked (cACompromise), signed by root
# Step 2's points (Rony, 13/12/2026):
#   inter-responder.crl as inter.crl, and responder.pem (keyCompromise): the
#                     responder of good-sha256.ocsp revoked by a list given (e)
#   respnocheck.pem   inter's responder with id-pkix-ocsp-nocheck
#   good-nocheck.ocsp good.pem: good, signed by respnocheck.pem (carried)
#   inter-respnocheck.crl as inter.crl, and respnocheck.pem: a list given
#                     applies to a responder with nocheck too (e)
#   otherroot.pem     another authority (CN=ooSockets other root)
#   other-serial.ocsp good, for otherroot's certificate with good.pem's
#                     serial: not good.pem's (d)
#   printable.pem     a server issued by inter whose issuer field is a
#                     PrintableString (inter's subject is a UTF8String)
#   printable.ocsp    printable.pem: good, its CertID's name hash over the
#                     certificate's issuer field (RFC 6960 4.1.1, as
#                     cryptography makes it), not inter's subject (h)
#   printable-subject.ocsp printable.pem: good, its CertID's name hash over
#                     inter's subject (as OpenSSL makes it), not the issuer
#                     field: statusOf without the issuer finds nothing in
#                     it, but a stapled one keeps its issuer (Rony's (k),
#                     14/12/2026)
#   oldroot.pem       an authority no test trusts (CN=ooSockets old root)
#   crossed.pem       good.pem's certificate, key and inter.pem, then inter's
#                     name and key issued by oldroot (a cross-signed
#                     intermediate, which a client trusting root does not use)
#   cross.ocsp        that cross-signed certificate: good, signed by oldroot (a)
import datetime, ipaddress, os, subprocess, sys, tempfile
from cryptography import x509
from cryptography.x509 import ocsp
from cryptography.x509.name import _ASN1Type
from cryptography.x509.oid import NameOID, ExtendedKeyUsageOID
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tests", "certs", "rev")
os.makedirs(out, exist_ok=True)
UTC = datetime.timezone.utc
NOW = datetime.datetime(2026, 12, 13, 0, 0, 0, tzinfo=UTC)
LATER = datetime.datetime(2126, 1, 1, tzinfo=UTC)
URL = "http://crl.ootest.example/"

def key():
    return rsa.generate_private_key(public_exponent=65537, key_size=2048)

def name(cn):
    return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, cn)])

def pem(c):
    return c.public_bytes(serialization.Encoding.PEM)

def keypem(k):
    return k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                           serialization.NoEncryption())

def cert(cn, k, issuer, ikey, ca=False, crlsign_only=False, client=False, cdp=None, serial=None,
         must_staple=False, ocsp_signing=False, nocheck=False, issuer_name=None):
    b = (x509.CertificateBuilder().subject_name(name(cn))
         .issuer_name(issuer_name or (issuer.subject if issuer else name(cn)))
         .public_key(k.public_key()).serial_number(serial or x509.random_serial_number())
         .not_valid_before(NOW - datetime.timedelta(days=1)).not_valid_after(LATER))
    if ca or crlsign_only:
        b = b.add_extension(x509.BasicConstraints(ca=ca, path_length=None), critical=True)
        b = b.add_extension(x509.KeyUsage(digital_signature=False, content_commitment=False,
                                          key_encipherment=False, data_encipherment=False, key_agreement=False,
                                          key_cert_sign=ca, crl_sign=True, encipher_only=False,
                                          decipher_only=False), critical=True)
    else:
        b = b.add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
        b = b.add_extension(x509.KeyUsage(digital_signature=True, content_commitment=False,
                                          key_encipherment=True, data_encipherment=False, key_agreement=False,
                                          key_cert_sign=False, crl_sign=False, encipher_only=False,
                                          decipher_only=False), critical=True)
        b = b.add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.OCSP_SIGNING if ocsp_signing
                                                   else ExtendedKeyUsageOID.CLIENT_AUTH if client
                                                   else ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
        if must_staple:
            b = b.add_extension(x509.TLSFeature([x509.TLSFeatureType.status_request]), critical=False)
        if nocheck:
            b = b.add_extension(x509.OCSPNoCheck(), critical=False)
        if not client and not ocsp_signing:
            b = b.add_extension(x509.SubjectAlternativeName([
                x509.DNSName("localhost"), x509.IPAddress(ipaddress.ip_address("127.0.0.1")),
                x509.IPAddress(ipaddress.ip_address("::1"))]), critical=False)
    if cdp is not None:
        b = b.add_extension(x509.CRLDistributionPoints(cdp), critical=False)
    # the key identifiers, as RFC 5280 wants them (and Windows' chain engine)
    b = b.add_extension(x509.SubjectKeyIdentifier.from_public_key(k.public_key()), critical=False)
    b = b.add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key((ikey if issuer else k).public_key()),
                        critical=False)
    return b.sign(ikey if issuer else k, hashes.SHA256())

def dp(url, crl_issuer=None):
    return x509.DistributionPoint(full_name=[x509.UniformResourceIdentifier(url)], relative_name=None,
                                  reasons=None, crl_issuer=crl_issuer)

def entry(serial, when, reason=None, invalidity=None, issuer=None):
    b = x509.RevokedCertificateBuilder().serial_number(serial).revocation_date(when)
    if reason is not None:
        b = b.add_extension(x509.CRLReason(reason), critical=False)
    if invalidity is not None:
        b = b.add_extension(x509.InvalidityDate(invalidity.replace(tzinfo=None)), critical=False)
    if issuer is not None:
        b = b.add_extension(x509.CertificateIssuer([x509.DirectoryName(issuer)]), critical=True)
    return b.build()

def crl(issuer_cert, ikey, entries, number, next_update=LATER, delta_of=None, idp=None, last=None, freshest=None,
        issuer_name=None):
    b = (x509.CertificateRevocationListBuilder().issuer_name(issuer_name or issuer_cert.subject)
         .last_update(last or NOW - datetime.timedelta(hours=1)).next_update(next_update)
         .add_extension(x509.CRLNumber(number), critical=False)
         .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(ikey.public_key()), critical=False))
    if freshest is not None:
        b = b.add_extension(x509.FreshestCRL([dp(URL + freshest)]), critical=False)
    if delta_of is not None:
        b = b.add_extension(x509.DeltaCRLIndicator(delta_of), critical=True)
    if idp is not None:
        b = b.add_extension(idp, critical=True)
    for e in entries:
        b = b.add_revoked_certificate(e)
    return b.sign(ikey, hashes.SHA256())

R = x509.ReasonFlags
DEC1 = datetime.datetime(2026, 12, 1, 10, 0, 0, tzinfo=UTC)

rootk = key(); root = cert("ooSockets test root", rootk, None, None, ca=True)
interk = key(); inter = cert("ooSockets test intermediate", interk, root, rootk, ca=True, cdp=[dp(URL + "root.crl")])
inter2k = key(); inter2 = cert("ooSockets test revoked intermediate", inter2k, root, rootk, ca=True,
                                cdp=[dp(URL + "root.crl")])
crlik = key(); crli = cert("ooSockets test CRL issuer", crlik, root, rootk, crlsign_only=True)

leaves = {}
for n, cdp in [("good", [dp(URL + "inter.crl")]), ("revoked", [dp(URL + "inter.crl")]),
               ("held", [dp(URL + "inter.crl")]), ("delta", [dp(URL + "inter.crl")]),
               ("part", [dp(URL + "inter-part2.crl")]),
               ("indirect", [dp(URL + "indirect.crl", crl_issuer=[x509.DirectoryName(crli.subject)])])]:
    k = key()
    leaves[n] = (cert("localhost", k, inter, interk, cdp=cdp), k, inter)
k = key(); leaves["muststaple"] = (cert("localhost", k, inter, interk, cdp=[dp(URL + "inter.crl")], must_staple=True),
                                   k, inter)
k = key(); leaves["under2"] = (cert("localhost", k, inter2, inter2k, cdp=[dp(URL + "inter2.crl")]), k, inter2)
for n in ("client", "clientgood"):
    k = key()
    leaves[n] = (cert("ooSockets test client " + n, k, inter, interk, client=True, cdp=[dp(URL + "inter.crl")]), k,
                 inter)

def write(f, data):
    with open(os.path.join(out, f), "wb") as h:
        h.write(data)

write("root.pem", pem(root)); write("inter.pem", pem(inter)); write("inter2.pem", pem(inter2))
write("crlissuer.pem", pem(crli))
for n, (c, k, up) in leaves.items():
    write(n + ".pem", pem(c) + keypem(k) + pem(up))

s = {n: c.serial_number for n, (c, k, up) in leaves.items()}
base = [entry(s["revoked"], DEC1, R.key_compromise), entry(s["held"], DEC1, R.certificate_hold),
        entry(s["client"], DEC1, R.key_compromise),
        entry(0x0FEDCBA9, DEC1, None, invalidity=datetime.datetime(2026, 11, 30, 8, 0, 0))]
write("root.crl", crl(root, rootk, [entry(inter2.serial_number, DEC1, R.ca_compromise)], 1)
      .public_bytes(serialization.Encoding.DER))
c_inter = crl(inter, interk, base, 1, freshest="inter-delta.crl")
write("inter.crl", c_inter.public_bytes(serialization.Encoding.PEM))
write("inter-delta.crl", crl(inter, interk, [entry(s["held"], NOW - datetime.timedelta(hours=2), R.remove_from_crl),
                                             entry(s["delta"], NOW - datetime.timedelta(hours=2), R.key_compromise)],
                             2, delta_of=1).public_bytes(serialization.Encoding.PEM))
write("inter2.crl", crl(inter2, inter2k, [], 1).public_bytes(serialization.Encoding.PEM))
write("inter-orphan.crl", crl(inter, interk, [entry(s["good"], DEC1, R.key_compromise)], 10, delta_of=9)
      .public_bytes(serialization.Encoding.PEM))
def part(n):
    return x509.IssuingDistributionPoint(full_name=[x509.UniformResourceIdentifier(URL + "inter-part%d.crl" % n)],
                                         relative_name=None, only_contains_user_certs=True,
                                         only_contains_ca_certs=False, only_some_reasons=None, indirect_crl=False,
                                         only_contains_attribute_certs=False)
write("inter-part1.crl", crl(inter, interk, [entry(s["part"], DEC1, R.superseded)], 4, idp=part(1))
      .public_bytes(serialization.Encoding.PEM))
write("inter-part2.crl", crl(inter, interk, [entry(s["part"], DEC1, R.superseded)], 5, idp=part(2))
      .public_bytes(serialization.Encoding.PEM))
ind = x509.IssuingDistributionPoint(full_name=[x509.UniformResourceIdentifier(URL + "indirect.crl")],
                                    relative_name=None, only_contains_user_certs=False, only_contains_ca_certs=False,
                                    only_some_reasons=None, indirect_crl=True, only_contains_attribute_certs=False)
c_ind = crl(crli, crlik, [entry(s["indirect"], DEC1, R.affiliation_changed, issuer=inter.subject)], 1, idp=ind)
write("indirect-list.pem", c_ind.public_bytes(serialization.Encoding.PEM) + pem(crli))
write("inter-expired.crl", crl(inter, interk, base, 6, next_update=datetime.datetime(2020, 1, 1, tzinfo=UTC),
                               last=datetime.datetime(2019, 12, 1, tzinfo=UTC)).public_bytes(serialization.Encoding.PEM))
write("inter-badsig.crl", crl(inter, key(), base, 7).public_bytes(serialization.Encoding.PEM))
write("inter-new.crl", crl(inter, interk, base + [entry(s["good"], NOW, R.key_compromise)], 3)
      .public_bytes(serialization.Encoding.PEM))
write("lists.pem", crl(root, rootk, [entry(inter2.serial_number, DEC1, R.ca_compromise)], 1)
      .public_bytes(serialization.Encoding.PEM) + c_inter.public_bytes(serialization.Encoding.PEM))

def cn(text, typ):
    return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, text, _type=typ)])
write("inter-printable.crl", crl(inter, interk, base, 8, issuer_name=cn("ooSockets test intermediate",
                                                                        _ASN1Type.PrintableString))
      .public_bytes(serialization.Encoding.PEM))
write("inter-case.crl", crl(inter, interk, base, 9, issuer_name=cn("  OOSOCKETS test   Intermediate ",
                                                                   _ASN1Type.UTF8String))
      .public_bytes(serialization.Encoding.PEM))
c_ind2 = crl(crli, crlik, [entry(s["indirect"], DEC1, R.affiliation_changed,
                                 issuer=cn("oosockets test intermediate", _ASN1Type.UTF8String))], 2, idp=ind,
             issuer_name=cn("OOSOCKETS TEST CRL ISSUER", _ASN1Type.PrintableString))
write("indirect-names.pem", c_ind2.public_bytes(serialization.Encoding.PEM) + pem(crli))
write("inter-nofresh.crl", crl(inter, interk, base, 1).public_bytes(serialization.Encoding.PEM))
write("inter-badsig-issuer.pem", open(os.path.join(out, "inter-badsig.crl"), "rb").read() + pem(inter))

# OCSP responses.
respk = key(); resp = cert("ooSockets test OCSP responder", respk, inter, interk, ocsp_signing=True)
write("responder.pem", pem(resp))
notk = key(); notresp = cert("ooSockets test not a responder", notk, inter, interk, client=True)
impk = key(); impostor = cert("ooSockets test intermediate", impk, root, rootk, ca=True)   # inter's name

def naive(d):
    return d.astimezone(UTC).replace(tzinfo=None)

def answer(c, issuer, signer, signer_key, status="good", alg=hashes.SHA1(), this=NOW - datetime.timedelta(hours=1),
           nxt=LATER, by_key=False, carry=None, revoked_at=None, reason=None):
    st = {"good": ocsp.OCSPCertStatus.GOOD, "revoked": ocsp.OCSPCertStatus.REVOKED,
          "unknown": ocsp.OCSPCertStatus.UNKNOWN}[status]
    b = ocsp.OCSPResponseBuilder().add_response(
        cert=c, issuer=issuer, algorithm=alg, cert_status=st, this_update=naive(this),
        next_update=naive(nxt) if nxt is not None else None,
        revocation_time=naive(revoked_at) if revoked_at is not None else None, revocation_reason=reason)
    b = b.responder_id(ocsp.OCSPResponderEncoding.HASH if by_key else ocsp.OCSPResponderEncoding.NAME, signer)
    if carry:
        b = b.certificates(carry)
    return b.sign(signer_key, hashes.SHA256()).public_bytes(serialization.Encoding.DER)

good = leaves["good"][0]
write("good.ocsp", answer(good, inter, inter, interk))
write("good-sha256.ocsp", answer(good, inter, resp, respk, alg=hashes.SHA256(), by_key=True, carry=[resp]))
write("revoked.ocsp", answer(leaves["revoked"][0], inter, inter, interk, "revoked", revoked_at=DEC1,
                             reason=R.key_compromise))
write("unknown.ocsp", answer(good, inter, inter, interk, "unknown"))
write("good-expired.ocsp", answer(good, inter, inter, interk, this=datetime.datetime(2019, 12, 1, tzinfo=UTC),
                                  nxt=datetime.datetime(2020, 1, 1, tzinfo=UTC)))
write("good-nonext.ocsp", answer(good, inter, inter, interk, this=DEC1, nxt=None))
write("good-badsig.ocsp", answer(good, inter, impostor, impk))
write("good-notresponder.ocsp", answer(good, inter, notresp, notk, carry=[notresp]))
write("trylater.ocsp", ocsp.OCSPResponseBuilder.build_unsuccessful(ocsp.OCSPResponseStatus.TRY_LATER)
      .public_bytes(serialization.Encoding.DER))
write("muststaple.ocsp", answer(leaves["muststaple"][0], inter, inter, interk))
write("inter-good.ocsp", answer(inter, root, root, rootk))
write("inter-revoked.ocsp", answer(inter, root, root, rootk, "revoked", revoked_at=DEC1, reason=R.ca_compromise))

# Step 2's points (Rony, 13/12/2026).
write("inter-responder.crl", crl(inter, interk, base + [entry(resp.serial_number, DEC1, R.key_compromise)], 11)
      .public_bytes(serialization.Encoding.PEM))
nck = key(); nocheck = cert("ooSockets test OCSP responder without checks", nck, inter, interk, ocsp_signing=True,
                            nocheck=True)
write("respnocheck.pem", pem(nocheck))
write("good-nocheck.ocsp", answer(good, inter, nocheck, nck, carry=[nocheck]))
write("inter-respnocheck.crl", crl(inter, interk, base + [entry(nocheck.serial_number, DEC1, R.key_compromise)], 12)
      .public_bytes(serialization.Encoding.PEM))
otherk = key(); other = cert("ooSockets other root", otherk, None, None, ca=True)
write("otherroot.pem", pem(other))
twink = key(); twin = cert("localhost", twink, other, otherk, serial=good.serial_number)
write("other-serial.ocsp", answer(twin, other, other, otherk))
pk = key()
printable = cert("localhost", pk, inter, interk, cdp=[dp(URL + "inter.crl")],
                 issuer_name=cn("ooSockets test intermediate", _ASN1Type.PrintableString))
write("printable.pem", pem(printable) + keypem(pk) + pem(inter))
printable_ocsp = answer(printable, inter, inter, interk)
write("printable.ocsp", printable_ocsp)
# cryptography hashes the certificate's issuer field (RFC 6960 4.1.1): the
# test is of that case only if it differs from inter's subject
h = hashes.Hash(hashes.SHA1()); h.update(printable.issuer.public_bytes()); field = h.finalize()
h = hashes.Hash(hashes.SHA1()); h.update(inter.subject.public_bytes()); subj = h.finalize()
said = ocsp.load_der_ocsp_response(printable_ocsp).issuer_name_hash
if field == subj or said != field:
    sys.exit("printable.ocsp: its name hash is not over printable.pem's issuer field alone")
# cryptography hashes the certificate's issuer field: a twin with
# printable.pem's serial whose field is inter's subject, as encoded there
twin2 = cert("localhost", pk, inter, interk, serial=printable.serial_number)
subject_ocsp = answer(twin2, inter, inter, interk)
if ocsp.load_der_ocsp_response(subject_ocsp).issuer_name_hash != subj:
    sys.exit("printable-subject.ocsp: its name hash is not over inter's subject")
write("printable-subject.ocsp", subject_ocsp)
oldk = key(); old = cert("ooSockets old root", oldk, None, None, ca=True)
write("oldroot.pem", pem(old))
cross = cert("ooSockets test intermediate", interk, old, oldk, ca=True)
write("crossed.pem", pem(good) + keypem(leaves["good"][1]) + pem(inter) + pem(cross))
write("cross.ocsp", answer(cross, old, old, oldk))

# What OpenSSL says of each response: ooSockets must say the same.
def ocsp_says(f, leaf, issuer="inter.pem", digest="-sha1"):
    with tempfile.TemporaryDirectory() as t:
        ca = os.path.join(t, "ca.pem")
        with open(ca, "wb") as h:
            h.write(open(os.path.join(out, "root.pem"), "rb").read())
        r = subprocess.run(["openssl", "ocsp", "-respin", os.path.join(out, f), "-issuer", os.path.join(out, issuer),
                            digest, "-cert", os.path.join(out, leaf), "-CAfile", ca, "-verify_other",
                            os.path.join(out, "inter.pem")], capture_output=True, text=True)
        text = r.stdout + r.stderr
        if "Responder Error" in text:
            return "not successful"
        verified = "Response verify OK" in text
        status = "?"
        for line in text.splitlines():
            if line.startswith(os.path.join(out, leaf) + ":"):
                status = line.split(":", 1)[1].strip()
        times = "times invalid" if "Status times invalid" in text else ""
        return ("verified " if verified else "not verified ") + status + (" " + times if times else "")
ocsp_cases = [("good.ocsp", "good.pem", "inter.pem", "verified good"),
              ("good-sha256.ocsp", "good.pem", "inter.pem", "verified good"),
              ("revoked.ocsp", "revoked.pem", "inter.pem", "verified revoked"),
              ("unknown.ocsp", "good.pem", "inter.pem", "verified unknown"),
              ("good-expired.ocsp", "good.pem", "inter.pem", "verified"),
              ("good-badsig.ocsp", "good.pem", "inter.pem", "not verified good"),
              ("good-notresponder.ocsp", "good.pem", "inter.pem", "not verified good"),
              ("trylater.ocsp", "good.pem", "inter.pem", "not successful"),
              ("muststaple.ocsp", "muststaple.pem", "inter.pem", "verified good"),
              ("inter-good.ocsp", "inter.pem", "root.pem", "verified good"),
              ("inter-revoked.ocsp", "inter.pem", "root.pem", "verified revoked"),
              ("good-nocheck.ocsp", "good.pem", "inter.pem", "verified good")]
ocsp_bad = 0
for f, leafname, issuer, want in ocsp_cases:
    got = ocsp_says(f, leafname, issuer, "-sha256" if "sha256" in f else "-sha1")
    if f == "good-expired.ocsp" and "times invalid" not in got:
        got = "not expired: " + got
    print("%-24s %-15s OpenSSL: %s" % (f, leafname, got))
    if not got.startswith(want):
        ocsp_bad += 1
        print("   expected", want)

# What OpenSSL says of each case: ooSockets must say the same.
def verify(leaf, lists, chain="inter.pem", all_=True):
    with tempfile.TemporaryDirectory() as t:
        crls = os.path.join(t, "crls.pem")
        with open(crls, "wb") as h:
            for f in lists:
                d = open(os.path.join(out, f), "rb").read()
                if not d.startswith(b"-----"):
                    d = subprocess.run(["openssl", "crl", "-inform", "DER"], input=d, capture_output=True).stdout
                h.write(d)
        untrusted = os.path.join(t, "untrusted.pem")
        with open(untrusted, "wb") as h:
            for f in (chain, "crlissuer.pem"):
                h.write(open(os.path.join(out, f), "rb").read())
        args = ["openssl", "verify", "-CAfile", os.path.join(out, "root.pem"), "-untrusted",
                untrusted, "-crl_check_all" if all_ else "-crl_check", "-use_deltas",
                "-extended_crl", "-CRLfile", crls, os.path.join(out, leaf + ".pem")]
        r = subprocess.run(args, capture_output=True, text=True)
        return "OK" if r.returncode == 0 else ("revoked" if "revoked" in r.stdout + r.stderr else
                                               (r.stdout + r.stderr).strip().splitlines()[-1])
cases = [("good", ["root.crl", "inter.crl"], "OK"), ("revoked", ["root.crl", "inter.crl"], "revoked"),
         ("held", ["root.crl", "inter.crl"], "revoked"), ("held", ["root.crl", "inter.crl", "inter-delta.crl"], "OK"),
         ("delta", ["root.crl", "inter.crl", "inter-delta.crl"], "revoked"),
         ("part", ["root.crl", "inter-part2.crl"], "revoked"),
         ("good", ["root.crl", "inter.crl", "inter-orphan.crl"], "OK"),
         ("indirect", ["root.crl", "indirect-list.pem"], "revoked"),
         ("under2", ["root.crl", "inter2.crl"], "revoked"),
         ("revoked", ["root.crl", "inter-printable.crl"], "revoked"),
         ("revoked", ["root.crl", "inter-case.crl"], "revoked"),
         ("good", ["root.crl", "inter-case.crl"], "OK"),
         ("indirect", ["root.crl", "indirect-names.pem"], "revoked")]
bad = 0
for leafname, lists, want in cases:
    got = verify(leafname, lists, "inter2.pem" if leafname == "under2" else "inter.pem")
    print("%-8s %-45s OpenSSL: %s" % (leafname, " ".join(lists), got))
    if got != want:
        bad += 1
        print("   expected", want)
sys.exit(1 if bad or ocsp_bad else 0)
