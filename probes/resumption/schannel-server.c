/* What Schannel does and keeps when a session is resumed (probes/resumption).
     resume client <port> <1.2|1.3>
     resume server <port> <1.2|1.3> <file.pfx> <reconnects 0|1> <mutual 0|1> <connections> */
#define SECURITY_WIN32
#define SCHANNEL_USE_BLACKLISTS
#define _WIN32_WINNT 0x0A00
#define NTDDI_VERSION 0x0A000006
#include <winsock2.h>
#include <windows.h>
#include <winternl.h>
#include <subauth.h>
#include <wincrypt.h>
#include <security.h>
#include <schannel.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define CF (ISC_REQ_SEQUENCE_DETECT|ISC_REQ_REPLAY_DETECT|ISC_REQ_CONFIDENTIALITY|ISC_REQ_EXTENDED_ERROR|ISC_REQ_ALLOCATE_MEMORY|ISC_REQ_STREAM|ISC_REQ_USE_SUPPLIED_CREDS|ISC_REQ_MANUAL_CRED_VALIDATION)
#define SF (ASC_REQ_SEQUENCE_DETECT|ASC_REQ_REPLAY_DETECT|ASC_REQ_CONFIDENTIALITY|ASC_REQ_EXTENDED_ERROR|ASC_REQ_ALLOCATE_MEMORY|ASC_REQ_STREAM)
#define GET "GET / HTTP/1.0\r\n\r\n"
static char page[70000]; static int paged;
static unsigned char in[70000]; static int have;
static SECURITY_STATUS creds(int server, DWORD flags, DWORD enabled, PCCERT_CONTEXT cert, CredHandle *h)
{
    SCH_CREDENTIALS sc; TLS_PARAMETERS tp; TimeStamp e;
    memset(&sc, 0, sizeof sc); memset(&tp, 0, sizeof tp);
    sc.dwVersion = SCH_CREDENTIALS_VERSION; sc.dwFlags = flags;
    if (cert) { sc.cCreds = 1; sc.paCred = &cert; }
    tp.grbitDisabledProtocols = ~enabled; sc.cTlsParameters = 1; sc.pTlsParameters = &tp;
    return AcquireCredentialsHandleW(NULL, (LPWSTR)UNISP_NAME_W, server ? SECPKG_CRED_INBOUND : SECPKG_CRED_OUTBOUND, NULL, &sc, NULL, NULL, h, &e);
}
static int more(SOCKET s) { int n = recv(s, (char *)in + have, sizeof in - have, 0); if (n > 0) have += n; return n; }
static void out(SOCKET s, SecBuffer *b) { if (b->pvBuffer && b->cbBuffer) { send(s, b->pvBuffer, b->cbBuffer, 0); } if (b->pvBuffer) FreeContextBuffer(b->pvBuffer); b->pvBuffer = NULL; b->cbBuffer = 0; }
static void keep(SecBuffer *x) { if (x->BufferType == SECBUFFER_EXTRA && x->cbBuffer) { memmove(in, in + have - x->cbBuffer, x->cbBuffer); have = x->cbBuffer; } else have = 0; }
static void show(CtxtHandle *c, const char *what)
{
    SecPkgContext_SessionInfo si; SecPkgContext_ConnectionInfo ci; PCCERT_CONTEXT leaf = NULL, x = NULL;
    SECURITY_STATUS a, b, d; int certs = 0; DWORD ocsp = 0; char subject[200] = "-";
    memset(&si, 0, sizeof si); memset(&ci, 0, sizeof ci);
    a = QueryContextAttributesW(c, SECPKG_ATTR_SESSION_INFO, &si);
    b = QueryContextAttributesW(c, SECPKG_ATTR_CONNECTION_INFO, &ci);
    d = QueryContextAttributesW(c, SECPKG_ATTR_REMOTE_CERT_CONTEXT, &leaf);
    if (d == SEC_E_OK && leaf)
    {
        while ((x = CertEnumCertificatesInStore(leaf->hCertStore, x)) != NULL) certs++;
        CertGetNameStringA(leaf, CERT_NAME_SIMPLE_DISPLAY_TYPE, 0, NULL, subject, sizeof subject);
        if (!CertGetCertificateContextProperty(leaf, CERT_OCSP_RESPONSE_PROP_ID, NULL, &ocsp)) ocsp = 0;
        CertFreeCertificateContext(leaf);
    }
    printf("%-44s protocol %lx, RECONNECT %s (%lx), session id %lu bytes, peer's certificate %s (%lx), certificates in its store %d, stapled %lu bytes\n",
           what, (unsigned long)ci.dwProtocol, (si.dwFlags & SSL_SESSION_RECONNECT) ? "YES" : "no", (unsigned long)a, (unsigned long)si.cbSessionId, subject, (unsigned long)d, certs, (unsigned long)ocsp);
    fflush(stdout); (void)b;
}
static void bye(SOCKET s, CredHandle *h, CtxtHandle *c, int server)
{
    DWORD t = SCHANNEL_SHUTDOWN; ULONG at; TimeStamp e;
    SecBuffer b = { sizeof t, SECBUFFER_TOKEN, &t }; SecBufferDesc d = { SECBUFFER_VERSION, 1, &b };
    SecBuffer o = { 0, SECBUFFER_TOKEN, NULL }; SecBufferDesc od = { SECBUFFER_VERSION, 1, &o };
    ApplyControlToken(c, &d);
    if (server) AcceptSecurityContext(h, c, NULL, SF, 0, NULL, &od, &at, &e);
    else InitializeSecurityContextW(h, c, NULL, CF, 0, 0, NULL, 0, NULL, &od, &at, &e);
    out(s, &o);
}
/* refuse: 0 no; 1 gone as soon as the certificate is there */
static void client(CredHandle *h, const wchar_t *target, int port, int refuse, const char *what)
{
    SOCKET s = socket(AF_INET, SOCK_STREAM, 0); struct sockaddr_in a; CtxtHandle c; int first = 1, i; ULONG at; TimeStamp e;
    SECURITY_STATUS st = SEC_I_CONTINUE_NEEDED; DWORD ms = 700; int flights = 0;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons((u_short)port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(s, (struct sockaddr *)&a, sizeof a)) { printf("cannot connect %d\n", WSAGetLastError()); return; }
    ms = 8000; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (char *)&ms, sizeof ms);
    have = 0;
    for (;;)
    {
        SecBuffer ib[2], o = { 0, SECBUFFER_TOKEN, NULL }; SecBufferDesc id = { SECBUFFER_VERSION, 2, ib }, od = { SECBUFFER_VERSION, 1, &o };
        ib[0].cbBuffer = have; ib[0].BufferType = SECBUFFER_TOKEN; ib[0].pvBuffer = in;
        ib[1].cbBuffer = 0; ib[1].BufferType = SECBUFFER_EMPTY; ib[1].pvBuffer = NULL;
        st = InitializeSecurityContextW(h, first ? NULL : &c, (SEC_WCHAR *)target, CF, 0, 0, first ? NULL : &id, 0, first ? &c : NULL, &od, &at, &e);
        if (st == SEC_E_INCOMPLETE_MESSAGE) { if (more(s) <= 0) break; continue; }
        if (!first)
        {
            PCCERT_CONTEXT leaf = NULL; DWORD n = 0;
            SECURITY_STATUS q = QueryContextAttributesW(&c, SECPKG_ATTR_REMOTE_CERT_CONTEXT, &leaf);
            if (q == SEC_E_OK && leaf) { if (!CertGetCertificateContextProperty(leaf, CERT_OCSP_RESPONSE_PROP_ID, NULL, &n)) n = 0; }
            printf("   step: ISC %lx, flights sent %d, certificate %s, stapled %lu bytes, a flight made of %lu\n", (unsigned long)st, flights, leaf ? "there" : "no", (unsigned long)n, (unsigned long)o.cbBuffer);
            if (leaf) CertFreeCertificateContext(leaf);
        }
        if (!first && refuse)
        {
            PCCERT_CONTEXT leaf = NULL;
            if (QueryContextAttributesW(&c, SECPKG_ATTR_REMOTE_CERT_CONTEXT, &leaf) == SEC_E_OK && leaf)
            { CertFreeCertificateContext(leaf); printf("%-44s left with the certificate, before our flight\n", what); goto end; }
        }
        if (!first) keep(&ib[1]);
        first = 0; flights++; out(s, &o);
        if (st == SEC_E_OK) break;
        if (st != SEC_I_CONTINUE_NEEDED) { printf("%-44s FAILED %lx\n", what, (unsigned long)st); fflush(stdout); goto end; }
        if (have == 0 && more(s) <= 0) { printf("%-44s no answer\n", what); goto end; }
    }
    show(&c, what);
    {   /* a line, then what comes (TLS 1.3's tickets) */
        SecPkgContext_StreamSizes z; unsigned char b[2000]; SecBuffer m[4]; SecBufferDesc md = { SECBUFFER_VERSION, 4, m };
        QueryContextAttributesW(&c, SECPKG_ATTR_STREAM_SIZES, &z);
        memcpy(b + z.cbHeader, GET, sizeof GET - 1);
        m[0].BufferType = SECBUFFER_STREAM_HEADER; m[0].pvBuffer = b; m[0].cbBuffer = z.cbHeader;
        m[1].BufferType = SECBUFFER_DATA; m[1].pvBuffer = b + z.cbHeader; m[1].cbBuffer = sizeof GET - 1;
        m[2].BufferType = SECBUFFER_STREAM_TRAILER; m[2].pvBuffer = b + z.cbHeader + sizeof GET - 1; m[2].cbBuffer = z.cbTrailer;
        m[3].BufferType = SECBUFFER_EMPTY; m[3].pvBuffer = NULL; m[3].cbBuffer = 0;
        EncryptMessage(&c, 0, &md, 0); send(s, (char *)b, m[0].cbBuffer + m[1].cbBuffer + m[2].cbBuffer, 0);
        ms = 700; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (char *)&ms, sizeof ms);
        paged = 0;
        if (getenv("WAIT")) Sleep(400);          /* the tickets and the answer come together */
        for (i = 0; i < 60; i++)
        {
            SecBuffer r[4]; SecBufferDesc rd = { SECBUFFER_VERSION, 4, r }; int k, x = -1;
            if (have == 0 && more(s) <= 0) break;
            r[0].BufferType = SECBUFFER_DATA; r[0].pvBuffer = in; r[0].cbBuffer = have;
            for (k = 1; k < 4; k++) { r[k].BufferType = SECBUFFER_EMPTY; r[k].pvBuffer = NULL; r[k].cbBuffer = 0; }
            st = DecryptMessage(&c, &rd, 0, NULL);
            if (st == SEC_E_INCOMPLETE_MESSAGE) { if (more(s) <= 0) break; continue; }
            for (k = 1; k < 4; k++) if (r[k].BufferType == SECBUFFER_EXTRA) x = k;
            if (st == SEC_I_RENEGOTIATE)
            {
                SecBuffer ib[2], o = { 0, SECBUFFER_TOKEN, NULL }; SecBufferDesc id = { SECBUFFER_VERSION, 2, ib }, od = { SECBUFFER_VERSION, 1, &o };
                if (x < 0) { have = 0; continue; }
                memmove(in, r[x].pvBuffer, r[x].cbBuffer); have = r[x].cbBuffer;
                int one = have, all = have;
                printf("   (left: %d bytes: %02x %02x %02x %02x %02x %02x)\n", have, in[0], in[1], in[2], in[3], in[4], in[5]);
                if (getenv("SPLIT") && have >= 5 && 5 + in[3] * 256 + in[4] < have) one = 5 + in[3] * 256 + in[4];
                ib[0].cbBuffer = one; ib[0].BufferType = SECBUFFER_TOKEN; ib[0].pvBuffer = in;
                ib[1].cbBuffer = 0; ib[1].BufferType = SECBUFFER_EMPTY; ib[1].pvBuffer = NULL;
                st = InitializeSecurityContextW(h, &c, (SEC_WCHAR *)target, CF, 0, 0, &id, 0, NULL, &od, &at, &e);
                printf("   (a message after the handshake: ISC %lx)\n", (unsigned long)st);
                printf("   (given %d, not used %lu)\n", one, ib[1].BufferType == SECBUFFER_EXTRA ? (unsigned long)ib[1].cbBuffer : 0ul);
                {
                    int rest = ib[1].BufferType == SECBUFFER_EXTRA ? (int)ib[1].cbBuffer : 0;
                    memmove(in, in + one - rest, rest + all - one); have = rest + all - one;
                }
                out(s, &o); continue;
            }
            for (k = 0; k < 4; k++) if (st == SEC_E_OK && r[k].BufferType == SECBUFFER_DATA && paged + r[k].cbBuffer < sizeof page) { memcpy(page + paged, r[k].pvBuffer, r[k].cbBuffer); paged += r[k].cbBuffer; }
            if (x >= 0) { memmove(in, r[x].pvBuffer, r[x].cbBuffer); have = r[x].cbBuffer; } else have = 0;
            if (st != SEC_E_OK) break;
        }
    }
    page[paged] = 0; printf("   openssl says: %s\n", strstr(page, "Reused, TLS") ? "REUSED" : strstr(page, "New, TLS") ? "new" : "(nothing)");
    show(&c, "   after it");
    bye(s, h, &c, 0); shutdown(s, SD_SEND); while (recv(s, (char *)in, sizeof in, 0) > 0) { }
end:
    if (!first && !getenv("KEEP")) DeleteSecurityContext(&c);     /* KEEP: the old contexts stay */
    closesocket(s);
}

/* A server's sessions: CRED=2: the even connections use other credentials, alike; DISABLE=n: connection n's session is
   put out of use (SSL_SESSION_DISABLE_RECONNECTS) once its handshake is over; KEEPCTX=1: the contexts are not deleted. */
static int server(int ac, char **av)
{
    int port = atoi(av[2]), mutual = atoi(av[6]), n = atoi(av[7]), i; DWORD en = strcmp(av[3], "1.3") ? SP_PROT_TLS1_2_SERVER : SP_PROT_TLS1_3_SERVER;
    int two = getenv("CRED") != NULL, dis = getenv("DISABLE") ? atoi(getenv("DISABLE")) : 0, keepctx = getenv("KEEPCTX") != NULL;
    DWORD fl = SCH_USE_STRONG_CRYPTO | (atoi(av[5]) ? 0 : SCH_CRED_DISABLE_RECONNECTS) | (mutual ? SCH_CRED_MANUAL_CRED_VALIDATION : 0);
    static unsigned char p[100000]; FILE *f = fopen(av[4], "rb"); CRYPT_DATA_BLOB blob; HCERTSTORE st; PCCERT_CONTEXT x = NULL, leaf = NULL; CredHandle hs[2]; SECURITY_STATUS ss;
    SOCKET l = socket(AF_INET, SOCK_STREAM, 0); struct sockaddr_in a;
    blob.cbData = (DWORD)fread(p, 1, sizeof p, f); blob.pbData = p; fclose(f);
    st = PFXImportCertStore(&blob, L"test", 0); if (!st) { printf("PFX %lu\n", GetLastError()); return 1; }
    while ((x = CertEnumCertificatesInStore(st, x)) != NULL) { DWORD cb = 0; if (CertGetCertificateContextProperty(x, CERT_KEY_PROV_INFO_PROP_ID, NULL, &cb)) leaf = CertDuplicateCertificateContext(x); }
    for (i = 0; i < 2; i++) { ss = creds(1, fl, en, leaf, &hs[i]); if (ss) { printf("credentials %lx\n", (unsigned long)ss); return 1; } }
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons((u_short)port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (bind(l, (struct sockaddr *)&a, sizeof a)) { printf("bind %d\n", WSAGetLastError()); return 1; } listen(l, 5);
    for (i = 1; i <= n; i++)
    {
        SOCKET s = accept(l, NULL, NULL); CtxtHandle c; int first = 1; ULONG at; TimeStamp e; char what[60]; DWORD ms = 5000; unsigned long last = 0;
        CredHandle *h = &hs[two && i % 2 == 0];
        setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (char *)&ms, sizeof ms); have = 0; sprintf(what, "  server, connection %d", i);
        if (more(s) <= 0) { closesocket(s); i--; continue; }
        for (;;)
        {
            SecBuffer ib[2], o = { 0, SECBUFFER_TOKEN, NULL }; SecBufferDesc id = { SECBUFFER_VERSION, 2, ib }, od = { SECBUFFER_VERSION, 1, &o };
            ib[0].cbBuffer = have; ib[0].BufferType = SECBUFFER_TOKEN; ib[0].pvBuffer = in; ib[1].cbBuffer = 0; ib[1].BufferType = SECBUFFER_EMPTY; ib[1].pvBuffer = NULL;
            ss = AcceptSecurityContext(h, first ? NULL : &c, &id, SF | (mutual ? ASC_REQ_MUTUAL_AUTH : 0), 0, first ? &c : NULL, &od, &at, &e);
            if (ss == SEC_E_INCOMPLETE_MESSAGE) { if (more(s) <= 0) break; continue; }
            keep(&ib[1]); first = 0; last = o.cbBuffer;
            if (ss == SEC_E_OK && dis == i && getenv("EARLY")) { }
            out(s, &o);
            if (ss != SEC_I_CONTINUE_NEEDED) break;
            if (have == 0 && more(s) <= 0) break;
        }
        if (ss == SEC_E_OK)
        {
            show(&c, what); printf("     the last flight made: %lu bytes\n", last);
            if (dis == i)
            {
                SCHANNEL_SESSION_TOKEN t; SecBuffer b = { sizeof t, SECBUFFER_TOKEN, &t }; SecBufferDesc d = { SECBUFFER_VERSION, 1, &b };
                t.dwTokenType = SCHANNEL_SESSION; t.dwFlags = SSL_SESSION_DISABLE_RECONNECTS;
                printf("     its session put out of use: %lx\n", (unsigned long)ApplyControlToken(&c, &d));
            }
            Sleep(300); bye(s, h, &c, 1); shutdown(s, SD_SEND); while (recv(s, (char *)in, sizeof in, 0) > 0) { }
        }
        else printf("%s: handshake failed %lx\n", what, (unsigned long)ss);
        fflush(stdout); if (!first && !keepctx) DeleteSecurityContext(&c); closesocket(s);
    }
    return 0;
}
int main(int ac, char **av)
{
    WSADATA w; WSAStartup(0x202, &w); setvbuf(stdout, NULL, _IONBF, 0);
    if (!strcmp(av[1], "server")) return server(ac, av);
    {
        int port = atoi(av[2]); DWORD en = strcmp(av[3], "1.3") ? SP_PROT_TLS1_2_CLIENT : SP_PROT_TLS1_3_CLIENT;
        DWORD fl = SCH_USE_STRONG_CRYPTO | SCH_CRED_NO_DEFAULT_CREDS | SCH_CRED_MANUAL_CRED_VALIDATION | SCH_CRED_REVOCATION_CHECK_END_CERT;
        CredHandle h, g, d; printf("credentials %lx ", (unsigned long)creds(0, fl, en, NULL, &h)); printf("%lx ", (unsigned long)creds(0, fl, en, NULL, &g));
        printf("%lx\n", (unsigned long)creds(0, fl | SCH_CRED_DISABLE_RECONNECTS, en, NULL, &d));
        client(&h, L"localhost", port, 0, "1 full");
        client(&h, L"localhost", port, 0, "2 same credentials, same name");
        client(&h, L"localhost", port, 0, "3 again");
        client(&h, L"other.example", port, 0, "4 same credentials, another name");
        client(&g, L"localhost", port, 0, "5 other credentials (alike), same name");
        client(&g, L"localhost", port, 0, "6 those again");
        client(&d, L"localhost", port, 0, "7 DISABLE_RECONNECTS");
        client(&d, L"localhost", port, 0, "8 those again");
        client(&h, L"refused.example", port, 1, "9 a server refused at its certificate");
        client(&h, L"refused.example", port, 0, "10 the same name after it");
        client(&h, NULL, port, 0, "11 no name (an address)");
        client(&h, NULL, port, 0, "12 no name again");
    }
    return 0;
}
