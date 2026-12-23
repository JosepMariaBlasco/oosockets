// What SSPI does for HTTP's Negotiate and NTLM on Windows: the client's side as
// ooSockets would do it, the proxy's in the same process (AcceptSecurityContext).
// The account probeana (password Secret-9test) is made by the workflow.
#define SECURITY_WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <security.h>
#include <stdio.h>
#include <string.h>
#include <string>
#pragma comment(lib, "secur32.lib")
#pragma comment(lib, "advapi32.lib")

#ifndef SEC_WINNT_AUTH_IDENTITY_VERSION
#define SEC_WINNT_AUTH_IDENTITY_VERSION 0x200
#endif

static std::string bind(const char *s)
{
    SEC_CHANNEL_BINDINGS b = {};
    b.cbApplicationDataLength = (ULONG)strlen(s); b.dwApplicationDataOffset = sizeof b;
    return std::string((char *)&b, sizeof b) + s;
}

static void shown(const char *who, SECURITY_STATUS s)
{
    char t[300] = "";
    FormatMessageA(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, 0, s, 0x409, t, sizeof t, 0);
    for (char *p = t; *p; p++) if (*p == '\r' || *p == '\n') *p = ' ';
    printf("%s %08lx %s\n", who, (unsigned long)s, t);
}

struct Case {
    const char *title; const wchar_t *package;
    const wchar_t *user, *domain, *password;     // all null: the user logged on
    const wchar_t *list;                         // PackageList
    const wchar_t *target;
    const char *cb, *scb;                        // channel bindings: the client's, the proxy's
};

static void run(const Case &c)
{
    printf("%s\n    ", c.title);
    SEC_WINNT_AUTH_IDENTITY_EXW id = {};
    id.Version = SEC_WINNT_AUTH_IDENTITY_VERSION; id.Length = sizeof id; id.Flags = SEC_WINNT_AUTH_IDENTITY_UNICODE;
    if (c.user) { id.User = (unsigned short *)c.user; id.UserLength = (ULONG)wcslen(c.user); }
    if (c.domain) { id.Domain = (unsigned short *)c.domain; id.DomainLength = (ULONG)wcslen(c.domain); }
    if (c.password) { id.Password = (unsigned short *)c.password; id.PasswordLength = (ULONG)wcslen(c.password); }
    if (c.list) { id.PackageList = (unsigned short *)c.list; id.PackageListLength = (ULONG)wcslen(c.list); }
    CredHandle cc, sc; TimeStamp ts;
    SECURITY_STATUS s = AcquireCredentialsHandleW(0, (LPWSTR)c.package, SECPKG_CRED_OUTBOUND, 0,
                                                  c.user || c.list ? &id : 0, 0, 0, &cc, &ts);
    if (s) { shown("client's credential", s); return; }
    s = AcquireCredentialsHandleW(0, (LPWSTR)c.package, SECPKG_CRED_INBOUND, 0, 0, 0, 0, &sc, &ts);
    bool noProxy = s != 0;                 // Kerberos: this machine cannot be the proxy
    CtxtHandle cx, sx; bool haveC = false, haveS = false;
    std::string in, mine = c.cb ? bind(c.cb) : "", his = c.scb ? bind(c.scb) : "";
    for (int i = 1; i <= 5; i++) {
        SecBuffer ib[2] = {{(ULONG)in.size(), SECBUFFER_TOKEN, (void *)in.data()}, {(ULONG)mine.size(), SECBUFFER_CHANNEL_BINDINGS, (void *)mine.data()}};
        SecBufferDesc id2 = {SECBUFFER_VERSION, (ULONG)(mine.empty() ? 1 : 2), ib};
        if (!haveC) { ib[0] = ib[1]; id2.cBuffers = mine.empty() ? 0 : 1; }
        SecBuffer ob = {0, SECBUFFER_TOKEN, 0}; SecBufferDesc od = {SECBUFFER_VERSION, 1, &ob}; ULONG at = 0;
        ULONGLONG t0 = GetTickCount64();
        s = InitializeSecurityContextW(&cc, haveC ? &cx : 0, (SEC_WCHAR *)c.target, ISC_REQ_ALLOCATE_MEMORY | ISC_REQ_CONNECTION, 0,
                                       SECURITY_NATIVE_DREP, id2.cBuffers ? &id2 : 0, 0, &cx, &od, &at, &ts);
        if (s < 0) { shown("client:", s); return; }
        haveC = true;
        bool done = s == SEC_E_OK;
        std::string out((char *)ob.pvBuffer, ob.cbBuffer); if (ob.pvBuffer) FreeContextBuffer(ob.pvBuffer);
        printf("[%d] %u bytes%s %s, %llu ms; ", i, (unsigned)out.size(), out.compare(0, 7, "NTLMSSP") == 0 ? " raw NTLM" : "", done ? "done" : "more", GetTickCount64() - t0);
        if (out.empty()) break;
        if (noProxy) { printf("the client's token: %s\n", out[0] == 0x60 ? "GSS-API's framing" : "other"); return; }
        SecBuffer jb[2] = {{(ULONG)out.size(), SECBUFFER_TOKEN, (void *)out.data()}, {(ULONG)his.size(), SECBUFFER_CHANNEL_BINDINGS, (void *)his.data()}};
        SecBufferDesc jd = {SECBUFFER_VERSION, (ULONG)(his.empty() ? 1 : 2), jb};
        SecBuffer rb = {0, SECBUFFER_TOKEN, 0}; SecBufferDesc rd = {SECBUFFER_VERSION, 1, &rb};
        s = AcceptSecurityContext(&sc, haveS ? &sx : 0, &jd, ASC_REQ_ALLOCATE_MEMORY | ASC_REQ_CONNECTION, SECURITY_NATIVE_DREP, &sx, &rd, &at, &ts);
        if (s < 0) { shown("proxy:", s); return; }
        haveS = true;
        in.assign((char *)rb.pvBuffer, rb.cbBuffer); if (rb.pvBuffer) FreeContextBuffer(rb.pvBuffer);
        if (s == SEC_E_OK) {
            SecPkgContext_NamesW n = {}; SecPkgContext_NegotiationInfoW p = {};
            if (!QueryContextAttributesW(&sx, SECPKG_ATTR_NAMES, &n)) printf("accepted: %ls ", n.sUserName);
            if (!QueryContextAttributesW(&cx, SECPKG_ATTR_NEGOTIATION_INFO, &p) && p.PackageInfo) printf("(%ls) ", p.PackageInfo->Name);
            printf("reply %u bytes\n", (unsigned)in.size());
            return;
        }
        if (done) { printf("the client is done and the proxy is not\n"); return; }
    }
    printf("ended without an answer\n");
}

int main(int argc, char **)
{
    wchar_t me[256], pc[256]; DWORD n = 256; GetUserNameW(me, &n); n = 256; GetComputerNameW(pc, &n);
    printf("%d bits, user %ls, machine %ls\n", (int)(8 * sizeof(void *)), me, pc);
    std::wstring own = std::wstring(L"HTTP/") + pc;
    const wchar_t *M = own.c_str();
    const wchar_t *T = L"HTTP/proxy.example.test", *U = L"probeana", *P = L"Secret-9test";
    Case cases[] = {
        {"NTLM, the user logged on", L"NTLM", 0, 0, 0, 0, T, 0, 0},
        {"NTLM, user and password", L"NTLM", U, 0, P, 0, T, 0, 0},
        {"NTLM, with the domain (this machine)", L"NTLM", U, pc, P, 0, T, 0, 0},
        {"NTLM, wrong password", L"NTLM", U, 0, L"wrong", 0, T, 0, 0},
        {"Negotiate, the user logged on", L"Negotiate", 0, 0, 0, 0, T, 0, 0},
        {"Negotiate, user and password", L"Negotiate", U, 0, P, 0, T, 0, 0},
        {"Negotiate without NTLM, the user logged on", L"Negotiate", 0, 0, 0, L"!ntlm", T, 0, 0},
        {"Negotiate without NTLM, user and password", L"Negotiate", U, 0, P, L"!ntlm", T, 0, 0},
        {"Negotiate without NTLM, ana@EXAMPLE.TEST", L"Negotiate", L"ana@EXAMPLE.TEST", 0, L"secret-test", L"!ntlm", T, 0, 0},
        {"Negotiate, only Kerberos in the list", L"Negotiate", 0, 0, 0, L"Kerberos", T, 0, 0},
        {"Kerberos, the user logged on", L"Kerberos", 0, 0, 0, 0, T, 0, 0},
        {"Kerberos, ana, domain EXAMPLE.TEST", L"Kerberos", L"ana", L"EXAMPLE.TEST", L"secret-test", 0, T, 0, 0},
        {"Kerberos, ana, domain EXAMPLE.TEST, the target with its realm", L"Kerberos", L"ana", L"EXAMPLE.TEST", L"secret-test", 0, L"HTTP/proxy.example.test@EXAMPLE.TEST", 0, 0},
        {"Kerberos, ana@EXAMPLE.TEST, the target with its realm", L"Kerberos", L"ana@EXAMPLE.TEST", 0, L"secret-test", 0, L"HTTP/proxy.example.test@EXAMPLE.TEST", 0, 0},
        {"Negotiate without NTLM, ana, domain EXAMPLE.TEST", L"Negotiate", L"ana", L"EXAMPLE.TEST", L"secret-test", L"!ntlm", T, 0, 0},
        {"Negotiate, ana, domain EXAMPLE.TEST", L"Negotiate", L"ana", L"EXAMPLE.TEST", L"secret-test", 0, T, 0, 0},
        {"Kerberos, wrong password, EXAMPLE.TEST", L"Kerberos", L"ana", L"EXAMPLE.TEST", L"wrong", 0, T, 0, 0},
        {"Kerberos, ana@EXAMPLE.TEST", L"Kerberos", L"ana@EXAMPLE.TEST", 0, L"secret-test", 0, T, 0, 0},
        {"NTLM, the user logged on, target this machine", L"NTLM", 0, 0, 0, 0, M, 0, 0},
        {"NTLM, user and password, target this machine", L"NTLM", U, 0, P, 0, M, 0, 0},
        {"NTLM, user and password, no target", L"NTLM", U, 0, P, 0, nullptr, 0, 0},
        {"NTLM, user and password, target localhost", L"NTLM", U, 0, P, 0, L"HTTP/localhost", 0, 0},
        {"NTLM, wrong password, target this machine", L"NTLM", U, 0, L"wrong", 0, M, 0, 0},
        {"NTLM, target this machine, binding", L"NTLM", U, 0, P, 0, M, "tls-server-end-point:0123", "tls-server-end-point:0123"},
        {"Negotiate, user and password, target this machine", L"Negotiate", U, 0, P, 0, M, 0, 0},
        {"NTLM, channel binding", L"NTLM", U, 0, P, 0, T, "tls-server-end-point:0123", "tls-server-end-point:0123"},
        {"NTLM, another channel's binding", L"NTLM", U, 0, P, 0, T, "tls-server-end-point:0123", "tls-server-end-point:4567"},
        {"NTLM, the proxy wants a binding and gets none", L"NTLM", U, 0, P, 0, T, 0, "tls-server-end-point:0123"},
    };
    for (auto &c : cases) {
        if (argc > 1 && !strstr(c.title, "EXAMPLE.TEST")) continue;   // with a KDC: only its user's
        run(c); fflush(stdout);
    }
    return 0;
}
